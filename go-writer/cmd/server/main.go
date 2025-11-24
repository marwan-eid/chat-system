package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"strconv"
	"time"

	_ "github.com/go-sql-driver/mysql"

	"github.com/go-chi/chi/v5"
	"github.com/redis/go-redis/v9"
	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"
	"github.com/segmentio/ksuid"
)

// Define interfaces for external dependencies for testability
type RedisClient interface {
	Incr(ctx context.Context, key string) *redis.IntCmd
	LPush(ctx context.Context, key string, values ...any) *redis.IntCmd
}

// SQLRow is an interface that matches *sql.Row's Scan method.
// This is needed because *sql.Tx.QueryRowContext and *sql.DB.QueryRowContext return *sql.Row,
// which is a concrete type, not an interface.
type SQLRow interface {
	Scan(dest ...any) error
}

// SQLDBIface is an interface that combines methods from *sql.DB that we use.
type SQLDBIface interface {
	QueryRowContext(ctx context.Context, query string, args ...any) SQLRow
	ExecContext(ctx context.Context, query string, args ...any) (sql.Result, error)
}

// sqlDBAdapter is a concrete implementation of SQLDBIface for *sql.DB
type sqlDBAdapter struct {
	db *sql.DB
}

func (s *sqlDBAdapter) ExecContext(ctx context.Context, query string, args ...any) (sql.Result, error) {
	return s.db.ExecContext(ctx, query, args...)
}

func (s *sqlDBAdapter) QueryRowContext(ctx context.Context, query string, args ...any) SQLRow {
	return s.db.QueryRowContext(ctx, query, args...)
}

type Server struct {
	redis        RedisClient // Use interface here
	db           SQLDBIface  // Use interface here
	sidekiqQueue string
}

func getenv(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}

func main() {
	zerolog.TimeFieldFormat = time.RFC3339
	port := getenv("PORT", "8080")

	// Redis
	redisURL := getenv("REDIS_URL", "redis://redis:6379/0")
	opt, err := redis.ParseURL(redisURL)
	if err != nil {
		log.Fatal().Err(err).Msg("parse redis url")
	}
	rdb := redis.NewClient(opt)

	// Database
	dbUser := getenv("DATABASE_USERNAME", "root")
	dbPass := getenv("DATABASE_PASSWORD", "")
	dbHost := getenv("DATABASE_HOST", "db")
	dbName := getenv("DATABASE_NAME", "chat_system_development")
	dsn := fmt.Sprintf("%s:%s@tcp(%s:3306)/%s?parseTime=true", dbUser, dbPass, dbHost, dbName)

	db, err := sql.Open("mysql", dsn)
	if err != nil {
		log.Fatal().Err(err).Msg("build sql connection string")
	}
	db.SetConnMaxLifetime(time.Minute * 3)
	db.SetMaxOpenConns(10)
	db.SetMaxIdleConns(10)

	if err := db.Ping(); err != nil {
		log.Fatal().Err(err).Msg("db ping failed")
	}

	s := &Server{
		redis:        rdb,                   // concrete redis.Client satisfies RedisClient
		db:           &sqlDBAdapter{db: db}, // concrete *sql.DB wrapped by adapter satisfies SQLDBIface
		sidekiqQueue: getenv("SIDEKIQ_QUEUE", "default"),
	}

	r := chi.NewRouter()
	r.Post("/applications/{token}/chats", s.createChat)
	r.Post("/applications/{token}/chats/{number}/messages", s.createMessage)
	r.Get("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok"))
	})

	addr := ":" + port
	log.Info().Str("addr", addr).Msg("go-writer listening")
	if err := http.ListenAndServe(addr, r); err != nil {
		log.Fatal().Err(err).Msg("server stopped")
	}
}

