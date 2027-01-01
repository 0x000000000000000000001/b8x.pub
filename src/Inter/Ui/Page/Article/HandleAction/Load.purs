module Inter.Ui.Page.Article.HandleAction.Load
  ( load
  , refreshArticleSilently
  ) where

import Core.Mod.Article.Content.Excerpt.CutStrategy (CutStrategy(..), Suffix(..), SuffixValue(..))
import Proem

import Core.Feat.Review.Message.Command.TrackArticleRead.Command (TrackArticleRead(..))
import Core.Feat.Review.Message.Query.GetArticle.Field.Needs (defaultNeeds)
import Core.Feat.Review.Message.Query.GetArticle.Query (GetArticle(..))
import Core.Feat.Review.Message.Query.SearchArticles.Field.Needs as SearchNeeds
import Core.Feat.Review.Message.Query.SearchArticles.Query (SearchArticles(..))
import Core.Message.Query.Payload (Fold(..), Need(..))
import Core.Message.Query.Result (Return(..))
import Core.Message.Query.Result as QueryResult
import Core.Mod.Article.Content.Message.Query.Opt (defaultContentOpt)
import Core.Mod.Article.Identifier.ArticleIdentifier (ArticleIdentifier(..))
import Core.Mod.Article.Slug.Slug (Slug)
import Core.Mod.Article.Lead.Clean as LeadClean
import Core.Feat.Review.Message.Query.SearchArticles.Projection.Projection as ArticleFilter
import Core.Mod.Article.Title.Clean as TitleClean
import Core.Mod.Book.Cover.Message.Query.Opt (defaultCoverOpt)
import Core.Mod.Projection.Finder.BoundedLimit.BoundedLimit as BoundedLimit
import Core.Mod.Projection.Finder.Expectation.Expectation (Expectation(..))
import Data.Array as Array
import Data.Foldable (for_)
import Data.Lens ((.~))
import Data.Maybe (Maybe(..))
import Data.Traversable (traverse)
import Data.Tuple (Tuple(..), snd)
import Effect.Random (randomInt)
import Effect.Aff as Aff
import Halogen (fork, gets, kill, liftAff, liftEffect, modify_, raise)
import Inter.Api.Social.Meta.Route.Article.Shared (buildMeta, makeQuery)
import Inter.Ui.Capability.ArticleCache.Trans (putArticleCache)
import Inter.Ui.Page.Article.Type (ArticleM, Output(..), _article, _issueArticles, _loadForkId, _relatedArticles)
import Inter.Ui.Remote (query, queryUpdateMeta, command_)
import Network.RemoteData (RemoteData(..))
import Util.Html.Clean.Clean (TagList(..), untagAll)
import Util.Type.String.ToString (toString)
import Util.Html.Clean.Render.Render (SanitizedHtmlString, sanitizeHtml)
import Util.Html.Clean.Render.WpAutop.WpAutop (wpAutop)
import Core.Mod.Html.Html (NonEmptyHtml)
import Data.Newtype (unwrap)
import Core.Feat.Review.Message.Query.GetArticle.Result (Article) as GetArticle
import Core.Feat.Review.Message.Query.SearchArticles.Result (Article) as Search
import Inter.Ui.Type.Model (UiArticle, UiSearchArticle)
import Inter.Ui.Capability.ArticleCache.ArticleCache (extractRequiredCacheValue, extractOptionalCacheValue)
import Util.Html.Dom.Ad (ensureAds)
import Web.HTML as Web.HTML
import Web.HTML.Window as Web.HTML.Window
import Web.DOM.ParentNode as Web.DOM.ParentNode
import Web.HTML.HTMLDocument as Web.HTML.HTMLDocument

cleanNonEmpty :: NonEmptyHtml -> SanitizedHtmlString
cleanNonEmpty c = sanitizeHtml (unwrap c)

cleanNonEmptyStripTags :: NonEmptyHtml -> SanitizedHtmlString
cleanNonEmptyStripTags c = sanitizeHtml (untagAll false (unwrap c))

cleanWpNonEmpty :: NonEmptyHtml -> SanitizedHtmlString
cleanWpNonEmpty c = sanitizeHtml (wpAutop false (unwrap c))

