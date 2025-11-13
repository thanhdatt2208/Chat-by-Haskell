#!/bin/bash

echo "🔗 LambdaLink Build Script"
echo "=========================="

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if stack is installed
if ! command -v stack &> /dev/null; then
    print_error "Stack is not installed. Please install Haskell Stack first."
    exit 1
fi

print_status "Setting up Stack..."
stack setup

print_status "Installing dependencies..."
stack build --only-dependencies

print_status "Building LambdaLink..."
if stack build; then
    print_status "✅ Build successful!"
    
    print_status "Creating directories..."
    mkdir -p uploads config
    
    if [ ! -f .env ]; then
        print_status "Creating .env file from template..."
        cp .env.example .env
    fi
    
    print_status "🚀 LambdaLink is ready to run!"
    echo ""
    echo "To start the server:"
    echo "  stack exec lambdalink"
    echo ""
    echo "To build the frontend:"
    echo "  cd frontend && npm install && npm start"
    echo ""
    echo "To run with Docker:"
    echo "  docker-compose up --build"
    
else
    print_error "❌ Build failed!"
    exit 1
fi
