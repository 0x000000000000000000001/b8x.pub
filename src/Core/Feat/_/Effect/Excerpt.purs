module Core.Feat.Effect.Excerpt
  ( Excerpt(..)
  , EXCERPT
  , excerpt'
  , truncateHtml
  ) where

import Proem

import Run (Run, lift)
import Type.Row (type (+))

data Excerpt a = TruncateHtml Int String String (String -> a)

derive instance Functor Excerpt

type EXCERPT fx = (excerpt :: Excerpt | fx)

excerpt' = π :: Π "excerpt"

truncateHtml :: ∀ fx. Int -> String -> String -> Run (EXCERPT + fx) String
truncateHtml limit suffix html = lift excerpt' (TruncateHtml limit suffix html identity)

