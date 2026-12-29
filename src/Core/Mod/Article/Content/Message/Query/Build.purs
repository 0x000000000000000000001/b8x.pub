module Core.Mod.Article.Content.Message.Query.Build where

import Proem

import Core.Feat.Effect.Excerpt (EXCERPT)
import Core.Message.Query.Payload as QueryPayload
import Core.Message.Query.Result as QueryResult
import Core.Mod.Article.Content.Content (Content)
import Core.Mod.Article.Content.Excerpt.Excerpt as ContentExcerpt
import Core.Mod.Article.Content.Excerpt.MatchingPodium as Podium
import Core.Mod.Article.Content.Message.Query.Opt (ContentOpt, ContentInnerNeeds, ExcerptOpt(..))
import Core.Mod.Html.Url (absolutizeOurObjectStorageUrls, relativizeCleanOurUrls)
import Data.Array as Array
import Data.Maybe (Maybe(..))
import Run (Run)
import Type.Row (type (+))

buildContent :: ∀ fx. QueryPayload.Need ContentOpt ContentInnerNeeds -> Content -> Run (EXCERPT + fx) (QueryResult.Return Content)
buildContent QueryPayload.NotNeeded _ = η QueryResult.NotGivenBecauseNotNeeded
buildContent (QueryPayload.Needed { excerpt, untagHtml } _) content = do
  let
    treatUrls h = relativizeCleanOurUrls $ absolutizeOurObjectStorageUrls h
    excerptFallback fallbackNewlineReplacement =
      treatUrls <$> ContentExcerpt.excerptM content untagHtml fallbackNewlineReplacement ContentExcerpt.defaultCutStrategy
  res <- case excerpt of
    YesBestMatchingWords { newlineReplacement, words } | Array.length words > 0 -> do
      mPodium <- Podium.podiumExcerptM words content untagHtml newlineReplacement
      case mPodium of
        Just podium -> η (treatUrls podium)
        Nothing -> excerptFallback newlineReplacement
    YesBestMatchingWords { newlineReplacement } -> excerptFallback newlineReplacement
    Yes { newlineReplacement } -> excerptFallback newlineReplacement
    No { newlineReplacement } -> η (treatUrls (ContentExcerpt.cleanHtml untagHtml newlineReplacement content))
  η (QueryResult.Given res)

