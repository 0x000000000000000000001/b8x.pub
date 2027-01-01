module Infra.Projection.Test where

import Proem

import Effect.Aff (Aff)
import Infra.Projection.Postgres.Test as Postgres
import Infra.Projection.Test.Projector as Projector
import Test.Spec (SpecT)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = do
  Postgres.spec
  Projector.spec
