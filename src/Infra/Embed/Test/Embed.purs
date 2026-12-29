module Infra.Embed.Test.Embed where

import Proem

import Data.Array as Array
import Data.Foldable (foldl)
import Data.Number as Number
import Data.Tuple (Tuple(..))
import Effect.Aff (Aff)
import Infra.Embed.Embed (EmbedKind(..), embedBatch, embedDim, embedOne, warmupEmbed)
import Test.Spec (SpecT, describe, it)
import Test.Spec.Assertions (fail)
import Test.Util.Assert ((<?), (=?), (>?))

fullModuleName :: String
fullModuleName = "Infra.Embed.Test.Embed"

unitNormTolerance :: Number
unitNormTolerance = 0.001

minSemanticMargin :: Number
minSemanticMargin = 0.05

warmCallCount :: Int
warmCallCount = 5

dotProduct :: Array Number -> Array Number -> Number
dotProduct a b = foldl (\acc (Tuple x y) -> acc + x * y) 0.0 (Array.zip a b)

l2Norm :: Array Number -> Number
l2Norm v = Number.sqrt (dotProduct v v)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = describe fullModuleName do
  it "short-circuits blank queries and empty batches without IPC" do
    emptyVec <- embedOne EmbedQuery "   "
    Array.length emptyVec =? 0

    emptyBatch <- embedBatch EmbedPassage []
    Array.length emptyBatch =? 0

  it "embeds queries into unit-normalized vectors and ranks relevant passages above unrelated ones" do
    qMer <- embedOne EmbedQuery "roman sur la solitude en mer"
    Array.length qMer =? embedDim
    Number.abs (l2Norm qMer - 1.0) <? unitNormTolerance

    let
      docMer = "L'odyssée immobile. Livre : L'Archipel des brumes. Un récit contemplatif sur l'isolement d'un gardien de phare face à l'océan Atlantique."
      docTracteur = "Manuel technique de réparation d'une boîte de vitesse de tracteur agricole diesel."

    batch <- embedBatch EmbedPassage [ docMer, "  ", docTracteur ]
    Array.length batch =? 3
    case batch of
      [ vMer, vBlank, vTracteur ] -> do
        Array.length vMer =? embedDim
        Array.length vBlank =? 0
        Array.length vTracteur =? embedDim
        dotProduct qMer vMer >? (dotProduct qMer vTracteur + minSemanticMargin)
      _ -> fail "Unexpected embedding batch shape"

  it "warms up the embedding worker and handles repeated warm calls consistently" do
    warmupEmbed
    verifyWarmCalls warmCallCount
  where
  verifyWarmCalls :: Int -> Aff Ɩ
  verifyWarmCalls 0 = η ι
  verifyWarmCalls n = do
    vec <- embedOne EmbedQuery "critique du capitalisme numérique"
    Array.length vec =? embedDim
    verifyWarmCalls (n - 1)
