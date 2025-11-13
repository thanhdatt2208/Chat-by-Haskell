{-# LANGUAGE OverloadedStrings #-}

module LambdaLink.Server
  ( runServer
  , handleWebSocket
  , handleRestAPI
  ) where

import LambdaLink.Types
import qualified LambdaLink.Config as Config
import LambdaLink.Auth
import LambdaLink.Chat
import LambdaLink.File

import Control.Concurrent.Async
import Control.Concurrent.STM
import Control.Exception (bracket, finally)
import Control.Monad (forever, void)
import Data.Aeson (encode, decode, object, (.=))
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.ByteString.Lazy as LBS
import Network.HTTP.Types.Status
import Network.Wai
import Network.Wai.Handler.Warp (run)
import Network.Wai.Handler.WebSockets (websocketsOr)
import Network.Wai.Middleware.Cors
import qualified Network.WebSockets as WS
import Web.Scotty hiding (json)
import qualified Web.Scotty as Scotty

-- | Run the main server
runServer :: Config.Config -> IO ()
runServer config = do
  putStrLn $
    "Starting LambdaLink server on "
      ++ Config.serverHost (Config.configServer config)
      ++ ":" ++ show (Config.serverPort (Config.configServer config))

  -- Initialize server state
  serverState <- initServerState
  authState <- initAuthState

  -- Create REST API
  restApp <- handleRestAPI serverState authState config
  let wsApp =
        websocketsOr
          WS.defaultConnectionOptions
          (handleWebSocket serverState authState config)
          restApp

  -- Run the combined WebSocket + REST server
  run (Config.serverPort (Config.configServer config)) wsApp

-- | Handle WebSocket connections
handleWebSocket :: ServerState -> AuthState -> Config.Config -> WS.ServerApp
handleWebSocket serverState authState _config pending = do
  putStrLn "New WebSocket connection"

  -- Accept the connection
  conn <- WS.acceptRequest pending

  -- Authenticate user on connection
  authResult <- authenticateConnection conn authState
  case authResult of
    Left err -> do
      putStrLn $ "Authentication failed: " ++ T.unpack err
      WS.sendTextData conn $ encode $ ErrorMessage err
    Right user -> do
      putStrLn $ "User authenticated: " ++ T.unpack (userName user)

      -- Add user connection
      userChan <- addUserConnection serverState (userId user)

      -- Manage threads
      bracket
        (pure ())
        (\_ -> cleanup serverState user)
        (\_ -> do
           broadcaster <- async $ messageBroadcaster conn userChan
           receiver <- async $ messageReceiver conn serverState _config user
           void $ waitEitherCancel broadcaster receiver
        )

-- | Authenticate WebSocket connection
authenticateConnection :: WS.Connection -> AuthState -> IO (Either Text User)
authenticateConnection conn authState = do
  msg <- WS.receiveData conn
  case decode msg of
    Just (LoginRequest username) -> do
      result <- authenticateUser authState username
      case result of
        Left err -> pure $ Left err
        Right loginResp -> do
          WS.sendTextData conn $ encode loginResp
          pure $ Right $ loginUser loginResp
    _ -> pure $ Left "Invalid authentication message"

-- | Cleanup when user disconnects
cleanup :: ServerState -> User -> IO ()
cleanup serverState user = do
  putStrLn $ "User disconnected: " ++ T.unpack (userName user)
  removeUserConnection serverState (userId user)
  rooms <- getRooms serverState
  mapM_ (\room -> leaveRoom serverState (roomId room) (userId user)) rooms

-- | Broadcast messages to WebSocket client
messageBroadcaster :: WS.Connection -> TChan ServerMessage -> IO ()
messageBroadcaster conn userChan = forever $ do
  msg <- atomically $ readTChan userChan
  WS.sendTextData conn $ encode msg

-- | Receive and handle messages from WebSocket client
messageReceiver :: WS.Connection -> ServerState -> Config.Config -> User -> IO ()
messageReceiver conn serverState config user = forever $ do
  msg <- WS.receiveData conn
  case decode msg of
    Just clientMsg -> handleClientMessage serverState config user clientMsg
    Nothing -> WS.sendTextData conn $ encode $ ErrorMessage "Invalid message format"

-- | Handle client messages
handleClientMessage :: ServerState -> Config.Config -> User -> ClientMessage -> IO ()
handleClientMessage serverState config user clientMsg =
  case clientMsg of
    JoinRoom roomId -> do
      result <- joinRoom serverState roomId user
      either (broadcastError serverState user) (const $ pure ()) result

    LeaveRoom roomId -> do
      result <- leaveRoom serverState roomId (userId user)
      either (broadcastError serverState user) (const $ pure ()) result

    SendMessage roomId content -> do
      result <- sendMessage serverState roomId (userId user) content
      either (broadcastError serverState user) (const $ pure ()) result

    StartFileUpload fileInfo -> do
      result <-
        initFileUpload serverState
          (Config.configFile config)
          (userId user)
          (fileName fileInfo)
          (fileType fileInfo)
          (fileSize fileInfo)
      case result of
        Left err -> broadcastError serverState user err
        Right fileId ->
          broadcastToUser serverState (userId user)
            (FileUploaded fileInfo {fileId = fileId})

    UploadChunk chunk -> do
      result <- uploadChunk serverState (Config.configFile config) chunk
      either
        (broadcastError serverState user)
        (const $ broadcastToUser serverState (userId user)
          (FileChunkReceived (chunkFileId chunk) (chunkIndex chunk)))
        result

    CompleteFileUpload fileId -> do
      result <- completeFileUpload serverState (Config.configFile config) fileId
      either
        (broadcastToUser serverState (userId user) . FileTransferFailed fileId)
        (const $ broadcastToUser serverState (userId user)
          (FileTransferComplete fileId))
        result

    RequestFile fileId -> do
      result <- downloadFile serverState (Config.configFile config) fileId
      case result of
        Left err -> broadcastError serverState user err
        Right _ -> pure () -- file sent via REST

    GetRooms -> do
      rooms <- getRooms serverState
      broadcastToUser serverState (userId user) (RoomsList rooms)

    GetUsers roomId -> do
      users <- getRoomUsers serverState roomId
      broadcastToUser serverState (userId user) (UsersList roomId users)

-- | Helper to send an error message to a user
broadcastError :: ServerState -> User -> Text -> IO ()
broadcastError serverState user err =
  broadcastToUser serverState (userId user) (ErrorMessage err)

-- | Handle REST API endpoints
handleRestAPI :: ServerState -> AuthState -> Config.Config -> IO Application
handleRestAPI serverState authState config = do
  app <- scottyApp $ do
    -- Health check
    get "/health" $
      Scotty.json $ object ["status" .= ("healthy" :: Text)]

    -- Login endpoint
    post "/api/login" $ do
      loginReq <- jsonData :: ActionM LoginRequest
      result <- liftIO $ authenticateUser authState (loginUsername loginReq)
      case result of
        Left err -> do
          status badRequest400
          Scotty.json $ object ["error" .= err]
        Right loginResp -> Scotty.json loginResp

    -- File download endpoint
    get "/api/files/:fileId" $ do
      fileIdParam <- param "fileId"
      case reads (T.unpack fileIdParam) of
        [(fileUUID, "")] -> do
          result <- liftIO $
            downloadFile serverState (Config.configFile config) (FileId fileUUID)
          case result of
            Left err -> do
              status notFound404
              Scotty.json $ object ["error" .= err]
            Right fileData -> do
              setHeader "Content-Type" "application/octet-stream"
              raw $ LBS.fromStrict fileData
        _ -> do
          status badRequest400
          Scotty.json $ object ["error" .= ("Invalid file ID" :: Text)]

    -- List files endpoint
    get "/api/files" $ do
      files <- liftIO $ listFiles serverState
      Scotty.json files

    -- Serve static frontend
    get "/" $ file "frontend/public/index.html"
    get "/static/:file" $ do
      filename <- param "file"
      file $ "frontend/public/" ++ T.unpack filename

  pure $ cors (const $ Just corsPolicy) app

-- | CORS policy
corsPolicy :: CorsResourcePolicy
corsPolicy =
  CorsResourcePolicy
    { corsOrigins = Nothing
    , corsMethods = ["GET", "POST", "PUT", "DELETE", "OPTIONS"]
    , corsRequestHeaders = ["Content-Type", "Authorization"]
    , corsExposedHeaders = Nothing
    , corsMaxAge = Nothing
    , corsVaryOrigin = False
    , corsRequireOrigin = False
    , corsIgnoreFailures = False
    }
