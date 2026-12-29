module Core.Mod.Projection.Test.Test where

import Proem

import Core.Mod.Projection.Test.SemanticIndex as SemanticIndex
import Effect.Aff (Aff)
import Test.Spec (SpecT)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = do
  SemanticIndex.spec
