{-# LANGUAGE OverloadedStrings #-}

module LambdaLink.Auth
  ( AuthState
  , initAuthState
  , authenticateUser
  , validateToken
  , generateToken
  , getUserFromToken
  ) where

import LambdaLink.Types
import Control.Concurrent.STM
import Control.Monad.IO.Class (liftIO)
import Crypto.Hash (hash, SHA256(..), Digest)
import Data.Text (Text)
import Data.Text.Encoding (encodeUtf8, decodeUtf8)
import Data.Time (getCurrentTime)
import Data.UUID (UUID)
import Data.UUID.V4 (nextRandom)
import qualified Data.Map.Strict as Map
import qualified Data.Text as T

-- | Authentication state
type AuthState = TVar (Map.Map AuthToken User)

-- | Initialize authentication state
initAuthState :: IO AuthState
initAuthState = newTVarIO Map.empty

-- | Generate a secure token
generateToken :: Text -> IO AuthToken
generateToken username = do
  uuid <- nextRandom
  currentTime <- getCurrentTime
  let tokenData = T.concat [username, T.pack (show uuid), T.pack (show currentTime)]
      hashedToken = hash (encodeUtf8 tokenData) :: Digest SHA256
  return $ AuthToken $ T.take 32 $ T.pack $ show hashedToken

-- | Authenticate user and return token
authenticateUser :: AuthState -> Text -> IO (Either Text LoginResponse)
authenticateUser authState username
  | T.null username = return $ Left "Username cannot be empty"
  | T.length username > 50 = return $ Left "Username too long"
  | otherwise = do
      userId <- UserId <$> nextRandom
      currentTime <- getCurrentTime
      token <- generateToken username
      
      let user = User
            { userId = userId
            , userName = username
            , userStatus = Online
            , userJoinedAt = currentTime
            }
      
      -- Store token -> user mapping
      atomically $ modifyTVar' authState (Map.insert token user)
      
      return $ Right $ LoginResponse
        { loginToken = token
        , loginUser = user
        }

-- | Validate authentication token
validateToken :: AuthState -> AuthToken -> IO Bool
validateToken authState token = do
  users <- readTVarIO authState
  return $ Map.member token users

-- | Get user from token
getUserFromToken :: AuthState -> AuthToken -> IO (Maybe User)
getUserFromToken authState token = do
  users <- readTVarIO authState
  return $ Map.lookup token users
