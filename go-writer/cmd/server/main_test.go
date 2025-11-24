package main

import (
	"context"
	"database/sql"
	"errors"
	net_http "net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/go-chi/chi/v5"
	"github.com/redis/go-redis/v9"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/mock"
)

// MockRedisClient is a mock for RedisClient interface
type MockRedisClient struct {
	mock.Mock
}

func (m *MockRedisClient) Incr(ctx context.Context, key string) *redis.IntCmd {
	args := m.Called(ctx, key)
	cmd := redis.NewIntCmd(ctx)
	cmd.SetVal(args.Get(0).(int64))
	cmd.SetErr(args.Error(1))
	return cmd
}

func (m *MockRedisClient) LPush(ctx context.Context, key string, values ...any) *redis.IntCmd {
	args := m.Called(ctx, key, values)
	cmd := redis.NewIntCmd(ctx)
	cmd.SetVal(args.Get(0).(int64))
	cmd.SetErr(args.Error(1))
	return cmd
}

// MockDB is a mock for SQLDBIface
type MockDB struct {
	mock.Mock
}

func (m *MockDB) QueryRowContext(ctx context.Context, query string, args ...any) SQLRow {
	calledArgs := m.Called(ctx, query, args)
	return calledArgs.Get(0).(SQLRow) // Return the mock row as SQLRow interface
}

func (m *MockDB) ExecContext(ctx context.Context, query string, args ...any) (sql.Result, error) {
	calledArgs := m.Called(ctx, query, args)
	if calledArgs.Get(0) == nil {
		return nil, calledArgs.Error(1)
	}
	return calledArgs.Get(0).(sql.Result), calledArgs.Error(1)
}

// MockRow is a mock for SQLRow interface
type MockRow struct {
	mock.Mock
}

func (m *MockRow) Scan(dest ...any) error {
	args := m.Called(dest)
	return args.Error(0)
}

