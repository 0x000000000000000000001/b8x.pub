module Infra.Hash.Native
  ( xxhash64
  ) where

import Proem

import Octo (On, Rust)

foreign import _xxhash64 :: String -> String

xxhash64 :: String -> On Rust String
xxhash64 input = η (_xxhash64 input)
