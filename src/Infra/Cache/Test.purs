module Infra.Cache.Test where

import Proem

import Effect.Aff (Aff)
import Infra.Cache.Fs.Test.Test as Fs
import Test.Spec (SpecT)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = do
  Fs.spec
