module Util.Crypto.Paseto.Paseto
  ( encryptV3Local
  , decryptV3Local
  ) where

import Proem

import Control.Monad.Error.Class (throwError)
import Data.Either (Either(..))
import Effect.Aff (Aff)
import Effect.Exception (error)
import Foreign (Foreign)
import Octo (PHP)
import Octo.Aff (callAff)
import Util.Crypto.Paseto.Native as Native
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
    callAff @PHP (Native.encryptV3Local key payloadJson expiresIn)

-- | Decrypts a PASETO v3.local token on the @PHP worker (ParagonIE\Paseto).
-- | The `key` must be a 64-character hex string (32 bytes).
decryptV3Local :: String -> String -> Aff Foreign
decryptV3Local key token = do
  claimsJson <- callAff @PHP (Native.decryptV3Local key token)
  case parseJSON claimsJson of
    Left err -> throwError (error err)
    Right val -> η val

