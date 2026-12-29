module Util.Crypto.Paseto.Paseto
  ( encryptV3Local
  , decryptV3Local
  ) where

import Proem

import Control.Monad.Error.Class (throwError)
import Data.Either (Either(..))
import Data.Maybe (Maybe(..), fromMaybe)
import Data.String as String
import Data.String.Pattern (Pattern(..))
import Effect.Aff (Aff)
import Effect.Exception (error)
import Foreign (Foreign)
import Octo (PHP, liftEffect)
import Octo as Octo
import Octo.Aff (callAff)
import Util.Crypto.Paseto.Native (decryptV3LocalJson, encryptV3LocalJson)
import Util.Foreign.Native (parseJSON)
import Yoga.JSON (unsafeStringify)

-- | Encrypts a payload using PASETO v3.local on the @PHP worker (ParagonIE\Paseto).
-- | The `key` must be a 64-character hex string (32 bytes).
-- | `expiresIn` is a string like "2h", "7d", etc.
encryptV3Local :: String -> Foreign -> String -> Aff String
encryptV3Local key payload expiresIn =
  let
    payloadJson = unsafeStringify payload
  in
    callAff @PHP do
      raw <- liftEffect (encryptV3LocalJson key payloadJson expiresIn)
      case String.stripPrefix (Pattern "OK:") raw of
        Just tok -> pure tok
        Nothing -> Octo.throw (fromMaybe raw (String.stripPrefix (Pattern "ERR:") raw))

-- | Decrypts a PASETO v3.local token on the @PHP worker (ParagonIE\Paseto).
-- | The `key` must be a 64-character hex string (32 bytes).
decryptV3Local :: String -> String -> Aff Foreign
decryptV3Local key token = do
  claimsJson <- callAff @PHP do
    raw <- liftEffect (decryptV3LocalJson key token)
    case String.stripPrefix (Pattern "OK:") raw of
      Just jsonStr -> pure jsonStr
      Nothing -> Octo.throw (fromMaybe raw (String.stripPrefix (Pattern "ERR:") raw))
  case parseJSON claimsJson of
    Left err -> throwError (error err)
    Right val -> η val