func TestCreateChat(t *testing.T) {
	t.Run("Happy path", func(t *testing.T) {
		mockRedis := new(MockRedisClient)
		mockDB := new(MockDB)
		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {
			var dest = args.Get(0).([]any)
			*(dest[0].(*int64)) = 100
		})
		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)
		mockRedis.On("Incr", mock.Anything, "application:100:next_chat_number").Return(int64(1), nil)
		mockRedis.On("LPush", mock.Anything, "queue:default", mock.Anything).Return(int64(1), nil)

		req := httptest.NewRequest("POST", "/applications/app_token/chats", nil)
		rr := httptest.NewRecorder()

		router := chi.NewRouter()
		router.Post("/applications/{token}/chats", server.createChat)
		router.ServeHTTP(rr, req)
		assert.Equal(t, net_http.StatusAccepted, rr.Code)
		assert.JSONEq(t, `{"number":1}`, rr.Body.String())
		mockDB.AssertExpectations(t)
		mockRedis.AssertExpectations(t)
	})

	t.Run("Invalid token", func(t *testing.T) {
		mockRedis := new(MockRedisClient)
		mockDB := new(MockDB)
		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		req := httptest.NewRequest("POST", "/applications//chats", nil) // Empty token
		rr := httptest.NewRecorder()

		router := chi.NewRouter()
		router.Post("/applications/{token}/chats", server.createChat)
		router.ServeHTTP(rr, req)
		assert.Equal(t, net_http.StatusBadRequest, rr.Code)
		mockDB.AssertExpectations(t)    // No DB calls expected
		mockRedis.AssertExpectations(t) // No Redis calls expected
	})

	t.Run("App not found", func(t *testing.T) {
		mockRedis := new(MockRedisClient)
		mockDB := new(MockDB)
		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(sql.ErrNoRows)
		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)

		req := httptest.NewRequest("POST", "/applications/non_existent_token/chats", nil)
		rr := httptest.NewRecorder()

		router := chi.NewRouter()
		router.Post("/applications/{token}/chats", server.createChat)
		router.ServeHTTP(rr, req)
		assert.Equal(t, net_http.StatusNotFound, rr.Code)
		mockDB.AssertExpectations(t)
		mockRedis.AssertExpectations(t) // No Redis calls expected
	})

	t.Run("Redis Incr error", func(t *testing.T) {
		mockRedis := new(MockRedisClient)
		mockDB := new(MockDB)
		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {
			var dest = args.Get(0).([]any)
			*(dest[0].(*int64)) = 101
		})
		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)
		mockRedis.On("Incr", mock.Anything, "application:101:next_chat_number").Return(int64(0), errors.New("redis incr error"))

		req := httptest.NewRequest("POST", "/applications/app_token_redis_err/chats", nil)
		rr := httptest.NewRecorder()

		router := chi.NewRouter()
		router.Post("/applications/{token}/chats", server.createChat)
		router.ServeHTTP(rr, req)
		assert.Equal(t, net_http.StatusInternalServerError, rr.Code)
		mockDB.AssertExpectations(t)
		mockRedis.AssertExpectations(t)
	})

	t.Run("Enqueue error", func(t *testing.T) {
		mockRedis := new(MockRedisClient)
		mockDB := new(MockDB)
		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {
			var dest = args.Get(0).([]any)
			*(dest[0].(*int64)) = 102
		})
		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)
		mockRedis.On("Incr", mock.Anything, "application:102:next_chat_number").Return(int64(1), nil)
		mockRedis.On("LPush", mock.Anything, "queue:default", mock.Anything).Return(int64(0), errors.New("enqueue error"))

		req := httptest.NewRequest("POST", "/applications/app_token_enqueue_err/chats", nil)
		rr := httptest.NewRecorder()

		router := chi.NewRouter()
		router.Post("/applications/{token}/chats", server.createChat)
		router.ServeHTTP(rr, req)
		assert.Equal(t, net_http.StatusInternalServerError, rr.Code)
		mockDB.AssertExpectations(t)
		mockRedis.AssertExpectations(t)
	})

	t.Run("No database writes", func(t *testing.T) {
		mockRedis := new(MockRedisClient)
		mockDB := new(MockDB)
		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {
			var dest = args.Get(0).([]any)
			*(dest[0].(*int64)) = 100
		})
		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)
		mockRedis.On("Incr", mock.Anything, "application:100:next_chat_number").Return(int64(1), nil)
		mockRedis.On("LPush", mock.Anything, "queue:default", mock.Anything).Return(int64(1), nil)

		req := httptest.NewRequest("POST", "/applications/app_token/chats", nil)
		rr := httptest.NewRecorder()

		router := chi.NewRouter()
		router.Post("/applications/{token}/chats", server.createChat)
		router.ServeHTTP(rr, req)
		assert.Equal(t, net_http.StatusAccepted, rr.Code)
		assert.JSONEq(t, `{"number":1}`, rr.Body.String())
		mockDB.AssertExpectations(t)
		mockRedis.AssertExpectations(t)
	})
}

func TestGetenv(t *testing.T) {
	assert.Equal(t, "default_val", getenv("NON_EXISTENT_VAR", "default_val"))
	t.Setenv("EXISTING_VAR", "actual_val")
	assert.Equal(t, "actual_val", getenv("EXISTING_VAR", "default_val"))
}

func TestValidateAppToken(t *testing.T) {
	ctx := context.Background()

	t.Run("Happy path", func(t *testing.T) {
		mockDB := new(MockDB)
		server := &Server{db: mockDB}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {
			var dest = args.Get(0).([]any)
			*(dest[0].(*int64)) = 123
		})
		mockDB.On("QueryRowContext", ctx, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)

		appID, err := server.validateAppToken(ctx, "valid_token")
		assert.NoError(t, err)
		assert.Equal(t, int64(123), appID)
		mockDB.AssertExpectations(t)
		mockRow.AssertExpectations(t)
	})

	t.Run("Not found", func(t *testing.T) {
		mockDB := new(MockDB)
		server := &Server{db: mockDB}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(sql.ErrNoRows)
		mockDB.On("QueryRowContext", ctx, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)

		appID, err := server.validateAppToken(ctx, "invalid_token")
		assert.Equal(t, sql.ErrNoRows, err)
		assert.Equal(t, int64(0), appID)
		mockDB.AssertExpectations(t)
		mockRow.AssertExpectations(t)
	})

	t.Run("DB error", func(t *testing.T) {
		mockDB := new(MockDB)
		server := &Server{db: mockDB}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(errors.New("db error"))
		mockDB.On("QueryRowContext", ctx, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)

		appID, err := server.validateAppToken(ctx, "error_token")
		assert.Error(t, err)
		assert.Equal(t, "db error", err.Error())
		assert.Equal(t, int64(0), appID)
		mockDB.AssertExpectations(t)
		mockRow.AssertExpectations(t)
	})
}

