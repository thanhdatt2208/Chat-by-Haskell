import React, {
  useEffect,
  useRef,
  useState,
} from 'react';

function App() {
  const [isLoggedIn, setIsLoggedIn] = useState(false);
  const [username, setUsername] = useState('');
  const [user, setUser] = useState(null);
  const [token, setToken] = useState('');
  const [ws, setWs] = useState(null);
  const [messages, setMessages] = useState([]);
  const [newMessage, setNewMessage] = useState('');
  const [currentRoom, setCurrentRoom] = useState('general');
  const [rooms, setRooms] = useState([]);
  const [users, setUsers] = useState([]);
  const messagesEndRef = useRef(null);

  const scrollToBottom = () => {
    messagesEndRef.current?.scrollIntoView({ behavior: "smooth" });
  };

  useEffect(() => {
    scrollToBottom();
  }, [messages]);

  const login = async () => {
    if (!username.trim()) return;

    // Skip HTTP login, go directly to WebSocket
    setIsLoggedIn(true);
    connectWebSocket();
  };

  const connectWebSocket = () => {
    const wsUrl = `ws://localhost:8765`;
    console.log('Connecting to WebSocket:', wsUrl);
    const websocket = new WebSocket(wsUrl);

    websocket.onopen = () => {
      console.log('WebSocket connected');
      // Send authentication
      websocket.send(JSON.stringify({ loginUsername: username }));
      setWs(websocket);
    };

    websocket.onmessage = (event) => {
      const message = JSON.parse(event.data);
      handleWebSocketMessage(message);
    };

    websocket.onclose = () => {
      console.log('WebSocket disconnected');
      setWs(null);
    };

    websocket.onerror = (error) => {
      console.error('WebSocket error:', error);
    };
  };

  const handleWebSocketMessage = (message) => {
    console.log('Received WebSocket message:', message);
    switch (message.tag) {
      case 'LoginResponse':
        // Handle login response from WebSocket
        if (message.contents && message.contents.loginUser) {
          setUser(message.contents.loginUser);
          setToken(message.contents.loginToken?.contents || '');
        }
        break;
      case 'NewMessage':
        console.log('Adding new message:', message.contents);
        setMessages(prev => [...prev, message.contents]);
        break;
      case 'UserJoined':
        console.log('User joined:', message.contents);
        break;
      case 'UserLeft':
        console.log('User left:', message.contents);
        break;
      case 'RoomsList':
        setRooms(message.contents);
        break;
      case 'UsersList':
        setUsers(message.contents);
        break;
      case 'FileUploaded':
        console.log('File uploaded:', message.contents);
        break;
      case 'FileChunkReceived':
        console.log('Chunk received:', message.contents);
        break;
      case 'FileTransferComplete':
        console.log('File transfer complete:', message.contents);
        break;
      case 'ErrorMessage':
        alert('Error: ' + message.contents);
        break;
      default:
        console.log('Unknown message:', message);
    }
  };

  const sendMessage = () => {
    if (!newMessage.trim() || !ws) return;

    const message = {
      tag: 'SendMessage',
      contents: [currentRoom, newMessage]
    };

    ws.send(JSON.stringify(message));
    setNewMessage('');
  };

  const joinRoom = (roomId) => {
    if (!ws) return;

    const message = {
      tag: 'JoinRoom',
      contents: roomId
    };

    ws.send(JSON.stringify(message));
    setCurrentRoom(roomId);
  };


  if (!isLoggedIn) {
    return (
      <div className="min-h-screen bg-gradient-to-br from-blue-900 to-purple-900 flex items-center justify-center">
        <div className="bg-white p-8 rounded-lg shadow-xl w-96">
          <h1 className="text-3xl font-bold text-center mb-8 text-gray-800">
            Room
          </h1>
          <p className="text-center text-gray-600 mb-6">
            Concurrent Haskell Chat
          </p>
          <div className="space-y-4">
            <input
              type="text"
              placeholder="Enter your username"
              value={username}
              onChange={(e) => setUsername(e.target.value)}
              onKeyPress={(e) => e.key === 'Enter' && login()}
              className="w-full p-3 border border-gray-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500"
            />
            <button
              onClick={login}
              className="w-full bg-blue-600 text-white p-3 rounded-lg hover:bg-blue-700 transition duration-200"
            >
              Join Chat
            </button>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="min-h-screen bg-gray-100 flex">
      {/* Sidebar */}
      <div className="w-64 bg-white shadow-lg">
        <div className="p-4 border-b">
          <h2 className="text-xl font-bold text-gray-800">LambdaLink</h2>
          <p className="text-sm text-gray-600">Welcome, {user?.userName}</p>
        </div>

        {/* Rooms */}
        <div className="p-4">
          <h3 className="text-lg font-semibold mb-2">Rooms</h3>
          <div className="space-y-2">
            <button
              onClick={() => joinRoom('general')}
              className={`w-full text-left p-2 rounded ${currentRoom === 'general' ? 'bg-blue-100 text-blue-800' : 'hover:bg-gray-100'
                }`}
            >
              # General
            </button>
          </div>
        </div>

      </div>

      {/* Main Chat Area */}
      <div className="flex-1 flex flex-col">
        {/* Chat Header */}
        <div className="bg-white shadow-sm p-4 border-b">
          <h2 className="text-xl font-semibold">#{currentRoom}</h2>
        </div>

        {/* Messages */}
        <div className="flex-1 overflow-y-auto p-4 space-y-3 bg-gray-50">
          {messages.map((message, index) => {
            const isCurrentUser = message.messageFrom?.userName === username;
            return (
              <div key={index} className={`flex ${isCurrentUser ? 'justify-end' : 'justify-start'}`}>
                <div className={`max-w-xs lg:max-w-md px-4 py-2 rounded-2xl ${isCurrentUser
                  ? 'bg-blue-500 text-white rounded-br-sm'
                  : 'bg-white text-gray-800 rounded-bl-sm shadow-sm'
                  }`}>
                  {!isCurrentUser && (
                    <div className="text-xs font-semibold mb-1 text-gray-600">
                      {message.messageFrom?.userName || 'Unknown User'}
                    </div>
                  )}
                  <p className="text-sm">{message.messageContent}</p>
                  <div className={`text-xs mt-1 ${isCurrentUser ? 'text-blue-100' : 'text-gray-500'
                    }`}>
                    {new Date(message.messageTimestamp).toLocaleTimeString([], {
                      hour: '2-digit',
                      minute: '2-digit'
                    })}
                  </div>
                </div>
              </div>
            );
          })}
          <div ref={messagesEndRef} />
        </div>

        {/* Message Input */}
        <div className="bg-white border-t p-4">
          <div className="flex items-end space-x-3">
            <div className="flex-1 relative">
              <input
                type="text"
                placeholder="Type a message..."
                value={newMessage}
                onChange={(e) => setNewMessage(e.target.value)}
                onKeyPress={(e) => e.key === 'Enter' && sendMessage()}
                className="w-full p-3 pr-12 border border-gray-300 rounded-full focus:outline-none focus:ring-2 focus:ring-blue-500 focus:border-transparent"
              />
              <button
                onClick={sendMessage}
                disabled={!newMessage.trim()}
                className="absolute right-2 top-1/2 transform -translate-y-1/2 bg-blue-500 text-white p-2 rounded-full hover:bg-blue-600 transition duration-200 disabled:bg-gray-300 disabled:cursor-not-allowed"
              >
                <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                  <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M12 19l9 2-9-18-9 18 9-2zm0 0v-8" />
                </svg>
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

export default App;
