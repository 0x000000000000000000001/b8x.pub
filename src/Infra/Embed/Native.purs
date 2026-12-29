module Infra.Embed.Native
  ( embedOneImpl
  , embedBatchImpl
  ) where

foreign import embedOneImpl :: String -> Array Number
foreign import embedBatchImpl :: Array String -> Array (Array Number)
