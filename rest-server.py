#!/usr/bin/env python3
"""
LambdaLink REST API Server - Python Implementation
Provides HTTP REST endpoints matching the Haskell version
"""

from flask import Flask, request, jsonify
from flask_cors import CORS
import uuid
from datetime import datetime
import logging

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = Flask(__name__)
CORS(app)  # Enable CORS for all routes

# In-memory storage (in production, use a database)
users = {}
files = {}
auth_tokens = {}

@app.route('/health', methods=['GET'])
def health_check():
    """Health check endpoint"""
    return jsonify({"status": "healthy"})

@app.route('/api/login', methods=['POST'])
def login():
    """User login endpoint"""
    try:
        data = request.get_json()
        
        if not data or 'loginUsername' not in data:
            return jsonify({"error": "Username is required"}), 400
            
        username = data['loginUsername'].strip()
        
        if not username:
            return jsonify({"error": "Username cannot be empty"}), 400
            
        if len(username) > 50:
            return jsonify({"error": "Username too long"}), 400
        
        # Generate user and token
        user_id = str(uuid.uuid4())
        token = str(uuid.uuid4())
        current_time = datetime.now().isoformat()
        
        user = {
            "userId": user_id,
            "userName": username,
            "userStatus": "Online",
            "userJoinedAt": current_time
        }
        
        # Store user and token
        users[user_id] = user
        auth_tokens[token] = user
        
        response = {
            "loginToken": {"contents": token},
            "loginUser": user
        }
        
        logger.info(f"User logged in: {username} (ID: {user_id})")
        return jsonify(response)
        
    except Exception as e:
        logger.error(f"Login error: {e}")
        return jsonify({"error": "Internal server error"}), 500

@app.route('/api/files', methods=['GET'])
def list_files():
    """List all files"""
    try:
        file_list = list(files.values())
        return jsonify(file_list)
    except Exception as e:
        logger.error(f"List files error: {e}")
        return jsonify({"error": "Internal server error"}), 500

@app.route('/api/files/<file_id>', methods=['GET'])
def download_file(file_id):
    """Download a specific file"""
    try:
        if file_id not in files:
            return jsonify({"error": "File not found"}), 404
            
        file_info = files[file_id]
        # In a real implementation, you'd return the actual file data
        return jsonify({
            "message": f"File download: {file_info['fileName']}",
            "fileInfo": file_info
        })
        
    except Exception as e:
        logger.error(f"Download file error: {e}")
        return jsonify({"error": "Internal server error"}), 500

@app.route('/api/users', methods=['GET'])
def list_users():
    """List all users (bonus endpoint)"""
    try:
        user_list = list(users.values())
        return jsonify(user_list)
    except Exception as e:
        logger.error(f"List users error: {e}")
        return jsonify({"error": "Internal server error"}), 500

@app.route('/api/validate-token', methods=['POST'])
def validate_token():
    """Validate authentication token"""
    try:
        data = request.get_json()
        
        if not data or 'token' not in data:
            return jsonify({"error": "Token is required"}), 400
            
        token = data['token']
        
        if token in auth_tokens:
            user = auth_tokens[token]
            return jsonify({"valid": True, "user": user})
        else:
            return jsonify({"valid": False}), 401
            
    except Exception as e:
        logger.error(f"Token validation error: {e}")
        return jsonify({"error": "Internal server error"}), 500

@app.errorhandler(404)
def not_found(error):
    return jsonify({"error": "Endpoint not found"}), 404

@app.errorhandler(500)
def internal_error(error):
    return jsonify({"error": "Internal server error"}), 500

if __name__ == '__main__':
    print("🔗 LambdaLink REST API Server")
    print("=============================")
    print("🌐 Server: http://localhost:3000")
    print("📋 Endpoints:")
    print("   GET  /health")
    print("   POST /api/login")
    print("   GET  /api/files")
    print("   GET  /api/files/<id>")
    print("   GET  /api/users")
    print("   POST /api/validate-token")
    print("")
    print("🧪 Test with curl:")
    print("   curl -X POST http://localhost:3000/api/login \\")
    print("        -H 'Content-Type: application/json' \\")
    print("        -d '{\"loginUsername\": \"Alice\"}'")
    print("")
    
    app.run(host='localhost', port=8080, debug=True)
