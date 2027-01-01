module Core.Mod.Article.Content.Message.Query.Build
  ( buildContent
  , buildPaywalledContent
  , paywallPreviewMinChars
  , paywallPreviewMaxChars
  ) where

import Proem

import Core.Feat.Effect.Excerpt (EXCERPT)
import Core.Message.Query.Payload as QueryPayload
import Core.Message.Query.Result as QueryResult
import Core.Mod.Article.Content.Content (Content)
import Core.Mod.Article.Content.Excerpt.CutStrategy (CutStrategy(..), Suffix(..))
import Core.Mod.Article.Content.Excerpt.Excerpt as ContentExcerpt
import Core.Mod.Article.Content.Excerpt.MatchingPodium as Podium
import Core.Mod.Article.Content.Message.Query.Opt (ContentOpt, ContentInnerNeeds, ExcerptOpt(..))
import Core.Mod.Html.Url (absolutizeOurObjectStorageUrls, relativizeCleanOurUrls)
import Data.Array as Array
import Data.Maybe (Maybe(..))
import Data.String as String
import Run (Run)
import Type.Row (type (+))
import Util.Html.Clean.Clean (untagAll)
import Util.Html.Encode.Encode (decodeHtmlEntities)
import Util.Type.String.ToString (toString)

-- | Server-side paywall preview bounds (~150-220 words, roughly 2-3 editorial paragraphs).
paywallPreviewMinChars :: Int
paywallPreviewMinChars = 900

paywallPreviewMaxChars :: Int
paywallPreviewMaxChars = 1400

paywallShortArticleFloorChars :: Int
paywallShortArticleFloorChars = 180

paywallShortArticleDivisor :: Int
paywallShortArticleDivisor = 2

treatArticleHtmlUrls :: Content -> Content
treatArticleHtmlUrls = relativizeCleanOurUrls ◁ absolutizeOurObjectStorageUrls

buildContent :: ∀ fx. QueryPayload.Need ContentOpt ContentInnerNeeds -> Content -> Run (EXCERPT + fx) (QueryResult.Return Content)
buildContent QueryPayload.NotNeeded _ = η QueryResult.NotGivenBecauseNotNeeded
buildContent (QueryPayload.Needed { excerpt, untagHtml } _) content = do
  let
    excerptFallback fallbackNewlineReplacement =
      treatArticleHtmlUrls <$> ContentExcerpt.excerptM content untagHtml fallbackNewlineReplacement ContentExcerpt.defaultCutStrategy
  res <- case excerpt of
    YesBestMatchingWords { newlineReplacement, words } | Array.length words > 0 -> do
      mPodium <- Podium.podiumExcerptM words content untagHtml newlineReplacement
      case mPodium of
        Just podium -> η (treatArticleHtmlUrls podium)
        Nothing -> excerptFallback newlineReplacement
    YesBestMatchingWords { newlineReplacement } -> excerptFallback newlineReplacement
    Yes { newlineReplacement } -> excerptFallback newlineReplacement
    No { newlineReplacement } -> η (treatArticleHtmlUrls (ContentExcerpt.cleanHtml untagHtml newlineReplacement content))
  η (QueryResult.Given res)

-- | Server-side paywall truncation for profitable articles viewed by non-supporters.
-- | Preserves valid HTML via the @Go DOM-healing truncator without leaking full text.
buildPaywalledContent :: ∀ fx. QueryPayload.Need ContentOpt ContentInnerNeeds -> Content -> Run (EXCERPT + fx) (QueryResult.Return Content)
buildPaywalledContent QueryPayload.NotNeeded _ = η QueryResult.NotGivenBecauseNotNeeded
buildPaywalledContent need@(QueryPayload.Needed { excerpt, untagHtml } _) content =
  case excerpt of
    No { newlineReplacement } -> do
      let
        cleanedHtml = ContentExcerpt.cleanHtml_ untagHtml newlineReplacement (toString content)
        plainLen = String.length (decodeHtmlEntities (untagAll false cleanedHtml))
        cutStrategy =
          if plainLen > paywallPreviewMinChars then
            OnSentenceEnd { min: paywallPreviewMinChars, max: paywallPreviewMaxChars, suffix: None }
          else
            Strict { limit: max paywallShortArticleFloorChars (plainLen / paywallShortArticleDivisor), suffix: None }
      res <- treatArticleHtmlUrls <$> ContentExcerpt.excerptM content untagHtml newlineReplacement cutStrategy
      η (QueryResult.Given res)
    _ ->
      -- Excerpt requests (`Yes` / `YesBestMatchingWords`) already return short snippets (~300 chars).
      buildContent need content
