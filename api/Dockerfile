FROM ruby:3.2.3

ENV APP_ROOT=/app
WORKDIR $APP_ROOT

ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update -y && apt-get install -y --no-install-recommends \
    build-essential \
    default-mysql-client \
    nodejs \
    curl \
    dos2unix \
    git \
  && rm -rf /var/lib/apt/lists/*

# Install Bundler
RUN gem install bundler -N

# Copy only Gemfile & Gemfile.lock first to leverage caching
COPY Gemfile Gemfile.lock ./

# Install gems inside image
RUN bundle install --jobs=4 --retry=3

# Copy the rest of the app
COPY . .

# Copy docker helper scripts
COPY docker/ docker/

# Fix permissions (optional)
RUN chmod +x docker/*.sh

# Entrypoint
ENTRYPOINT ["/app/docker/entrypoint.sh"]
