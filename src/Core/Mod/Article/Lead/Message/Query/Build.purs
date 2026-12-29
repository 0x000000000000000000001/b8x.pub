module Core.Mod.Article.Lead.Message.Query.Build where

import Proem

import Core.Feat.Effect.Excerpt (EXCERPT)
import Core.Message.Query.Payload as Payload
import Core.Message.Query.Result as Result
import Core.Mod.Article.Content.Content (Content)
import Core.Mod.Article.Content.Excerpt.Excerpt as ContentExcerpt
import Core.Mod.Article.Lead.Clean as LeadClean
import Core.Mod.Article.Lead.Lead (Lead)
import Core.Mod.Article.Lead.Message.Query.Opt (LeadOpt, LeadInnerNeeds)
import Core.Mod.Article.Lead.Message.Query.Result as ResultLead
import Core.Mod.Html.Url (absolutizeOurObjectStorageUrls, relativizeCleanOurUrls)
import Data.Maybe (Maybe(..))
import Run (Run)
import Type.Row (type (+))

buildLead :: ∀ fx. Payload.Need LeadOpt LeadInnerNeeds -> Lead -> Content -> Run (EXCERPT + fx) (Result.Return ResultLead.Lead)
buildLead Payload.NotNeeded _ _ = η Result.NotGivenBecauseNotNeeded
buildLead (Payload.Needed { fallbackToContentExcerpt, untagHtml } { isFallback: isFallbackNeed }) mLead content = do
  let
    treatUrls h = relativizeCleanOurUrls $ absolutizeOurObjectStorageUrls h
  leadVal <- case mLead of
    Just l -> η (Just $ treatUrls (LeadClean.cleanHtml untagHtml l))
    Nothing -> case fallbackToContentExcerpt of
      Just opt -> Just ◁ treatUrls <$> ContentExcerpt.excerptM content untagHtml opt.newlineReplacement opt.cutStrategy
      Nothing -> η Nothing
  η $ Result.Given
    { lead: Result.Given leadVal
    , isFallback: case isFallbackNeed of
        Payload.NotNeeded -> Result.NotGivenBecauseNotNeeded
        Payload.Needed _ _ -> Result.Given $ case mLead of
          Just _ -> false
          Nothing -> case fallbackToContentExcerpt of
            Just _ -> true
            Nothing -> false
    }

