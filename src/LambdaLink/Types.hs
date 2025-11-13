{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE OverloadedStrings #-}

module LambdaLink.Types
  ( -- * User Types
    UserId(..)
  , User(..)
  , UserStatus(..)
    -- * Chat Types
  , RoomId(..)
  , Room(..)
  , Message(..)
  , MessageType(..)
    -- * File Types
  , FileId(..)
  , FileInfo(..)
  , FileChunk(..)
  , FileTransfer(..)
  , TransferStatus(..)
    -- * WebSocket Messages
  , ClientMessage(..)
  , ServerMessage(..)
    -- * Server State
  , ServerState(..)
  , RoomState(..)
    -- * Authentication
  , AuthToken(..)
  , LoginRequest(..)
  , LoginResponse(..)
  ) where

import Data.Aeson
import Data.Text (Text)
import Data.Time (UTCTime)
import Data.UUID (UUID)
import GHC.Generics
import qualified Data.Map.Strict as Map
import Control.Concurrent.STM

-- | User identifier
newtype UserId = UserId UUID
  deriving (Eq, Ord, Show, Generic, ToJSON, FromJSON)

-- | User status
data UserStatus = Online | Away | Offline
  deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | User information
data User = User
  { userId :: UserId
  , userName :: Text
  , userStatus :: UserStatus
  , userJoinedAt :: UTCTime
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Room identifier
newtype RoomId = RoomId Text
  deriving (Eq, Ord, Show, Generic, ToJSON, FromJSON)

-- | Chat room
data Room = Room
  { roomId :: RoomId
  , roomName :: Text
  , roomUsers :: [UserId]
  , roomCreatedAt :: UTCTime
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Message types
data MessageType = TextMessage | FileMessage | SystemMessage
  deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Chat message
data Message = Message
  { messageId :: UUID
  , messageFrom :: UserId
  , messageRoom :: RoomId
  , messageType :: MessageType
  , messageContent :: Text
  , messageTimestamp :: UTCTime
  , messageFileId :: Maybe FileId
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | File identifier
newtype FileId = FileId UUID
  deriving (Eq, Ord, Show, Generic, ToJSON, FromJSON)

-- | File information
data FileInfo = FileInfo
  { fileId :: FileId
  , fileName :: Text
  , fileSize :: Integer
  , fileType :: Text
  , fileUploadedBy :: UserId
  , fileUploadedAt :: UTCTime
  , fileChunkCount :: Int
  , fileChecksum :: Text
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | File chunk
data FileChunk = FileChunk
  { chunkFileId :: FileId
  , chunkIndex :: Int
  , chunkData :: Text  -- Base64 encoded
  , chunkSize :: Int
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Transfer status
data TransferStatus = Pending | InProgress | Completed | Failed
  deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | File transfer tracking
data FileTransfer = FileTransfer
  { transferId :: UUID
  , transferFileId :: FileId
  , transferUserId :: UserId
  , transferStatus :: TransferStatus
  , transferProgress :: Double
  , transferStartedAt :: UTCTime
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Authentication token
-- | Authentication token
newtype AuthToken = AuthToken Text
  deriving (Eq, Ord, Show, Generic, ToJSON, FromJSON)


-- | Login request
data LoginRequest = LoginRequest
  { loginUsername :: Text
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Login response
data LoginResponse = LoginResponse
  { loginToken :: AuthToken
  , loginUser :: User
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Client-to-server messages
data ClientMessage
  = JoinRoom RoomId
  | LeaveRoom RoomId
  | SendMessage RoomId Text
  | StartFileUpload FileInfo
  | UploadChunk FileChunk
  | CompleteFileUpload FileId
  | RequestFile FileId
  | GetRooms
  | GetUsers RoomId
  deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Server-to-client messages
data ServerMessage
  = UserJoined RoomId User
  | UserLeft RoomId UserId
  | NewMessage Message
  | RoomsList [Room]
  | UsersList RoomId [User]
  | FileUploaded FileInfo
  | FileChunkReceived FileId Int
  | FileTransferComplete FileId
  | FileTransferFailed FileId Text
  | ErrorMessage Text
  deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Room state with STM
data RoomState = RoomState
  { roomStateInfo :: TVar Room
  , roomStateMessages :: TChan Message
  , roomStateUsers :: TVar (Map.Map UserId User)
  }

-- | Global server state
data ServerState = ServerState
  { serverRooms :: TVar (Map.Map RoomId RoomState)
  , serverUsers :: TVar (Map.Map UserId User)
  , serverFiles :: TVar (Map.Map FileId FileInfo)
  , serverTransfers :: TVar (Map.Map UUID FileTransfer)
  , serverConnections :: TVar (Map.Map UserId (TChan ServerMessage))
  }
