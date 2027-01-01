module Infra.Hash.Hash
  ( xxhash64
  ) where

import Effect.Aff (Aff)
import Infra.Hash.Native as Native
import Octo (Rust)
import Octo.Aff (callAff)

xxhash64 :: String -> Aff String
xxhash64 input = callAff @Rust (Native.xxhash64 input)