func TestGetChatID(t *testing.T) {
	ctx := context.Background()

	t.Run("Happy path", func(t *testing.T) {
		mockDB := new(MockDB)
		server := &Server{db: mockDB}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {
			var dest = args.Get(0).([]any)
			*(dest[0].(*int64)) = 456
		})
		mockDB.On("QueryRowContext", ctx, "SELECT id FROM chats WHERE application_id = ? AND number = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)

		chatID, err := server.getChatID(ctx, 123, 1)
		assert.NoError(t, err)
		assert.Equal(t, int64(456), chatID)
		mockDB.AssertExpectations(t)
		mockRow.AssertExpectations(t)
	})

	t.Run("Not found", func(t *testing.T) {
		mockDB := new(MockDB)
		server := &Server{db: mockDB}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(sql.ErrNoRows)
		mockDB.On("QueryRowContext", ctx, "SELECT id FROM chats WHERE application_id = ? AND number = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)

		chatID, err := server.getChatID(ctx, 123, 999)
		assert.Equal(t, sql.ErrNoRows, err)
		assert.Equal(t, int64(0), chatID)
		mockDB.AssertExpectations(t)
		mockRow.AssertExpectations(t)
	})

	t.Run("DB error", func(t *testing.T) {
		mockDB := new(MockDB)
		server := &Server{db: mockDB}

		mockRow := new(MockRow)
		mockRow.On("Scan", mock.Anything).Return(errors.New("db error"))
		mockDB.On("QueryRowContext", ctx, "SELECT id FROM chats WHERE application_id = ? AND number = ?", mock.AnythingOfType("[]interface {}")).Return(mockRow)

		chatID, err := server.getChatID(ctx, 123, 1)
		assert.Error(t, err)
		assert.Equal(t, "db error", err.Error())
		assert.Equal(t, int64(0), chatID)
		mockDB.AssertExpectations(t)
		mockRow.AssertExpectations(t)
	})
}

func TestCreateMessage(t *testing.T) {

	t.Run("Happy path", func(t *testing.T) {

		mockRedis := new(MockRedisClient)

		mockDB := new(MockDB)

		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockAppRow := new(MockRow)

		mockAppRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {

			var dest []any
			dest = args.Get(0).([]any)

			*(dest[0].(*int64)) = 100

		})

		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockAppRow)

		mockChatRow := new(MockRow)

		mockChatRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {

			var dest []any
			dest = args.Get(0).([]any)

			*(dest[0].(*int64)) = 200

		})

		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM chats WHERE application_id = ? AND number = ?", mock.AnythingOfType("[]interface {}")).Return(mockChatRow)

		mockRedis.On("Incr", mock.Anything, "chat:200:next_message_number").Return(int64(1), nil)

		mockRedis.On("LPush", mock.Anything, "queue:default", mock.Anything).Return(int64(1), nil)

		reqBody := strings.NewReader(`{"body":"test message"}`)

		req := httptest.NewRequest("POST", "/applications/app_token/chats/1/messages", reqBody)

		req.Header.Set("Content-Type", "application/json")

		rr := httptest.NewRecorder()

		routerHappyPath := chi.NewRouter()

		routerHappyPath.Post("/applications/{token}/chats/{number}/messages", server.createMessage)

		routerHappyPath.ServeHTTP(rr, req)

		assert.Equal(t, net_http.StatusAccepted, rr.Code)

		assert.JSONEq(t, `{"number":1}`, rr.Body.String())

		mockDB.AssertExpectations(t)

		mockRedis.AssertExpectations(t)

	})

	t.Run("Invalid token or chat number", func(t *testing.T) {

		mockRedis := new(MockRedisClient)

		mockDB := new(MockDB)

		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		routerInvalidToken := chi.NewRouter()

		routerInvalidToken.Post("/applications/{token}/chats/{number}/messages", server.createMessage)

		req := httptest.NewRequest("POST", "/applications//chats/1/messages", nil) // Empty token

		rr := httptest.NewRecorder()

		routerInvalidToken.ServeHTTP(rr, req)

		assert.Equal(t, net_http.StatusBadRequest, rr.Code)

		req = httptest.NewRequest("POST", "/applications/app_token/chats/invalid/messages", nil) // Invalid chat number

		rr = httptest.NewRecorder()

		routerInvalidToken.ServeHTTP(rr, req)

		assert.Equal(t, net_http.StatusBadRequest, rr.Code)

		mockDB.AssertExpectations(t) // No DB calls expected

		mockRedis.AssertExpectations(t) // No Redis calls expected

	})

	t.Run("Invalid body", func(t *testing.T) {

		mockRedis := new(MockRedisClient)

		mockDB := new(MockDB)

		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		routerInvalidBody := chi.NewRouter()

		routerInvalidBody.Post("/applications/{token}/chats/{number}/messages", server.createMessage)

		reqBody := strings.NewReader(`{"body":""}`)

		req := httptest.NewRequest("POST", "/applications/app_token/chats/1/messages", reqBody)

		req.Header.Set("Content-Type", "application/json")

		rr := httptest.NewRecorder()

		routerInvalidBody.ServeHTTP(rr, req)

		assert.Equal(t, net_http.StatusBadRequest, rr.Code)

		reqBody = strings.NewReader(`invalid json`)

		req = httptest.NewRequest("POST", "/applications/app_token/chats/1/messages", reqBody)

		req.Header.Set("Content-Type", "application/json")

		rr = httptest.NewRecorder()

		routerInvalidBody.ServeHTTP(rr, req)

		assert.Equal(t, net_http.StatusBadRequest, rr.Code)

		mockDB.AssertExpectations(t) // No DB calls expected

		mockRedis.AssertExpectations(t) // No Redis calls expected

	})

	t.Run("App not found", func(t *testing.T) {

		mockRedis := new(MockRedisClient)

		mockDB := new(MockDB)

		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockAppRow := new(MockRow)

		mockAppRow.On("Scan", mock.Anything).Return(sql.ErrNoRows)

		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockAppRow)

		reqBody := strings.NewReader(`{"body":"test message"}`)

		req := httptest.NewRequest("POST", "/applications/non_existent_token/chats/1/messages", reqBody)

		req.Header.Set("Content-Type", "application/json")

		rr := httptest.NewRecorder()

		routerAppNotFound := chi.NewRouter()

		routerAppNotFound.Post("/applications/{token}/chats/{number}/messages", server.createMessage)

		routerAppNotFound.ServeHTTP(rr, req)

		assert.Equal(t, net_http.StatusNotFound, rr.Code)

		mockDB.AssertExpectations(t)

		mockRedis.AssertExpectations(t) // No Redis calls expected

	})

	t.Run("Chat not found", func(t *testing.T) {

		mockRedis := new(MockRedisClient)

		mockDB := new(MockDB)

		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockAppRow := new(MockRow)

		mockAppRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {

			var dest []any
			dest = args.Get(0).([]any)

			*(dest[0].(*int64)) = 100

		})

		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockAppRow)

		mockChatRow := new(MockRow)

		mockChatRow.On("Scan", mock.Anything).Return(sql.ErrNoRows)

		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM chats WHERE application_id = ? AND number = ?", mock.AnythingOfType("[]interface {}")).Return(mockChatRow)

		reqBody := strings.NewReader(`{"body":"test message"}`)

		req := httptest.NewRequest("POST", "/applications/app_token_chat_not_found/chats/999/messages", reqBody)

		req.Header.Set("Content-Type", "application/json")

		rr := httptest.NewRecorder()

		routerChatNotFound := chi.NewRouter()

		routerChatNotFound.Post("/applications/{token}/chats/{number}/messages", server.createMessage)

		routerChatNotFound.ServeHTTP(rr, req)

		assert.Equal(t, net_http.StatusNotFound, rr.Code)

		mockDB.AssertExpectations(t)

		mockRedis.AssertExpectations(t) // No Redis calls expected

	})

	t.Run("Redis Incr error", func(t *testing.T) {

		mockRedis := new(MockRedisClient)

		mockDB := new(MockDB)

		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockAppRow := new(MockRow)

		mockAppRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {

			var dest = args.Get(0).([]any)

			*(dest[0].(*int64)) = 100

		})

		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockAppRow)

		mockChatRow := new(MockRow)

		mockChatRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {

			var dest []any
			dest = args.Get(0).([]any)

			*(dest[0].(*int64)) = 200

		})

		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM chats WHERE application_id = ? AND number = ?", mock.AnythingOfType("[]interface {}")).Return(mockChatRow)

		mockRedis.On("Incr", mock.Anything, "chat:200:next_message_number").Return(int64(0), errors.New("redis incr error"))

		reqBody := strings.NewReader(`{"body":"test message"}`)

		req := httptest.NewRequest("POST", "/applications/app_token_redis_err/chats/1/messages", reqBody)

		req.Header.Set("Content-Type", "application/json")

		rr := httptest.NewRecorder()

		routerRedisIncrError := chi.NewRouter()

		routerRedisIncrError.Post("/applications/{token}/chats/{number}/messages", server.createMessage)

		routerRedisIncrError.ServeHTTP(rr, req)

		assert.Equal(t, net_http.StatusInternalServerError, rr.Code)

		mockDB.AssertExpectations(t)

		mockRedis.AssertExpectations(t)

	})

	t.Run("Enqueue error", func(t *testing.T) {

		mockRedis := new(MockRedisClient)

		mockDB := new(MockDB)

		server := &Server{redis: mockRedis, db: mockDB, sidekiqQueue: "default"}

		mockAppRow := new(MockRow)

		mockAppRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {

			var dest = args.Get(0).([]any)

			*(dest[0].(*int64)) = 100

		})

		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM applications WHERE token = ?", mock.AnythingOfType("[]interface {}")).Return(mockAppRow)

		mockChatRow := new(MockRow)

		mockChatRow.On("Scan", mock.Anything).Return(nil).Run(func(args mock.Arguments) {

			var dest = args.Get(0).([]any)

			*(dest[0].(*int64)) = 200

		})

		mockDB.On("QueryRowContext", mock.Anything, "SELECT id FROM chats WHERE application_id = ? AND number = ?", mock.AnythingOfType("[]interface {}")).Return(mockChatRow)

		mockRedis.On("Incr", mock.Anything, "chat:200:next_message_number").Return(int64(1), nil)

		mockRedis.On("LPush", mock.Anything, "queue:default", mock.Anything).Return(int64(0), errors.New("enqueue error"))

		reqBody := strings.NewReader(`{"body":"test message"}`)

		req := httptest.NewRequest("POST", "/applications/app_token_enqueue_err/chats/1/messages", reqBody)

		req.Header.Set("Content-Type", "application/json")

		rr := httptest.NewRecorder()

		routerEnqueueError := chi.NewRouter()

		routerEnqueueError.Post("/applications/{token}/chats/{number}/messages", server.createMessage)

		routerEnqueueError.ServeHTTP(rr, req)

		assert.Equal(t, net_http.StatusInternalServerError, rr.Code)

		mockDB.AssertExpectations(t)

		mockRedis.AssertExpectations(t)

	})

}
