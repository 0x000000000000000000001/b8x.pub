module Util.Crypto.Paseto.Native
  ( encryptV3Local
  , decryptV3Local
  ) where

import Proem

import Data.Maybe (Maybe(..))
import Data.String as String
import Data.String.Pattern (Pattern(..))
import Effect (Effect)
import Octo (On, PHP)
import Octo as Octo

foreign import encryptV3LocalJson :: String -> String -> String -> Effect String
foreign import decryptV3LocalJson :: String -> String -> Effect String

unwrapResult :: String -> On PHP String
unwrapResult raw =
  case String.stripPrefix (Pattern "OK:") raw of
    Just val -> η val
    Nothing -> Octo.throw (String.stripPrefix (Pattern "ERR:") raw ??⇒ raw)

encryptV3Local :: String -> String -> String -> On PHP String
encryptV3Local key payloadJson expiresIn =
  ʌ (encryptV3LocalJson key payloadJson expiresIn) >>= unwrapResult

decryptV3Local :: String -> String -> On PHP String
decryptV3Local key token =
  ʌ (decryptV3LocalJson key token) >>= unwrapResult