toUiArticle :: GetArticle.Article -> UiArticle
toUiArticle art =
  { id: art.id
  , legacyId: art.legacyId
  , title: art.title <#> cleanNonEmpty
  , lead: art.lead <#> \l -> { lead: l.lead <#> map cleanNonEmpty, isFallback: l.isFallback }
  , content: art.content <#> cleanWpNonEmpty
  , notes: art.notes <#> map cleanWpNonEmpty
  , sources: art.sources <#> map cleanWpNonEmpty
  , theme: art.theme
  , author: art.author <#> map (\a -> { id: a.id, name: a.name <#> cleanNonEmptyStripTags, biography: a.biography <#> map cleanWpNonEmpty, portrait: a.portrait })
  , books: art.books <#> case _ of
      QueryResult.Unfolded bks -> QueryResult.Unfolded $ bks <#> \b ->
        { id: b.id
        , name: b.name <#> cleanNonEmpty
        , year: b.year
        , cover: b.cover
        , authors: b.authors <#> map (\a -> { id: a.id, name: cleanNonEmptyStripTags a.name })
        , editor: b.editor <#> map cleanNonEmpty
        }
      QueryResult.Folded f -> QueryResult.Folded f
  , illustrations: art.illustrations <#> map (\ill -> { image: ill.image, caption: ill.caption <#> map cleanNonEmpty, isFallback: ill.isFallback })
  , magazineIssue: art.magazineIssue
  , writtenAt: art.writtenAt
  , profitable: art.profitable
  , paywalled: art.paywalled
  }

toUiSearchArticle :: Search.Article -> UiSearchArticle
toUiSearchArticle art =
  { id: art.id
  , legacyId: art.legacyId
  , title: art.title <#> cleanNonEmpty
  , lead: art.lead <#> \l -> { lead: l.lead <#> map cleanNonEmpty, isFallback: l.isFallback }
  , content: art.content <#> cleanWpNonEmpty
  , notes: art.notes <#> map cleanWpNonEmpty
  , sources: art.sources <#> map cleanWpNonEmpty
  , theme: art.theme
  , author: art.author <#> map (\a -> { id: a.id, name: a.name <#> cleanNonEmptyStripTags, biography: a.biography <#> map cleanWpNonEmpty, portrait: a.portrait })
  , books: art.books <#> case _ of
      QueryResult.Unfolded bks -> QueryResult.Unfolded $ bks <#> \b ->
        { id: b.id
        , name: b.name <#> cleanNonEmpty
        , year: b.year
        , cover: b.cover
        , authors: b.authors <#> map (\a -> { id: a.id, name: cleanNonEmptyStripTags a.name })
        , editor: b.editor <#> map cleanNonEmpty
        }
      QueryResult.Folded f -> QueryResult.Folded f
  , illustrations: art.illustrations <#> map (\ill -> { image: ill.image, caption: ill.caption <#> map cleanNonEmpty, isFallback: ill.isFallback })
  , slug: art.slug
  , writtenAt: art.writtenAt
  }

load :: ArticleM Ɩ
load = loadArticle false

refreshArticleSilently :: ArticleM Ɩ
refreshArticleSilently = loadArticle true

loadArticle :: Boolean -> ArticleM Ɩ
loadArticle silent = do
  prevFork <- gets _.loadForkId
  for_ prevFork kill
  modify_ (_loadForkId .~ Nothing)

  state <- gets identity
  let
    slug = state.input.slug
    wasAlreadyLoaded = case state.article of
      Success (Just _) -> true
      _ -> false
    keepExistingView = silent && wasAlreadyLoaded

  unless keepExistingView do
    ø $ fork $ queryUpdateMeta (map (buildMeta Nothing)) (makeQuery slug)
    modify_ (_article .~ Loading)

  fid <- fork do
    res <- query $ GetArticle
      { identifier: Slug slug
      , needs: defaultNeeds
          { id = Needed ι ι
          , title = Needed
              { untagHtml:
                  { whitelist: TitleClean.defaultUntagWhitelist
                  , blacklistInWhitelist: Tags []
                  }
              }
              ι
          , lead =
              Needed
                { fallbackToContentExcerpt: Just { cutStrategy: OnSentenceEnd { min: 200, max: 300, suffix: OnlyOnHardSentenceCut Default }, newlineReplacement: Just " " }
                , untagHtml:
                    { whitelist: LeadClean.defaultUntagWhitelist
                    , blacklistInWhitelist: Tags []
                    }
                }
                { isFallback: Needed ι ι
                }

          , content = Needed defaultContentOpt { untagHtml = { whitelist: All, blacklistInWhitelist: Tags [] } } ι
          , notes = Needed ι ι
          , sources = Needed ι ι
          , author = Needed ι
              { id: Needed ι ι
              , name: Needed ι ι
              , biography: Needed ι ι
              , portrait: Needed ι
                  { src: Needed { absolute: true } ι
                  , dimensions: Needed ι { width: Needed ι ι, height: Needed ι ι }
                  }
              }
          , books = Needed (Unfolded ι) $ Unfolded
              { id: NotNeeded
              , name: Needed ι ι
              , year: Needed ι ι
              , cover: Needed defaultCoverOpt { src: Needed { absolute: true } ι, dimensions: NotNeeded }
              , authors: Needed ι ι
              , editor: Needed ι ι
              }
          , illustrations = Needed
              { priorizeRatio: Nothing
              , fallbackToBookCovers: false
              }
              { image: Needed ι
                  { src: Needed { absolute: true } ι
                  , dimensions: Needed ι { width: Needed ι ι, height: Needed ι ι }
                  }
              , caption: Needed ι ι
              , isFallback: Needed ι ι
              }
          , magazineIssue = Needed ι ι
          , writtenAt = Needed ι ι
          , profitable = Needed ι ι
          , paywalled = Needed ι ι
          }
      }

    let cleanedRes = map (map toUiArticle) res

    case cleanedRes of
      Success (Just art) -> do
        modify_ (_article .~ cleanedRes)
        unless keepExistingView $ afterInitialArticleLoad slug art
      Success Nothing -> do
        modify_ (_article .~ cleanedRes)
        raise ArticleNotFound
      _ ->
        -- Keep the currently visible article intact on a transient silent-refresh failure.
        unless keepExistingView $ modify_ (_article .~ cleanedRes)

    modify_ (_loadForkId .~ Nothing)

  modify_ (_loadForkId .~ Just fid)

