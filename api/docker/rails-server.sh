#!/usr/bin/env bash
set -euo pipefail

# Change to app directory
cd /app || exit

echo "[rails] Booting API server"

# Environment variables with defaults
DB_HOST="${DATABASE_HOST:-db}"
DB_USER="${DATABASE_USERNAME:-root}"
DB_PASS="${DATABASE_PASSWORD:-root}"
DB_NAME="${DATABASE_NAME:-chat_system_development}"
ES_URL="${ELASTICSEARCH_URL:-http://elasticsearch:9200}"
REDIS_URL="${REDIS_URL:-redis://redis:6379/0}"

MAX_WAIT=120  # maximum wait for a service in seconds

wait_for_mysql() {
  echo "[rails] Waiting for MySQL at ${DB_HOST}..."
  SECONDS=0
  until mysql -h "${DB_HOST}" -u "${DB_USER}" -p"${DB_PASS}" -e "SELECT 1" >/dev/null 2>&1; do
    sleep 2
    if [ $SECONDS -gt $MAX_WAIT ]; then
      echo "[rails][ERROR] MySQL did not become ready in $MAX_WAIT seconds"
      exit 1
    fi
  done
  echo "[rails] MySQL is ready."
}

wait_for_redis() {
  echo "[rails] Waiting for Redis at ${REDIS_URL}..."
  SECONDS=0
  until bundle exec ruby -e "require 'bundler/setup'; require 'redis'; Redis.new(url: '${REDIS_URL}').ping" >/dev/null 2>&1; do
    sleep 2
    if [ $SECONDS -gt $MAX_WAIT ]; then
      echo "[rails][ERROR] Redis did not become ready in $MAX_WAIT seconds"
      exit 1
    fi
  done
  echo "[rails] Redis is ready."
}

wait_for_elasticsearch() {
  echo "[rails] Waiting for Elasticsearch at ${ES_URL}..."
  SECONDS=0
  until curl -s "${ES_URL}" >/dev/null 2>&1; do
    sleep 2
    if [ $SECONDS -gt $MAX_WAIT ]; then
      echo "[rails][ERROR] Elasticsearch did not become ready in $MAX_WAIT seconds"
      exit 1
    fi
  done
  echo "[rails] Elasticsearch is ready."
}

# Run waiters
wait_for_mysql
wait_for_redis
wait_for_elasticsearch

# Ensure database exists and migrate
echo "[rails] Ensuring database exists..."
bundle exec rails db:create > /dev/null 2>&1 || echo "[rails] Database already exists or creation failed (expected if already exists)."

echo "[rails] Running migrations..."
bundle exec rails db:migrate > /dev/null 2>&1

echo "[rails] Ensuring Elasticsearch index..."
bundle exec rails runner "Message.__elasticsearch__.create_index! unless Message.__elasticsearch__.index_exists?"

echo "[rails] Removing stale server.pid..."
rm -f /app/tmp/pids/server.pid

echo "[rails] Starting Puma..."
exec bundle exec puma -C config/puma.rb
