{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}

module LambdaLink.Config
  ( Config(..)
  , ServerConfig(..)
  , FileConfig(..)
  , loadConfig
  , defaultConfig
  ) where

import Data.Aeson
import Data.Yaml
import GHC.Generics
import System.Environment (lookupEnv)
import Control.Monad.IO.Class (liftIO)

-- | File storage configuration
data FileConfig = FileConfig
  { fileUploadDir :: FilePath
  , fileMaxSize :: Integer  -- in bytes
  , fileChunkSize :: Int    -- in bytes
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Server configuration
data ServerConfig = ServerConfig
  { serverPort :: Int
  , serverHost :: String
  , serverMaxConnections :: Int
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Main configuration
data Config = Config
  { configServer :: ServerConfig
  , configFile :: FileConfig
  } deriving (Eq, Show, Generic, ToJSON, FromJSON)

-- | Default configuration
defaultConfig :: Config
defaultConfig = Config
  { configServer = ServerConfig
    { serverPort = 8080
    , serverHost = "localhost"
    , serverMaxConnections = 1000
    }
  , configFile = FileConfig
    { fileUploadDir = "./uploads"
    , fileMaxSize = 100 * 1024 * 1024  -- 100MB
    , fileChunkSize = 64 * 1024         -- 64KB
    }
  }

-- | Load configuration from file or environment
loadConfig :: FilePath -> IO Config
loadConfig configPath = do
  configResult <- decodeFileEither configPath
  case configResult of
    Left _ -> do
      putStrLn $ "Could not load config from " ++ configPath ++ ", using default"
      applyEnvOverrides defaultConfig
    Right config -> applyEnvOverrides config

-- | Apply environment variable overrides
applyEnvOverrides :: Config -> IO Config
applyEnvOverrides config = do
  port <- lookupEnv "LAMBDALINK_PORT"
  host <- lookupEnv "LAMBDALINK_HOST"
  uploadDir <- lookupEnv "LAMBDALINK_UPLOAD_DIR"
  
  let serverConfig = configServer config
      fileConfig = configFile config
      
      newServerConfig = serverConfig
        { serverPort = maybe (serverPort serverConfig) read port
        , serverHost = maybe (serverHost serverConfig) id host
        }
        
      newFileConfig = fileConfig
        { fileUploadDir = maybe (fileUploadDir fileConfig) id uploadDir
        }
  
  return config
    { configServer = newServerConfig
    , configFile = newFileConfig
    }