afterInitialArticleLoad :: Slug -> UiArticle -> ArticleM Ɩ
afterInitialArticleLoad slug art = do
        let
          waitForDom = do
            mbEl <- liftEffect do
              win <- Web.HTML.window
              doc <- Web.HTML.Window.document win
              Web.DOM.ParentNode.querySelector (Web.DOM.ParentNode.QuerySelector "[data-loaded]") (Web.HTML.HTMLDocument.toParentNode doc)
            case mbEl of
              Just _ -> do 
                liftAff $ Aff.delay (Aff.Milliseconds 100.0)
                ʌ ensureAds
              Nothing -> do
                liftAff $ Aff.delay (Aff.Milliseconds 150.0)
                waitForDom
        ø $ fork waitForDom
        let
          slugStr = toString slug

          titleVal = extractRequiredCacheValue "art.title" art.title

          titleStr = unwrap titleVal

          articleAuthorTxt = extractOptionalCacheValue "art.author" art.author <#> \a ->
            { id: toString (extractRequiredCacheValue "a.id" a.id), name: extractRequiredCacheValue "a.name" a.name }

          bookAuthors = case extractRequiredCacheValue "art.books" art.books of
            QueryResult.Unfolded bks -> bks >>= \b -> extractRequiredCacheValue "b.authors" b.authors <#> \a -> a.name
            _ -> []

          leadVal =
            let
              l = extractRequiredCacheValue "art.lead" art.lead
            in
              { lead: extractOptionalCacheValue "l.lead" l.lead, isFallback: extractRequiredCacheValue "l.isFallback" l.isFallback }

          illustrations = extractRequiredCacheValue "art.illustrations" art.illustrations

          firstIll = Array.head illustrations

          imageVal = case firstIll of
            Nothing -> Nothing
            Just ill ->
              let
                image = extractRequiredCacheValue "ill.image" ill.image
                dims = extractRequiredCacheValue "image.dimensions" image.dimensions
                w = extractRequiredCacheValue "dims.width" dims.width
                h = extractRequiredCacheValue "dims.height" dims.height
                src = extractRequiredCacheValue "image.src" image.src
                isFallback = extractRequiredCacheValue "ill.isFallback" ill.isFallback
                caption = extractOptionalCacheValue "ill.caption" ill.caption
              in
                Just { src, dimensions: { width: w, height: h }, caption, isFallback }

        when (slugStr /= "") $ putArticleCache slugStr
          { slug: slug
          , title: titleVal
          , bookAuthors: bookAuthors
          , author: articleAuthorTxt
          , lead: leadVal
          , illustration: imageVal
          , writtenAt: extractRequiredCacheValue "art.writtenAt" art.writtenAt
          }

        let
          resId = case art.id of
            Given i -> Just i
            _ -> Nothing

        case resId of
          Just id -> do
            ø $ fork $ command_ $ TrackArticleRead { id }

            modify_ (_relatedArticles .~ Loading)
            let
              similarFilter =
                (ArticleFilter.ArticleSimilarTo { id, weight: 1.0 })
                  && (ArticleFilter.ArticleHasAtLeastOneIllustration true)
                  && (ArticleFilter.ArticleHasNotId id)

              lexicalFallbackFilter =
                (ArticleFilter.ArticleMatches { query: titleStr, weight: 3.0 })
                  && (ArticleFilter.ArticleHasAtLeastOneIllustration true)
                  && (ArticleFilter.ArticleHasNotId id)

              needs = SearchNeeds.defaultNeeds
                { id = Needed ι ι
                , title = Needed
                    { untagHtml:
                        { whitelist: TitleClean.defaultUntagWhitelist
                        , blacklistInWhitelist: Tags []
                        }
                    }
                    ι
                , lead =
                    Needed
                      { fallbackToContentExcerpt: Just { cutStrategy: OnSentenceEnd { min: 200, max: 300, suffix: OnlyOnHardSentenceCut Default }, newlineReplacement: Just " " }
                      , untagHtml:
                          { whitelist: LeadClean.defaultUntagWhitelist
                          , blacklistInWhitelist: Tags []
                          }
                      }
                      { isFallback: Needed ι ι
                      }
                , author = Needed ι { id: Needed ι ι, name: Needed ι ι, biography: NotNeeded, portrait: NotNeeded }
                , books = Needed (Unfolded ι) $ Unfolded
                    { id: NotNeeded
                    , name: Needed ι ι
                    , year: NotNeeded
                    , cover: NotNeeded
                    , authors: Needed ι ι
                    , editor: Needed ι ι
                    }
                , illustrations = Needed
                    { priorizeRatio: Just (16.0 / 9.0)
                    , fallbackToBookCovers: true
                    }
                    { image: Needed ι
                        { src: Needed { absolute: true } ι
                        , dimensions: Needed ι { width: Needed ι ι, height: Needed ι ι }
                        }
                    , caption: Needed ι ι
                    , isFallback: Needed ι ι
                    }
                , slug = Needed ι ι
                , writtenAt = Needed ι ι
                }

            ø $ fork $ do
              -- Pure HNSW vector similarity (0 @Python calls on read); gracefully falls back
              -- to lexical title matching if the article's embedding is not backfilled yet.
              relRes <- query $ SearchArticles
                { sort: []
                , filter: Just similarFilter
                , limit: BoundedLimit.make 12
                , expectation: SlowerSomethingBetterThanQuickNothing
                , after: Nothing
                , needs
                }
              case relRes of
                Success { articles } | not (Array.null articles) ->
                  modify_ (_relatedArticles .~ Success (map toUiSearchArticle articles))
                Success _ | titleStr /= "" -> do
                  fbRes <- query $ SearchArticles
                    { sort: []
                    , filter: Just lexicalFallbackFilter
                    , limit: BoundedLimit.make 12
                    , expectation: SlowerSomethingBetterThanQuickNothing
                    , after: Nothing
                    , needs
                    }
                  case fbRes of
                    Success { articles } -> modify_ (_relatedArticles .~ Success (map toUiSearchArticle articles))
                    _ -> modify_ (_relatedArticles .~ Failure "Could not load related articles")
                Success { articles } ->
                  modify_ (_relatedArticles .~ Success (map toUiSearchArticle articles))
                _ -> modify_ (_relatedArticles .~ Failure "Could not load related articles")

            let
              mMagIssue = case art.magazineIssue of
                Given (Just mi) -> Just mi
                _ -> Nothing

            case mMagIssue of
              Just mi -> do
                modify_ (_issueArticles .~ Loading)
                ø $ fork $ do
                  let
                    issueFilter = (ArticleFilter.ArticleMagazineIssueHasId (unwrap mi).issue.id) && (ArticleFilter.ArticleHasAtLeastOneIllustration true) && (ArticleFilter.ArticleHasNotId id)
                  issRes <- query $ SearchArticles
                    { sort: []
                    , filter: Just issueFilter
                    , limit: BoundedLimit.make 100
                    , expectation: SlowerSomethingBetterThanQuickNothing
                    , after: Nothing
                    , needs
                    }
                  case issRes of
                    Success { articles } -> do
                      shuffled <- ʌ $ do
                        withRands <- traverse
                          ( \a -> do
                              r <- randomInt 0 1000000
                              pure (Tuple r a)
                          )
                          articles
                        pure $ map snd $ Array.sortBy (\(Tuple r1 _) (Tuple r2 _) -> compare r1 r2) withRands
                      modify_ (_issueArticles .~ Success (map toUiSearchArticle (Array.take 12 shuffled)))
                    _ -> modify_ (_issueArticles .~ Failure "Could not load issue articles")
              Nothing -> modify_ (_issueArticles .~ Success [])
          _ -> ηι
