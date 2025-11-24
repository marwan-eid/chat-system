#!/usr/bin/env bash
set -euo pipefail

cd /app || exit
echo "[sidekiq] Booting worker"

DB_HOST="${DATABASE_HOST:-db}"
DB_USER="${DATABASE_USERNAME:-root}"
DB_PASS="${DATABASE_PASSWORD:-root}"
REDIS_URL="${REDIS_URL:-redis://redis:6379/0}"
ES_URL="${ELASTICSEARCH_URL:-http://elasticsearch:9200}"
MAX_WAIT=120  # maximum wait for a service in seconds

wait_for_mysql() {
  echo "[sidekiq] Waiting for MySQL at ${DB_HOST}..."
  SECONDS=0
  until mysql -h "${DB_HOST}" -u "${DB_USER}" -p"${DB_PASS}" -e "SELECT 1" >/dev/null 2>&1; do
    sleep 2
    if [ $SECONDS -gt $MAX_WAIT ]; then
      echo "[sidekiq][ERROR] MySQL did not become ready in $MAX_WAIT seconds"
      exit 1
    fi
  done
  echo "[sidekiq] MySQL is ready."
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
  echo "[sidekiq] Waiting for Elasticsearch at ${ES_URL}..."
  SECONDS=0
  until curl -s "${ES_URL}" >/dev/null 2>&1; do
    sleep 2
    if [ $SECONDS -gt $MAX_WAIT ]; then
      echo "[sidekiq][ERROR] Elasticsearch did not become ready in $MAX_WAIT seconds"
      exit 1
    fi
  done
  echo "[sidekiq] Elasticsearch is ready."
}

wait_for_mysql
wait_for_redis
wait_for_elasticsearch

echo "[sidekiq] Checking pending migrations..."
if bundle exec rails db:abort_if_pending_migrations; then
  echo "[sidekiq] No pending migrations."
else
  echo "[sidekiq] Pending migrations detected; waiting for API service..."
  sleep 5
fi

echo "[sidekiq] Starting Sidekiq..."
exec bundle exec sidekiq -C ./config/sidekiq.yml
