module Infra.Hash.Rust.Hash
  ( xxhash64
  ) where

import Proem

import Effect.Aff (Aff)
import Infra.Hash.Rust.Native (_xxhash64)
import Octo (Rust)
import Octo.Aff (callAff)

xxhash64 :: String -> Aff String
xxhash64 input = callAff @Rust (pure (_xxhash64 input))
