#!/bin/bash

# LambdaLink Development Setup Script
# This script sets up the development environment for all team members

set -e

echo "🔗 Setting up LambdaLink development environment..."

# Check if Stack is installed
if ! command -v stack &> /dev/null; then
    echo "❌ Stack is not installed. Please install it first:"
    echo "   curl -sSL https://get.haskellstack.org/ | sh"
    exit 1
fi

# Check if Node.js is installed
if ! command -v node &> /dev/null; then
    echo "❌ Node.js is not installed. Please install Node.js 18+ first"
    exit 1
fi

echo "✅ Prerequisites check passed"

# Clean previous builds
echo "🧹 Cleaning previous builds..."
stack clean
rm -rf .stack-work

# Setup Stack and install GHC
echo "🏗️  Setting up Haskell toolchain..."
stack setup

# Build the project
echo "🔨 Building Haskell backend..."
if stack build; then
    echo "✅ Backend build successful"
else
    echo "❌ Backend build failed. Trying with --allow-newer flag..."
    if stack build --allow-newer; then
        echo "✅ Backend build successful with relaxed constraints"
    else
        echo "❌ Backend build failed completely"
        exit 1
    fi
fi

# Setup frontend
echo "🎨 Setting up React frontend..."
cd frontend
if command -v yarn &> /dev/null; then
    yarn install
else
    npm install
fi
cd ..

echo "🎉 Setup complete!"
echo ""
echo "To run the application:"
echo "1. Start backend:  stack exec lambdalink"
echo "2. Start frontend: cd frontend && yarn start (or npm start)"
echo "3. Open browser:   http://localhost:3000"
echo ""
echo "The frontend will proxy API calls to backend at localhost:8080"
