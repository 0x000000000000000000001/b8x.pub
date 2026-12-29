module Infra.Embed.Embed
  ( EmbedKind(..)
  , embedDim
  , embedModelId
  , embedOne
  , embedBatch
  , warmupEmbed
  ) where

import Proem

import Data.Array as Array
import Data.String as String
import Effect.Aff (Aff)
import Infra.Embed.Native (embedBatchImpl, embedOneImpl)
import Octo (Python)
import Octo.Aff (callAff)

data EmbedKind
  = EmbedQuery
  | EmbedPassage

derive instance Eq EmbedKind

embedModelId :: String
embedModelId = "Xenova/multilingual-e5-small:onnx/model_quantized.onnx"

embedDim :: Int
embedDim = 384

warmupQueryText :: String
warmupQueryText = "warmup"

withKindPrefix :: EmbedKind -> String -> String
withKindPrefix kind text =
  let
    trimmed = String.trim text
  in
    if trimmed == "" then ""
    else case kind of
      EmbedQuery -> "query: " <> trimmed
      EmbedPassage -> "passage: " <> trimmed

embedOne :: EmbedKind -> String -> Aff (Array Number)
embedOne kind text =
  let
    prefixed = withKindPrefix kind text
  in
    if prefixed == "" then η []
    else callAff @Python (η (embedOneImpl prefixed))

embedBatch :: EmbedKind -> Array String -> Aff (Array (Array Number))
embedBatch kind texts =
  if Array.null texts then η []
  else
    let
      prefixed = map (withKindPrefix kind) texts
    in
      callAff @Python (η (embedBatchImpl prefixed))

-- | Pre-load the ONNX embedding model and warm up the `@Python` UDS worker
-- | using the existing batched query RPC so no extra endpoint is added.
warmupEmbed :: Aff Ɩ
warmupEmbed = ø $ embedBatch EmbedQuery [ warmupQueryText ]
