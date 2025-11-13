# Multi-stage build for LambdaLink  
FROM haskell:9.4 AS builder

# Install system dependencies
RUN apt-get update && apt-get install -y \
    git \
    pkg-config \
    libssl-dev \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Set working directory
WORKDIR /app

# Copy cabal and stack files
COPY lambdalink.cabal stack.yaml stack.yaml.lock* ./

# Install dependencies
RUN stack setup --install-ghc
RUN stack build --only-dependencies --install-ghc

# Copy source code
COPY src/ ./src/
COPY config/ ./config/

# Build the application
RUN stack build --copy-bins --local-bin-path /app/bin

# Production stage
FROM ubuntu:22.04

# Install runtime dependencies
RUN apt-get update && apt-get install -y \
    ca-certificates \
    netbase \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Create app user
RUN useradd -m -s /bin/bash lambdalink

# Set working directory
WORKDIR /app

# Copy binary from builder stage
COPY --from=builder /app/bin/lambdalink /app/lambdalink
COPY --from=builder /app/config/ /app/config/

# Create uploads directory
RUN mkdir -p /app/uploads && chown -R lambdalink:lambdalink /app

# Switch to app user
USER lambdalink

# Expose port
EXPOSE 8080

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -f http://localhost:8080/health || exit 1

# Run the application
CMD ["./lambdalink"]
