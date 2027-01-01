module Core.Feat.Review.Message.Query.GetArticle.Query where

import Proem

import Config.PublicConfig (askPublicConfig)
import Core.Feat.Membership.Service.CheckSupporterStatus (checkSupporterStatus)
import Core.Feat.Review.Message.Query.GetArticle.Payload (Fields, Payload)
import Core.Feat.Review.Message.Query.GetArticle.Projection.Projection (Article(..), ArticleKey(..), findArticleById, findArticleBySlug)
import Core.Feat.Review.Message.Query.GetArticle.Result (Result)
import Core.Feat.Review.Message.Query.GetArticle.State (State)
import Core.Message.Query.Handle (build)
import Core.Message.Query.Query (class IsQuery, defaultCachedWithSubject)
import Core.Mod.Article.Content.Message.Query.Build (buildContent, buildPaywalledContent)
import Core.Mod.Article.Identifier.ArticleIdentifier (ArticleIdentifier(..))
import Core.Mod.Article.Illustrations.Message.Query.Build (buildIllustrations, buildIllustration)
import Core.Mod.Article.Lead.Message.Query.Build (buildLead)
import Core.Mod.Article.Notes.Message.Query.Build (buildNotes)
import Core.Mod.Article.Sources.Message.Query.Build (buildSources)
import Core.Mod.Article.Title.Message.Query.Build (buildTitle)
import Core.Mod.Author.Message.Query.Build (buildAuthor)
import Core.Mod.Book.Message.Query.Build (buildBooks, buildBook)
import Core.Mod.Projection.Finder.Finder (getReadModelHash, HashScope(..))
import Yoga.JSON (class ReadForeign, class WriteForeign)
import Data.Generic.Rep (class Generic)
import Data.Maybe (Maybe(..))
import Data.Newtype (class Newtype, unwrap)
import Util.Type.String.ToString (toString)
import Util.Type.Random (class Random)
import Util.Type.Type (class Reflect, reflectConstructorName)

newtype GetArticle = GetArticle Payload

derive instance Newtype GetArticle _
derive instance Generic GetArticle _
derive newtype instance Random GetArticle
derive newtype instance WriteForeign GetArticle
derive newtype instance ReadForeign GetArticle

instance Reflect GetArticle where
  reflectName = reflectConstructorName @GetArticle

instance IsQuery GetArticle State Fields Payload Result where
  description = "Get an article"

  cacheStrategy (GetArticle { identifier }) = do
    hash <- getReadModelHash @Article case identifier of
      Id id -> HashByKey (ArticleKey id)
      Slug slug -> HashByKeyAlias (toString slug)
    hasFullAccess <- checkSupporterStatus
    η $ defaultCachedWithSubject hash (Just hasFullAccess)

  handle (GetArticle { identifier, needs }) = do
    config <- askPublicConfig
    mArticle <- case identifier of
      Id reqArticleId -> findArticleById reqArticleId
      Slug reqSlug -> findArticleBySlug reqSlug

    case mArticle of
      Just (Article a) -> do
        hasFullAccess <- if a.profitable then checkSupporterStatus else η true
        let isPaywalled = a.profitable && not hasFullAccess
        content <-
          if isPaywalled then buildPaywalledContent needs.content a.content
          else buildContent needs.content a.content
        lead <- buildLead needs.lead a.lead a.content
        let
          notes = if isPaywalled then buildNotes needs.notes Nothing else buildNotes needs.notes a.notes
          sources = if isPaywalled then buildSources needs.sources Nothing else buildSources needs.sources a.sources
        η $ Just
          { id: build needs.id a.id
          , legacyId: build needs.legacyId a.legacyId
          , title: buildTitle needs.title a.title
          , content
          , theme: build needs.theme a.theme
          , books: buildBooks needs.books a.books (buildBook config.objectStorage.urlBase)
          , author: buildAuthor config.objectStorage.urlBase needs.author a.author
          , illustrations: buildIllustrations needs.illustrations a.illustrations a.books (buildIllustration config.objectStorage.urlBase)
          , lead
          , notes
          , sources
          , magazineIssue: build needs.magazineIssue a.magazineIssue
          , writtenAt: build needs.writtenAt (unwrap a.writtenAt).instant
          , profitable: build needs.profitable a.profitable
          , paywalled: build needs.paywalled isPaywalled
          }

      Nothing -> do
        η (Nothing :: Result)

