module Infra.Embed.Test.Test where

import Proem

import Effect.Aff (Aff)
import Infra.Embed.Test.Embed as Embed
import Test.Spec (SpecT)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = do
  Embed.spec
