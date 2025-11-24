#!/bin/bash
set -e

# This script is the single entrypoint for the container.
# It fixes line endings and then executes the correct service.

# 1. Fix line endings on all shell scripts. This is crucial for WSL environments.
dos2unix /app/docker/*.sh

# 2. Check the first argument passed to the script.
case "$1" in
  api)
    echo "[entrypoint] Running database migrations..."
    bin/rails db:migrate
    echo "[entrypoint] Database migrations finished."
    exec bash /app/docker/rails-server.sh
    ;;
  worker)
    exec bash /app/docker/sidekiq.sh
    ;;
  *)
    # Change to app directory for other commands like rspec
    cd /app || exit

    # If the command is 'bundle exec rspec', prepare the test database first.
    if [[ "$1" == "bundle" && "$2" == "exec" && "$3" == "rspec" ]]; then
      echo "[entrypoint] Preparing test database..."      
      # Construct the DATABASE_URL for the test environment to ensure
      # the migrate command targets the correct database.
      DB_HOST="${DATABASE_HOST:-db}"
      DB_USER="${DATABASE_USERNAME:-root}"
      DB_PASS="${DATABASE_PASSWORD:-root}"
      DB_NAME_TEST="${DATABASE_NAME_TEST:-chat_system_test}"
      export DATABASE_URL="mysql2://${DB_USER}:${DB_PASS}@${DB_HOST}/${DB_NAME_TEST}"
      
      echo "[entrypoint] Creating and migrating test database: ${DB_NAME_TEST}"
      # Force the environment to 'test' for the migration commands
      echo "[entrypoint] Running db:create db:migrate for RAILS_ENV=test"
      RAILS_ENV=test bin/rails db:create db:migrate
      echo "[entrypoint] Finished db:create db:migrate"

      echo "[entrypoint] Test database is ready."

      # Unset the DATABASE_URL so it doesn't interfere with RSpec's normal config loading
      unset DATABASE_URL
    fi
    exec "$@" # Execute the original command (e.g., bundle exec rspec)
    ;;
esac