func (s *Server) createChat(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	token := chi.URLParam(r, "token")
	if token == "" {
		http.Error(w, "token required", http.StatusBadRequest)
		return
	}

	// Validate app token
	appID, err := s.validateAppToken(ctx, token)
	if err != nil {
		if err == sql.ErrNoRows {
			http.Error(w, "application not found", http.StatusNotFound)
			return
		}
		http.Error(w, "database error", http.StatusInternalServerError)
		return
	}

	// Allocate chat number atomically
	num, err := s.redis.Incr(ctx, fmt.Sprintf("application:%d:next_chat_number", appID)).Result()
	if err != nil {
		http.Error(w, "counter error", http.StatusInternalServerError)
		return
	}
	// Enqueue Sidekiq job
	if err := s.enqueueSidekiq(ctx, "CreateChatWorker", []any{appID, num}, s.sidekiqQueue); err != nil {
		http.Error(w, "enqueue error", http.StatusInternalServerError)
		return
	}
	writeJSON(w, http.StatusAccepted, map[string]any{"number": num})
}

type createMessageBody struct {
	Body string `json:"body"`
}

func (s *Server) createMessage(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	token := chi.URLParam(r, "token")
	numberStr := chi.URLParam(r, "number")
	if token == "" || numberStr == "" {
		http.Error(w, "token and number required", http.StatusBadRequest)
		return
	}
	chatNumber, err := strconv.ParseInt(numberStr, 10, 64)
	if err != nil || chatNumber <= 0 {
		http.Error(w, "invalid chat number", http.StatusBadRequest)
		return
	}
	var payload createMessageBody
	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil || payload.Body == "" {
		http.Error(w, "invalid body", http.StatusBadRequest)
		return
	}

	// Validate app token and get app ID
	appID, err := s.validateAppToken(ctx, token)
	if err != nil {
		if err == sql.ErrNoRows {
			http.Error(w, "application not found", http.StatusNotFound)
			return
		}
		http.Error(w, "database error", http.StatusInternalServerError)
		return
	}

	// Get chat ID
	chatID, err := s.getChatID(ctx, appID, chatNumber)
	if err != nil {
		if err == sql.ErrNoRows {
			http.Error(w, "chat not found", http.StatusNotFound)
			return
		}
		http.Error(w, "database error", http.StatusInternalServerError)
		return
	}

	// Allocate message number atomically
	msgNum, err := s.redis.Incr(ctx, fmt.Sprintf("chat:%d:next_message_number", chatID)).Result()
	if err != nil {
		http.Error(w, "counter error", http.StatusInternalServerError)
		return
	}
	// Enqueue Sidekiq job
	if err := s.enqueueSidekiq(ctx, "CreateMessageWorker", []any{chatID, msgNum, payload.Body}, s.sidekiqQueue); err != nil {
		http.Error(w, "enqueue error", http.StatusInternalServerError)
		return
	}
	writeJSON(w, http.StatusAccepted, map[string]any{"number": msgNum})
}

func (s *Server) getChatID(ctx context.Context, appID int64, chatNumber int64) (int64, error) {
	var id int64
	// Use s.db.QueryRowContext here
	row := s.db.QueryRowContext(ctx, "SELECT id FROM chats WHERE application_id = ? AND number = ?", appID, chatNumber)
	err := row.Scan(&id)
	return id, err
}

func (s *Server) validateAppToken(ctx context.Context, token string) (int64, error) {
	var id int64
	// Use s.db.QueryRowContext here
	row := s.db.QueryRowContext(ctx, "SELECT id FROM applications WHERE token = ?", token)
	err := row.Scan(&id)
	return id, err
}

// Minimal Sidekiq push implementation (Redis LPUSH to queue:<name>)
func (s *Server) enqueueSidekiq(ctx context.Context, class string, args []any, queue string) error {
	type job struct {
		Class      string  `json:"class"`
		Queue      string  `json:"queue"`
		Args       []any   `json:"args"`
		Jid        string  `json:"jid"`
		CreatedAt  float64 `json:"created_at"`
		EnqueuedAt float64 `json:"enqueued_at"`
	}
	now := float64(time.Now().Unix())
	j := job{
		Class:      class,
		Queue:      queue,
		Args:       args,
		Jid:        ksuid.New().String(),
		CreatedAt:  now,
		EnqueuedAt: now,
	}
	raw, err := json.Marshal(j)
	if err != nil {
		return err
	}
	key := fmt.Sprintf("queue:%s", queue)
	return s.redis.LPush(ctx, key, raw).Err()
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}
