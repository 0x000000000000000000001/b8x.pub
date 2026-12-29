module Core.Mod.Test where

import Proem

import Core.Mod.Projection.Test.Test as Projection
import Effect.Aff (Aff)
import Test.Spec (SpecT)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = do
  Projection.spec
