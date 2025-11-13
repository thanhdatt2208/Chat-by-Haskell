#!/usr/bin/env python3
"""
LambdaLink Demo Server - Python Implementation
A simple demonstration of the LambdaLink chat system functionality
"""

import asyncio
import websockets
import json
import uuid
from datetime import datetime
from typing import Dict, Set, List
import logging

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

class LambdaLinkServer:
    def __init__(self):
        self.rooms: Dict[str, Set[websockets.WebSocketServerProtocol]] = {"general": set()}
        self.users: Dict[websockets.WebSocketServerProtocol, dict] = {}
        self.messages: List[dict] = []
        
    async def register_user(self, websocket, username: str):
        """Register a new user"""
        user_id = str(uuid.uuid4())
        user = {
            "userId": user_id,
            "userName": username,
            "userStatus": "Online",
            "userJoinedAt": datetime.now().isoformat()
        }
        
        self.users[websocket] = user
        self.rooms["general"].add(websocket)
        
        # Send login response
        response = {
            "tag": "LoginResponse",
            "contents": {
                "loginToken": {"contents": str(uuid.uuid4())},
                "loginUser": user
            }
        }
        await websocket.send(json.dumps(response))
        
        # Broadcast user joined
        join_message = {
            "tag": "UserJoined",
            "contents": ["general", user]
        }
        await self.broadcast_to_room("general", join_message, exclude=websocket)
        
        logger.info(f"User {username} joined (ID: {user_id})")
        
    async def handle_message(self, websocket, data):
        """Handle incoming WebSocket messages"""
        try:
            message = json.loads(data)
            
            if message.get("loginUsername"):
                # Handle login
                await self.register_user(websocket, message["loginUsername"])
                
            elif message.get("tag") == "SendMessage":
                # Handle chat message
                room_id, content = message["contents"]
                await self.handle_chat_message(websocket, room_id, content)
                
            elif message.get("tag") == "GetRooms":
                # Send rooms list
                rooms_response = {
                    "tag": "RoomsList",
                    "contents": [
                        {
                            "roomId": "general",
                            "roomName": "General",
                            "roomUsers": [self.users[ws]["userId"] for ws in self.rooms["general"]],
                            "roomCreatedAt": datetime.now().isoformat()
                        }
                    ]
                }
                await websocket.send(json.dumps(rooms_response))
                
        except json.JSONDecodeError:
            logger.error("Invalid JSON received")
        except Exception as e:
            logger.error(f"Error handling message: {e}")
            
    async def handle_chat_message(self, websocket, room_id: str, content: str):
        """Handle chat message"""
        if websocket not in self.users:
            return
            
        user = self.users[websocket]
        message = {
            "messageId": str(uuid.uuid4()),
            "messageFrom": user,
            "messageRoom": room_id,
            "messageType": "TextMessage",
            "messageContent": content,
            "messageTimestamp": datetime.now().isoformat(),
            "messageFileId": None
        }
        
        self.messages.append(message)
        
        # Broadcast to room
        broadcast_message = {
            "tag": "NewMessage",
            "contents": message
        }
        await self.broadcast_to_room(room_id, broadcast_message)
        
        logger.info(f"Message from {user['userName']}: {content}")
        
    async def broadcast_to_room(self, room_id: str, message: dict, exclude=None):
        """Broadcast message to all users in a room"""
        if room_id not in self.rooms:
            return
            
        disconnected = set()
        for websocket in self.rooms[room_id]:
            if websocket == exclude:
                continue
                
            try:
                await websocket.send(json.dumps(message))
            except websockets.exceptions.ConnectionClosed:
                disconnected.add(websocket)
                
        # Clean up disconnected clients
        for websocket in disconnected:
            await self.unregister_user(websocket)
            
    async def unregister_user(self, websocket):
        """Unregister a user"""
        if websocket in self.users:
            user = self.users[websocket]
            logger.info(f"User {user['userName']} disconnected")
            
            # Remove from rooms
            for room_users in self.rooms.values():
                room_users.discard(websocket)
                
            # Remove from users
            del self.users[websocket]
            
            # Broadcast user left
            leave_message = {
                "tag": "UserLeft",
                "contents": ["general", user["userId"]]
            }
            await self.broadcast_to_room("general", leave_message)
            
    async def handle_client(self, websocket):
        """Handle new WebSocket connection"""
        logger.info(f"New connection from {websocket.remote_address}")
        
        try:
            async for message in websocket:
                await self.handle_message(websocket, message)
        except websockets.exceptions.ConnectionClosed:
            pass
        finally:
            await self.unregister_user(websocket)

async def main():
    server = LambdaLinkServer()
    
    print("🔗 LambdaLink Demo Server Starting...")
    print("=====================================")
    print("🌐 WebSocket server: ws://localhost:8765")
    print("🎯 Open multiple browser tabs and connect!")
    print("📝 Use the browser console to test:")
    print("   const ws = new WebSocket('ws://localhost:8765');")
    print("   ws.onmessage = (e) => console.log(JSON.parse(e.data));")
    print("   ws.send(JSON.stringify({loginUsername: 'Alice'}));")
    print("   ws.send(JSON.stringify({tag: 'SendMessage', contents: ['general', 'Hello!']}));")
    print("")
    
    # Start WebSocket server
    async with websockets.serve(
        server.handle_client, 
        "localhost", 8765
    ):
        await asyncio.Future()  # Run forever

if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\n👋 LambdaLink Demo Server stopped")
