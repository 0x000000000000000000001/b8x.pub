module Core.Feat.Review.Message.Query.SearchArticles.Query where

import Proem

import Util.Type.Type (class Reflect, reflectConstructorName)
import Data.Newtype (class Newtype, unwrap)

import Config.PublicConfig (askPublicConfig)
import Core.Feat.Membership.Service.CheckSupporterStatus (checkSupporterStatus)
import Core.Message.Query.Query (class IsQuery, defaultCached, defaultCachedWithSubject)
import Core.Message.Query.Handle (build)
import Core.Mod.Book.Message.Query.Build (buildBooks, buildBook)
import Core.Mod.Article.Illustrations.Message.Query.Build (buildIllustrations, buildIllustration)
import Core.Mod.Author.Message.Query.Build (buildAuthor)
import Core.Mod.Article.Lead.Message.Query.Build (buildLead)
import Core.Mod.Article.Title.Message.Query.Build (buildTitle)
import Core.Mod.Article.Notes.Message.Query.Build (buildNotes)
import Core.Mod.Article.Sources.Message.Query.Build (buildSources)
import Core.Mod.Article.Content.Message.Query.Build (buildContent, buildPaywalledContent)
import Core.Mod.Article.Content.Message.Query.Opt (ExcerptOpt(..))
import Core.Feat.Review.Message.Query.SearchArticles.Field.Needs (Needs)
import Core.Feat.Review.Message.Query.SearchArticles.Payload (Fields, Payload)
import Core.Feat.Review.Message.Query.SearchArticles.Result (Result)
import Core.Feat.Review.Message.Query.SearchArticles.State (State)
import Core.Feat.Review.Message.Query.SearchArticles.Projection.Projection (Article(..), findArticles)
import Core.Mod.Projection.Finder.Finder (defaultFindOpt, getReadModelHash, HashScope(..))
import Core.Mod.Projection.Finder.BoundedLimit.BoundedLimit (BoundedLimit(..))
import Core.Mod.Projection.Finder.Filter (Limit(..))
import Yoga.JSON (class ReadForeign, class WriteForeign)
import Data.Generic.Rep (class Generic)
import Data.Maybe (Maybe(..))
import Data.Traversable (traverse)
import Core.Message.Query.Payload (Need(..))
import Core.Message.Query.Result (Return(..))
import Core.Mod.Article.Projection.MagazineIssue as Projected
import Util.Type.Random (class Random)

newtype SearchArticles = SearchArticles Payload

derive instance Newtype SearchArticles _
derive instance Generic SearchArticles _
derive newtype instance Random SearchArticles
derive newtype instance WriteForeign SearchArticles
derive newtype instance ReadForeign SearchArticles

instance Reflect SearchArticles where
  reflectName = reflectConstructorName @SearchArticles

requestsFullArticleBody :: Needs -> Boolean
requestsFullArticleBody needs =
  let
    wantsFullContent = case needs.content of
      Needed { excerpt: No _ } _ -> true
      _ -> false
    wantsNotes = case needs.notes of
      Needed _ _ -> true
      NotNeeded -> false
    wantsSources = case needs.sources of
      Needed _ _ -> true
      NotNeeded -> false
  in
    wantsFullContent || wantsNotes || wantsSources

instance IsQuery SearchArticles State Fields Payload Result where
  description = "Search articles"

  cacheStrategy (SearchArticles { needs }) = do
    hash <- getReadModelHash @Article HashAll
    if requestsFullArticleBody needs then do
      hasFullAccess <- checkSupporterStatus
      η $ defaultCachedWithSubject hash (Just hasFullAccess)
    else
      η $ defaultCached hash

  handle (SearchArticles { sort, filter, expectation, limit: BoundedLimit limit_, after, needs }) = do
    config <- askPublicConfig
    page <- findArticles (defaultFindOpt { filter = filter, limit = Finite limit_, expectation = expectation, after = after, sort = sort })
    hasFullAccess <-
      if requestsFullArticleBody needs then checkSupporterStatus
      else η false

    articles <- page.items # traverse \(Article a) -> do
      let
        isPaywalled = a.profitable && not hasFullAccess
        magazineSection = case needs.magazineSection of
          NotNeeded -> NotGivenBecauseNotNeeded
          Needed _ _ -> case a.magazineIssue of
            Nothing -> Given Nothing
            Just (Projected.MagazineIssue mi) -> Given $
              case mi.section of
                Just s -> Just $ s <#> \{ name } -> name
                Nothing -> Nothing
        magazineIssuePageNumber = case needs.magazineIssuePageNumber of
          NotNeeded -> NotGivenBecauseNotNeeded
          Needed _ _ -> case a.magazineIssue of
            Nothing -> Given Nothing
            Just (Projected.MagazineIssue mi) -> Given mi.pageNumber
      lead <- buildLead needs.lead a.lead a.content
      content <-
        if isPaywalled then buildPaywalledContent needs.content a.content
        else buildContent needs.content a.content
      let
        notes = if isPaywalled then buildNotes needs.notes Nothing else buildNotes needs.notes a.notes
        sources = if isPaywalled then buildSources needs.sources Nothing else buildSources needs.sources a.sources
      η
        { id: build needs.id a.id
        , legacyId: build needs.legacyId a.legacyId
        , title: buildTitle needs.title a.title
        , lead
        , notes
        , sources
        , content
        , theme: build needs.theme a.theme
        , books: buildBooks needs.books a.books (buildBook config.objectStorage.urlBase)
        , author: buildAuthor config.objectStorage.urlBase needs.author a.author
        , illustrations: buildIllustrations needs.illustrations a.illustrations a.books (buildIllustration config.objectStorage.urlBase)
        , slug: build needs.slug a.slug
        , magazineSection
        , magazineIssuePageNumber
        , seoUpdatedAt: build needs.seoUpdatedAt a.seo.updatedAt
        , writtenAt: build needs.writtenAt (unwrap a.writtenAt).instant
        }

    η
      { articles
      , limit: limit_
      , hasNextPage: page.hasNextPage
      }

