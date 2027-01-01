module Infra.Test where

import Proem

import Effect.Aff (Aff)
import Infra.Cache.Test as Cache
import Infra.Embed.Test.Test as Embed
import Infra.EventStore.Test as EventStore
import Infra.Projection.Test as Projection
import Test.Spec (SpecT)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = do
  Cache.spec
  Embed.spec
  EventStore.spec
  Projection.spec
