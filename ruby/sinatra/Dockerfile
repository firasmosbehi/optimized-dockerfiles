# ==============================================================================
# STAGE 1: Build Stage
# ==============================================================================
FROM ruby:3.3.0-alpine AS builder

WORKDIR /app

# Compiler for native extensions (nio4r, puma)
RUN apk add --no-cache build-base

# Copy Gemfile first for better layer caching
COPY Gemfile Gemfile.lock ./

# Install gems
RUN bundle config set --local deployment 'true' && \
    bundle config set --local without 'development test' && \
    bundle install -j4 --retry 3

# ==============================================================================
# STAGE 2: Runtime Stage
# ==============================================================================
FROM ruby:3.3.0-alpine

# Add metadata
LABEL maintainer="Firas Mosbahi"
LABEL description="Optimized Sinatra application"

# Create non-root user
RUN addgroup -S sinatra && adduser -S sinatra -G sinatra

WORKDIR /app

# Copy gems from builder
COPY --from=builder /usr/local/bundle /usr/local/bundle
COPY --from=builder /app/vendor/bundle /app/vendor/bundle

# Copy application
COPY --chown=sinatra:sinatra . .

# Switch to non-root user
USER sinatra

# Expose port
EXPOSE 4567

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://127.0.0.1:4567/health || exit 1

# Start the application
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb", "config.ru"]
