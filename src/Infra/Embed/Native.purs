module Infra.Embed.Native
  ( embedOne
  , embedBatch
  ) where

import Proem

import Effect (Effect)
import Octo (On, Python)

foreign import embedOneImpl :: String -> Effect (Array Number)
foreign import embedBatchImpl :: Array String -> Effect (Array (Array Number))

embedOne :: String -> On Python (Array Number)
embedOne text = ʌ (embedOneImpl text)

embedBatch :: Array String -> On Python (Array (Array Number))
embedBatch texts = ʌ (embedBatchImpl texts)
