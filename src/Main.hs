{-# LANGUAGE OverloadedStrings #-}

module Main where

import LambdaLink.Server
import LambdaLink.Config
import System.Environment (getArgs)
import System.Directory (createDirectoryIfMissing)
import Control.Exception (bracket)
import GHC.IO.Encoding (setLocaleEncoding, utf8)
import System.IO (hSetEncoding, stdout, stderr, stdin, utf8)

main :: IO ()
main = do
  -- 🚧 FORCE UTF-8 ENCODING ON ALL I/O HANDLES
  setLocaleEncoding utf8
  hSetEncoding stdout utf8
  hSetEncoding stderr utf8
  hSetEncoding stdin utf8

  args <- getArgs
  let configPath = case args of
        (path:_) -> path
        [] -> "config/config.yaml"

  putStrLn "🚀 Starting LambdaLink - Concurrent Haskell Chat & File Sharing System"
  putStrLn "=================================================================="

  config <- loadConfig configPath
  putStrLn $ "📋 Configuration loaded from: " ++ configPath
  putStrLn $ "🌐 Server will run on: " ++ serverHost (configServer config) ++ ":" ++ show (serverPort (configServer config))
  putStrLn $ "📁 Upload directory: " ++ fileUploadDir (configFile config)

  createDirectoryIfMissing True (fileUploadDir (configFile config))
  putStrLn "🔄 Starting server..."
  runServer config
