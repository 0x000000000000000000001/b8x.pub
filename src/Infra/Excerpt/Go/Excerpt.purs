module Infra.Excerpt.Go.Excerpt
  ( interpretExcerpt
  , truncateHtmlOnGo
  ) where

import Proem

import Core.Feat.Effect.Excerpt (EXCERPT, Excerpt(..), excerpt')
import Core.Mod.Article.Content.Excerpt.Native (_truncateInnerTextThenHealOuterHtml)
import Effect.Aff (Aff)
import Octo (Go)
import Octo.Aff (callAff)
import Run (AFF, Run, interpret, liftAff, on, send)
import Type.Row (type (+))

truncateHtmlOnGo :: Int -> String -> String -> Aff String
truncateHtmlOnGo limit suffix html =
  if limit < 0 then pure html
  else callAff @Go (pure (_truncateInnerTextThenHealOuterHtml limit suffix html))

interpretExcerpt :: ∀ fx a. Run (EXCERPT + AFF + fx) a -> Run (AFF + fx) a
interpretExcerpt = interpret (on excerpt' handle send)
  where
  handle :: ∀ fx' a'. Excerpt a' -> Run (AFF + fx') a'
  handle (TruncateHtml limit suffix html next) = do
    res <- liftAff (truncateHtmlOnGo limit suffix html)
    η (next res)

