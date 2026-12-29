module Util.Crypto.Paseto.Native
  ( encryptV3LocalJson
  , decryptV3LocalJson
  ) where

import Effect (Effect)

foreign import encryptV3LocalJson :: String -> String -> String -> Effect String

foreign import decryptV3LocalJson :: String -> String -> Effect String

