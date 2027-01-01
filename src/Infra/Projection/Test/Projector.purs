module Infra.Projection.Test.Projector where

import Proem

import Effect.Aff (Aff)
import Infra.Projection.Projector (idlePollDelayMs)
import Test.Spec (SpecT, describe, it)
import Test.Util.Assert ((=?))

fullModuleName :: String
fullModuleName = "Infra.Projection.Test.Projector"

spec :: SpecT Aff Ɩ Aff Ɩ
spec = describe fullModuleName do
  it "backs off progressively when idle and caps at 1500ms" do
    idlePollDelayMs 0 =? 100.0
    idlePollDelayMs 1 =? 250.0
    idlePollDelayMs 2 =? 500.0
    idlePollDelayMs 3 =? 1500.0
    idlePollDelayMs 10 =? 1500.0
