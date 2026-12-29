module Infra.Projection.Postgres.Test where

import Proem

import Effect.Aff (Aff)
import Infra.Projection.Postgres.Finder.Test.Test as Finder
import Infra.Projection.Postgres.Test.Semantic as Semantic
import Test.Spec (SpecT)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = do
  Finder.spec
  Semantic.spec
