# LambdaLink Makefile

.PHONY: build run clean test docker frontend help

# Default target
help:
	@echo "LambdaLink - Concurrent Haskell Chat & File Sharing System"
	@echo ""
	@echo "Available targets:"
	@echo "  build     - Build the Haskell backend"
	@echo "  run       - Run the backend server"
	@echo "  frontend  - Build and run the React frontend"
	@echo "  docker    - Build and run with Docker Compose"
	@echo "  clean     - Clean build artifacts"
	@echo "  test      - Run tests"
	@echo "  help      - Show this help message"

# Build the Haskell backend
build:
	@echo "🔨 Building LambdaLink backend..."
	stack build

# Run the backend server
run: build
	@echo "🚀 Starting LambdaLink server..."
	stack exec lambdalink

# Build and run frontend
frontend:
	@echo "🎨 Building React frontend..."
	cd frontend && npm install && npm start

# Docker deployment
docker:
	@echo "🐳 Starting with Docker Compose..."
	docker-compose up --build

# Clean build artifacts
clean:
	@echo "🧹 Cleaning build artifacts..."
	stack clean
	rm -rf frontend/build
	rm -rf frontend/node_modules

# Run tests (placeholder)
test:
	@echo "🧪 Running tests..."
	stack test

# Development setup
setup:
	@echo "⚙️ Setting up development environment..."
	stack setup
	cd frontend && npm install
	mkdir -p uploads config
	cp .env.example .env
