{-# LANGUAGE OverloadedStrings #-}

module LambdaLink.File
  ( initFileUpload
  , uploadChunk
  , completeFileUpload
  , downloadFile
  , getFileInfo
  , listFiles
  , deleteFile
  , validateFileChunk
  ) where

import LambdaLink.Types
import LambdaLink.Config
import Control.Concurrent.STM
import Control.Concurrent.Async
import Control.Monad (when, unless, foldM, filterM)
import Control.Monad.IO.Class (liftIO)
import Data.Text (Text)
import Data.Text.Encoding (encodeUtf8, decodeUtf8)
import Data.Time (getCurrentTime)
import Data.UUID.V4 (nextRandom)
import System.Directory (createDirectoryIfMissing, doesFileExist, removeFile)
import System.FilePath ((</>), takeDirectory)
import qualified Data.ByteString as BS
import qualified Data.ByteString.Base64 as B64
import qualified Data.Map.Strict as Map
import qualified Data.Text as T
import qualified Data.Text.IO as TIO

-- | Initialize file upload
initFileUpload :: ServerState -> FileConfig -> UserId -> Text -> Text -> Integer -> IO (Either Text FileId)
initFileUpload serverState fileConfig userId fileName fileType fileSize
  | fileSize > fileMaxSize fileConfig = return $ Left "File too large"
  | T.null fileName = return $ Left "File name cannot be empty"
  | otherwise = do
      fileId <- FileId <$> nextRandom
      currentTime <- getCurrentTime
      
      let chunkCount = fromIntegral $ ceiling $ fromIntegral fileSize / fromIntegral (fileChunkSize fileConfig)
          fileInfo = FileInfo
            { fileId = fileId
            , fileName = fileName
            , fileSize = fileSize
            , fileType = fileType
            , fileUploadedBy = userId
            , fileUploadedAt = currentTime
            , fileChunkCount = chunkCount
            , fileChecksum = ""  -- Will be calculated on completion
            }
      
      -- Create upload directory if it doesn't exist
      let uploadPath = fileUploadDir fileConfig </> show fileId
      createDirectoryIfMissing True (takeDirectory uploadPath)
      
      -- Store file info
      atomically $ modifyTVar' (serverFiles serverState) (Map.insert fileId fileInfo)
      
      -- Initialize transfer tracking
      transferId <- nextRandom
      let transfer = FileTransfer
            { transferId = transferId
            , transferFileId = fileId
            , transferUserId = userId
            , transferStatus = Pending
            , transferProgress = 0.0
            , transferStartedAt = currentTime
            }
      
      atomically $ modifyTVar' (serverTransfers serverState) (Map.insert transferId transfer)
      
      return $ Right fileId

-- | Validate file chunk
validateFileChunk :: FileConfig -> FileChunk -> Either Text ()
validateFileChunk fileConfig chunk
  | chunkSize chunk > fileChunkSize fileConfig = Left "Chunk too large"
  | chunkIndex chunk < 0 = Left "Invalid chunk index"
  | otherwise = Right ()

-- | Upload a file chunk
uploadChunk :: ServerState -> FileConfig -> FileChunk -> IO (Either Text ())
uploadChunk serverState fileConfig chunk = do
  case validateFileChunk fileConfig chunk of
    Left err -> return $ Left err
    Right () -> do
      files <- readTVarIO (serverFiles serverState)
      case Map.lookup (chunkFileId chunk) files of
        Nothing -> return $ Left "File not found"
        Just fileInfo -> do
          let uploadPath = fileUploadDir fileConfig </> show (chunkFileId chunk)
              chunkPath = uploadPath ++ ".chunk." ++ show (chunkIndex chunk)
          
          -- Decode base64 chunk data
          case B64.decode (encodeUtf8 (chunkData chunk)) of
            Left _ -> return $ Left "Invalid chunk data encoding"
            Right chunkBytes -> do
              -- Write chunk to disk
              BS.writeFile chunkPath chunkBytes
              
              -- Update transfer progress
              let progress = fromIntegral (chunkIndex chunk + 1) / fromIntegral (fileChunkCount fileInfo)
              transfers <- readTVarIO (serverTransfers serverState)
              
              -- Find and update the transfer
              let updateTransfer transfer
                    | transferFileId transfer == chunkFileId chunk =
                        transfer { transferProgress = progress, transferStatus = InProgress }
                    | otherwise = transfer
              
              atomically $ modifyTVar' (serverTransfers serverState) (Map.map updateTransfer)
              
              return $ Right ()

-- | Complete file upload by combining chunks
completeFileUpload :: ServerState -> FileConfig -> FileId -> IO (Either Text ())
completeFileUpload serverState fileConfig fileId = do
  files <- readTVarIO (serverFiles serverState)
  case Map.lookup fileId files of
    Nothing -> return $ Left "File not found"
    Just fileInfo -> do
      let uploadPath = fileUploadDir fileConfig </> show fileId
          finalPath = uploadPath
      
      -- Combine all chunks
      result <- combineChunks uploadPath (fileChunkCount fileInfo) finalPath
      case result of
        Left err -> return $ Left err
        Right () -> do
          -- Update transfer status
          transfers <- readTVarIO (serverTransfers serverState)
          let updateTransfer transfer
                | transferFileId transfer == fileId =
                    transfer { transferStatus = Completed, transferProgress = 1.0 }
                | otherwise = transfer
          
          atomically $ modifyTVar' (serverTransfers serverState) (Map.map updateTransfer)
          
          -- Clean up chunk files
          cleanupChunks uploadPath (fileChunkCount fileInfo)
          
          return $ Right ()

-- | Combine chunks into final file
combineChunks :: FilePath -> Int -> FilePath -> IO (Either Text ())
combineChunks basePath chunkCount finalPath = do
  let chunkPaths = [basePath ++ ".chunk." ++ show i | i <- [0 .. chunkCount - 1]]
  missingChunks <- filterM (fmap not . doesFileExist) chunkPaths
  if not (null missingChunks)
    then pure $ Left $ "Missing chunks: " <> T.pack (show missingChunks)
    else do
      combinedData <-
        foldM
          (\acc chunkPath -> do
             chunkData <- BS.readFile chunkPath
             pure $ acc <> chunkData)
          BS.empty
          chunkPaths
      BS.writeFile finalPath combinedData
      pure $ Right ()

-- | Clean up chunk files
cleanupChunks :: FilePath -> Int -> IO ()
cleanupChunks basePath chunkCount = do
  let chunkPaths = [basePath ++ ".chunk." ++ show i | i <- [0 .. chunkCount - 1]]
  mapM_ (\path -> do
           exists <- doesFileExist path
           when exists $ removeFile path) chunkPaths



-- | Download file
downloadFile :: ServerState -> FileConfig -> FileId -> IO (Either Text BS.ByteString)
downloadFile serverState fileConfig fileId = do
  files <- readTVarIO (serverFiles serverState)
  case Map.lookup fileId files of
    Nothing -> return $ Left "File not found"
    Just _ -> do
      let filePath = fileUploadDir fileConfig </> show fileId
      exists <- doesFileExist filePath
      if exists
        then do
          fileData <- BS.readFile filePath
          return $ Right fileData
        else return $ Left "File not found on disk"

-- | Get file information
getFileInfo :: ServerState -> FileId -> IO (Maybe FileInfo)
getFileInfo serverState fileId = do
  files <- readTVarIO (serverFiles serverState)
  return $ Map.lookup fileId files

-- | List all files
listFiles :: ServerState -> IO [FileInfo]
listFiles serverState = do
  files <- readTVarIO (serverFiles serverState)
  return $ Map.elems files

-- | Delete file
deleteFile :: ServerState -> FileConfig -> FileId -> IO (Either Text ())
deleteFile serverState fileConfig fileId = do
  files <- readTVarIO (serverFiles serverState)
  case Map.lookup fileId files of
    Nothing -> return $ Left "File not found"
    Just _ -> do
      let filePath = fileUploadDir fileConfig </> show fileId
      exists <- doesFileExist filePath
      when exists $ removeFile filePath
      
      -- Remove from server state
      atomically $ do
        modifyTVar' (serverFiles serverState) (Map.delete fileId)
        -- Also clean up related transfers
        modifyTVar' (serverTransfers serverState) (Map.filter (\t -> transferFileId t /= fileId))
      
      return $ Right ()
