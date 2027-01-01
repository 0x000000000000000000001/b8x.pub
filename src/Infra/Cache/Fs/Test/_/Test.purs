module Infra.Cache.Fs.Test.Test where

import Proem

import Effect.Aff (Aff)
import Infra.Cache.Fs.Test.Cache as Cache
import Test.Spec (SpecT)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = do
  Cache.spec
