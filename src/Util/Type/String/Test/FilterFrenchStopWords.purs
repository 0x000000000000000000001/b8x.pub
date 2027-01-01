module Util.Type.String.Test.FilterFrenchStopWords where

import Proem

import Effect.Aff (Aff)
import Test.Spec (SpecT, describe, it)
import Test.Util.Assert ((=?))
import Util.Type.String.String (filterFrenchStopWords)

fullModuleName :: String
fullModuleName = "Util.Type.String.Test.FilterFrenchStopWords"

spec :: SpecT Aff Ɩ Aff Ɩ
spec = describe fullModuleName do

  it "removes common French stop words from normalized tokens" do
    filterFrenchStopWords [ "le", "suicide", "c", "est", "de", "l", "optimisme" ]
      =? [ "suicide", "optimisme" ]
    filterFrenchStopWords [ "la", "peur", "de", "vieillir" ]
      =? [ "peur", "vieillir" ]

  it "falls back to original tokens when all tokens are stop words" do
    filterFrenchStopWords [ "de", "la" ]
      =? [ "de", "la" ]
    filterFrenchStopWords [ "c", "est" ]
      =? [ "c", "est" ]

  it "keeps meaningful tokens and empty input unchanged" do
    filterFrenchStopWords [ "houellebecq", "presage" ]
      =? [ "houellebecq", "presage" ]
    filterFrenchStopWords []
      =? []
