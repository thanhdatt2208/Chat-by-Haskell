{-# LANGUAGE OverloadedStrings #-}

module LambdaLink.Chat
  ( initServerState
  , joinRoom
  , leaveRoom
  , sendMessage
  , broadcastToRoom
  , getRooms
  , getRoomUsers
  , addUserConnection
  , removeUserConnection
  , broadcastToUser
  ) where

import LambdaLink.Types
import Control.Concurrent.STM
import Control.Concurrent.Async
import Control.Monad (forM_, void)
import Control.Monad.IO.Class (liftIO)
import Data.Time (getCurrentTime)
import Data.UUID.V4 (nextRandom)
import qualified Data.Map.Strict as Map
import Data.Text (Text)                -- ✅ FIX: Add Text type import
import qualified Data.Text as T        -- (Optional, for convenience)

-- | Initialize server state
initServerState :: IO ServerState
initServerState = do
  rooms <- newTVarIO Map.empty
  users <- newTVarIO Map.empty
  files <- newTVarIO Map.empty
  transfers <- newTVarIO Map.empty
  connections <- newTVarIO Map.empty
  
  -- Create default general room
  let generalRoomId = RoomId "general"
  currentTime <- getCurrentTime
  let generalRoom = Room
        { roomId = generalRoomId
        , roomName = "General"
        , roomUsers = []
        , roomCreatedAt = currentTime
        }
  
  roomInfo <- newTVarIO generalRoom
  roomMessages <- newBroadcastTChanIO
  roomUsers <- newTVarIO Map.empty
  
  let roomState = RoomState
        { roomStateInfo = roomInfo
        , roomStateMessages = roomMessages
        , roomStateUsers = roomUsers
        }
  
  atomically $ modifyTVar' rooms (Map.insert generalRoomId roomState)
  
  pure ServerState
    { serverRooms = rooms
    , serverUsers = users
    , serverFiles = files
    , serverTransfers = transfers
    , serverConnections = connections
    }

-- | Add user connection for broadcasting
addUserConnection :: ServerState -> UserId -> IO (TChan ServerMessage)
addUserConnection serverState userId = do
  userChan <- newBroadcastTChanIO
  atomically $ modifyTVar' (serverConnections serverState) (Map.insert userId userChan)
  pure userChan

-- | Remove user connection
removeUserConnection :: ServerState -> UserId -> IO ()
removeUserConnection serverState userId =
  atomically $ modifyTVar' (serverConnections serverState) (Map.delete userId)

-- | Broadcast message to specific user
broadcastToUser :: ServerState -> UserId -> ServerMessage -> IO ()
broadcastToUser serverState userId message = do
  connections <- readTVarIO (serverConnections serverState)
  case Map.lookup userId connections of
    Just userChan -> atomically $ writeTChan userChan message
    Nothing -> pure ()

-- | Join a room
joinRoom :: ServerState -> RoomId -> User -> IO (Either Text ())
joinRoom serverState roomId user = do
  rooms <- readTVarIO (serverRooms serverState)
  case Map.lookup roomId rooms of
    Nothing -> pure $ Left "Room not found"
    Just roomState -> do
      atomically $ do
        modifyTVar' (roomStateUsers roomState) (Map.insert (userId user) user)
        roomInfo <- readTVar (roomStateInfo roomState)
        let updatedRoom = roomInfo { roomUsers = userId user : roomUsers roomInfo }
        writeTVar (roomStateInfo roomState) updatedRoom
        modifyTVar' (serverUsers serverState) (Map.insert (userId user) user)
      broadcastToRoom serverState roomId (UserJoined roomId user)
      pure $ Right ()

-- | Leave a room
leaveRoom :: ServerState -> RoomId -> UserId -> IO (Either Text ())
leaveRoom serverState roomId userId = do
  rooms <- readTVarIO (serverRooms serverState)
  case Map.lookup roomId rooms of
    Nothing -> pure $ Left "Room not found"
    Just roomState -> do
      atomically $ do
        modifyTVar' (roomStateUsers roomState) (Map.delete userId)
        roomInfo <- readTVar (roomStateInfo roomState)
        let updatedRoom = roomInfo { roomUsers = filter (/= userId) (roomUsers roomInfo) }
        writeTVar (roomStateInfo roomState) updatedRoom
      broadcastToRoom serverState roomId (UserLeft roomId userId)
      pure $ Right ()

-- | Send message to room
sendMessage :: ServerState -> RoomId -> UserId -> Text -> IO (Either Text ())
sendMessage serverState roomId fromUserId content = do
  rooms <- readTVarIO (serverRooms serverState)
  case Map.lookup roomId rooms of
    Nothing -> pure $ Left "Room not found"
    Just roomState -> do
      messageId <- nextRandom
      currentTime <- getCurrentTime
      let message = Message
            { messageId = messageId
            , messageFrom = fromUserId
            , messageRoom = roomId
            , messageType = TextMessage
            , messageContent = content
            , messageTimestamp = currentTime
            , messageFileId = Nothing
            }
      atomically $ writeTChan (roomStateMessages roomState) message
      broadcastToRoom serverState roomId (NewMessage message)
      pure $ Right ()

-- | Broadcast message to all users in a room
broadcastToRoom :: ServerState -> RoomId -> ServerMessage -> IO ()
broadcastToRoom serverState roomId message = do
  rooms <- readTVarIO (serverRooms serverState)
  case Map.lookup roomId rooms of
    Nothing -> pure ()
    Just roomState -> do
      roomUsers <- readTVarIO (roomStateUsers roomState)
      connections <- readTVarIO (serverConnections serverState)
      forM_ (Map.keys roomUsers) $ \userId ->
        case Map.lookup userId connections of
          Just userChan -> atomically $ writeTChan userChan message
          Nothing -> pure ()

-- | Get list of all rooms
getRooms :: ServerState -> IO [Room]
getRooms serverState = do
  rooms <- readTVarIO (serverRooms serverState)
  mapM (readTVarIO . roomStateInfo) (Map.elems rooms)

-- | Get users in a specific room
getRoomUsers :: ServerState -> RoomId -> IO [User]
getRoomUsers serverState roomId = do
  rooms <- readTVarIO (serverRooms serverState)
  case Map.lookup roomId rooms of
    Nothing -> pure []
    Just roomState -> do
      roomUsers <- readTVarIO (roomStateUsers roomState)
      pure $ Map.elems roomUsers
