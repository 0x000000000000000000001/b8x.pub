module Inter.Ui.Router.Menu.HandleAction.FetchSearchResults
  ( buildSearchMatchFilter
  , extractAuthorSuggestions
  , fetchSearchResults
  , minAuthorSuggestionQueryLength
  , minSemanticQueryLength
  , nextSearchPage
  , previousSearchPage
  ) where

import Core.Mod.Article.Content.Excerpt.CutStrategy (CutStrategy(..), Suffix(..), SuffixValue(..))
import Proem hiding (top, div)

import Core.Feat.Review.Message.Query.SearchArticles.Field.Needs (defaultNeeds)
import Core.Feat.Review.Message.Query.SearchArticles.Projection.Projection as ArticleFilter
import Core.Feat.Review.Message.Query.SearchArticles.Query (SearchArticles(..))
import Core.Feat.Review.Message.Query.SearchArticles.Result (Article)
import Core.Message.Query.Payload (Fold(..), Need(..))
import Core.Message.Query.Result (Return(..))
import Core.Message.Query.Result as QueryResult
import Core.Mod.Article.Content.Excerpt.Excerpt as ContentExcerpt
import Core.Mod.Article.Content.Message.Query.Opt (ExcerptOpt(..))
import Core.Mod.Article.Lead.Clean as LeadClean
import Core.Mod.Article.Title.Clean as TitleClean
import Core.Mod.Book.Cover.Message.Query.Opt (defaultCoverOpt)
import Core.Mod.Html.Html as Html
import Core.Mod.Projection.Finder.BoundedLimit.BoundedLimit as BoundedLimit
import Core.Mod.Projection.Finder.Expectation.Expectation (Expectation(..))
import Data.Array as Array
import Data.Foldable (foldl, for_)
import Data.Lens ((.~), (^.))
import Data.Map as Map
import Data.Maybe (Maybe(..), isJust, isNothing)
import Data.Newtype (unwrap)
import Data.String as String
import Data.Tuple (Tuple(..))
import Halogen (fork, gets, kill, modify_)
import Inter.Ui.Capability.ArticleCache.ArticleCache (extractOptionalCacheValue, extractRequiredCacheValue)
import Inter.Ui.Capability.ArticleCache.Trans (putArticleCache)
import Inter.Ui.Remote (query)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.TextWithMatchingWords.TextWithMatchingWords (SearchHighlights, normalizeWord)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Item (item)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Thumb.Thumb (extractThumb)
import Inter.Ui.Router.Menu.Core.Search.Results.Style.Style as Results
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.State.Search
  ( AuthorFilterValue
  , PaginationState(..)
  , SearchFetchKey
  , _authorFilter
  , _authorSuggestions
  , _controlled
  , _currentPageIndex
  , _forkId
  , _lastFetchedKey
  , _pagination
  , _results
  , _scope
  , _suggestionsForkId
  )
import Inter.Ui.Router.Menu.Type.State.State (_search)
import Inter.Ui.Type.ControlledState (ControlledState(..))
import Inter.Ui.Type.SearchScope (SearchScope(..))
import Network.RemoteData (RemoteData(..), isSuccess)
import Util.Html.Clean.Clean (TagList(..), untagAll)
import Util.Html.Clean.Render.Render (sanitizeHtml)
import Util.Html.Dom.Dom (scrollElementToTopByClass)
import Util.Type.String.String (Token(..), filterFrenchStopWords, tokenize)
import Util.Type.String.ToString as Util.Type.String.ToString

minSemanticQueryLength :: Int
minSemanticQueryLength = 4

minAuthorSuggestionQueryLength :: Int
minAuthorSuggestionQueryLength = 2

authorSuggestionsFetchLimit :: Int
authorSuggestionsFetchLimit = 10

maxAuthorSuggestions :: Int
maxAuthorSuggestions = 5

searchPageSize :: Int
searchPageSize = 12

tokenizeNormalized :: String -> Array String
tokenizeNormalized text =
  tokenize text
    # Array.mapMaybe
        ( case _ of
            Word w -> Just (normalizeWord w)
            Separator _ -> Nothing
        )

-- | Select the article text-match filter for a search input and active scope:
-- | - `ScopeAll`: hybrid mode (lexical < 4 chars, hybrid >= 4 chars, `lex:` / `sem:` prefixes).
-- | - Targeted scopes: direct lexical index filter without semantic noise or `@Python` calls.
buildSearchMatchFilter :: SearchScope -> String -> { queryText :: String, filter :: ArticleFilter.ArticleFilter }
buildSearchMatchFilter scope rawInput =
  let
    trimmed = String.trim rawInput
  in
    case scope of
      ScopeAll ->
        case String.stripPrefix (String.Pattern "lex:") trimmed of
          Just rest ->
            let
              q = String.trim rest
            in
              { queryText: q, filter: ArticleFilter.ArticleMatches { query: q, weight: 1.0 } }
          Nothing ->
            case String.stripPrefix (String.Pattern "sem:") trimmed of
              Just rest ->
                let
                  q = String.trim rest
                in
                  { queryText: q, filter: ArticleFilter.ArticleSemanticMatches { query: q, weight: 1.0 } }
              Nothing ->
                if String.length trimmed < minSemanticQueryLength then
                  { queryText: trimmed, filter: ArticleFilter.ArticleMatches { query: rawInput, weight: 1.0 } }
                else
                  { queryText: trimmed, filter: ArticleFilter.ArticleHybridMatches { query: trimmed, weight: 1.0 } }
      ScopeArticleTitle ->
        { queryText: trimmed, filter: ArticleFilter.ArticleHasTitle { title: Html.unsafeFromString trimmed, weight: 1.0 } }
      ScopeBookTitle ->
        { queryText: trimmed, filter: ArticleFilter.ArticleBookHasName { name: Html.unsafeFromString trimmed, weight: 1.0 } }
      ScopeArticleAuthor ->
        { queryText: trimmed, filter: ArticleFilter.ArticleAuthorHasName { name: Html.unsafeFromString trimmed, weight: 1.0 } }
      ScopeBookAuthor ->
        { queryText: trimmed, filter: ArticleFilter.ArticleBookAuthorHasName { name: Html.unsafeFromString trimmed, weight: 1.0 } }

buildHighlightTokens
  :: SearchScope
  -> Maybe AuthorFilterValue
  -> String
  -> SearchHighlights
buildHighlightTokens scope authorFilterState queryText =
  let
    queryTokens = filterFrenchStopWords (tokenizeNormalized queryText)

    filterArticleAuthorTokens = case authorFilterState of
      Just { name, ofBook: false } -> filterFrenchStopWords (tokenizeNormalized (untagAll false (unwrap name)))
      _ -> []

    filterBookAuthorTokens = case authorFilterState of
      Just { name, ofBook: true } -> filterFrenchStopWords (tokenizeNormalized (untagAll false (unwrap name)))
      _ -> []
  in
    case scope of
      ScopeAll ->
        { titleTokens: queryTokens
        , contentTokens: queryTokens
        , bookTitleTokens: queryTokens
        , articleAuthorTokens: queryTokens <> filterArticleAuthorTokens
        , bookAuthorTokens: queryTokens <> filterBookAuthorTokens
        }
      ScopeArticleTitle ->
        { titleTokens: queryTokens
        , contentTokens: []
        , bookTitleTokens: []
        , articleAuthorTokens: filterArticleAuthorTokens
        , bookAuthorTokens: filterBookAuthorTokens
        }
      ScopeBookTitle ->
        { titleTokens: []
        , contentTokens: []
        , bookTitleTokens: queryTokens
        , articleAuthorTokens: filterArticleAuthorTokens
        , bookAuthorTokens: filterBookAuthorTokens
        }
      ScopeArticleAuthor ->
        { titleTokens: []
        , contentTokens: []
        , bookTitleTokens: []
        , articleAuthorTokens: filterArticleAuthorTokens <> queryTokens
        , bookAuthorTokens: filterBookAuthorTokens
        }
      ScopeBookAuthor ->
        { titleTokens: []
        , contentTokens: []
        , bookTitleTokens: []
        , articleAuthorTokens: filterArticleAuthorTokens
        , bookAuthorTokens: filterBookAuthorTokens <> queryTokens
        }

-- | Extract deduplicated clickable author pills from lightweight `SearchArticles` hits.
-- | Every returned author is guaranteed to be linked to at least one published article.
extractAuthorSuggestions :: SearchScope -> Array String -> Array Article -> Array AuthorFilterValue
extractAuthorSuggestions scope queryTokens articles =
  let
    extractFromArticle :: Article -> Array AuthorFilterValue
    extractFromArticle art =
      let
        artAuthors =
          if scope == ScopeBookAuthor then []
          else case art.author of
            Given (Just { id: Given aid, name: Given aname }) ->
              [ { id: aid, name: aname, ofBook: false } ]
            _ -> []

        bkAuthors =
          if scope == ScopeArticleAuthor then []
          else case art.books of
            Given (QueryResult.Unfolded bks) ->
              bks >>= \b -> case b.authors of
                Given aus -> aus <#> \{ id: aid, name: aname } -> { id: aid, name: aname, ofBook: true }
                _ -> []
            _ -> []
      in
        artAuthors <> bkAuthors

    allCandidates :: Array AuthorFilterValue
    allCandidates = articles >>= extractFromArticle

    countTokenMatches :: AuthorFilterValue -> Int
    countTokenMatches cand =
      let
        candWords = tokenizeNormalized (untagAll false (unwrap cand.name))
        tokenMatches qt = Array.any (\cw -> String.contains (String.Pattern qt) cw) candWords
      in
        Array.length (Array.filter tokenMatches queryTokens)

    dedupKey :: AuthorFilterValue -> String
    dedupKey c = Util.Type.String.ToString.toString c.id <> ":" <> (if c.ofBook then "b" else "a")

    aggregate :: Boolean -> Array AuthorFilterValue -> Array AuthorFilterValue
    aggregate requireTokenMatch candidates =
      let
        accMap = foldl
          ( \acc cand ->
              let
                matches = countTokenMatches cand
              in
                if requireTokenMatch && matches == 0 then acc
                else
                  let
                    key = dedupKey cand
                  in
                    case Map.lookup key acc of
                      Just prev ->
                        Map.insert key (prev { freq = prev.freq + 1, matches = max prev.matches matches }) acc
                      Nothing ->
                        Map.insert key { cand, matches, freq: 1 } acc
          )
          Map.empty
          candidates

        entries :: Array { cand :: AuthorFilterValue, matches :: Int, freq :: Int }
        entries = map (\(Tuple _ v) -> v) (Map.toUnfoldable accMap)

        sorted = Array.sortBy
          ( \a b ->
              case compare b.matches a.matches of
                EQ -> compare b.freq a.freq
                ord -> ord
          )
          entries
      in
        Array.take maxAuthorSuggestions (map _.cand sorted)

    strictResults = aggregate true allCandidates
  in
    if not (Array.null strictResults) then
      strictResults
    else if scope == ScopeArticleAuthor || scope == ScopeBookAuthor then
      -- Explicit author search matched fuzzily in Postgres (e.g. typo): keep matched authors.
      aggregate false allCandidates
    else
      []

shouldSuggestAuthors :: SearchScope -> Maybe AuthorFilterValue -> String -> Boolean
shouldSuggestAuthors scope mAuthorFilter queryText =
  isNothing mAuthorFilter
    && String.length (String.trim queryText) >= minAuthorSuggestionQueryLength
    && (scope == ScopeAll || scope == ScopeArticleAuthor || scope == ScopeBookAuthor)

fetchAuthorSuggestions :: SearchScope -> Maybe AuthorFilterValue -> String -> MenuM Ɩ
fetchAuthorSuggestions scope mAuthorFilter queryText = do
  mPrevFork <- gets (_ ^. _search ◁ _suggestionsForkId)
  for_ mPrevFork kill
  modify_ (_search ◁ _suggestionsForkId .~ Nothing)

  if not (shouldSuggestAuthors scope mAuthorFilter queryText) then
    modify_ (_search ◁ _authorSuggestions .~ [])
  else do
    let
      trimmed = String.trim queryText
      queryTokens = tokenizeNormalized trimmed
      nameHtml = Html.unsafeFromString trimmed
      suggestionFilter = case scope of
        ScopeArticleAuthor ->
          ArticleFilter.ArticleAuthorHasName { name: nameHtml, weight: 1.0 }
        ScopeBookAuthor ->
          ArticleFilter.ArticleBookAuthorHasName { name: nameHtml, weight: 1.0 }
        _ ->
          ArticleFilter.ArticleAuthorHasName { name: nameHtml, weight: 1.0 }
            || ArticleFilter.ArticleBookAuthorHasName { name: nameHtml, weight: 1.0 }
      lightNeeds = defaultNeeds
        { author = Needed ι { id: Needed ι ι, name: Needed ι ι, biography: NotNeeded, portrait: NotNeeded }
        , books = Needed (Unfolded ι) $ Unfolded
            { id: NotNeeded
            , name: NotNeeded
            , year: NotNeeded
            , cover: NotNeeded
            , authors: Needed ι ι
            , editor: NotNeeded
            }
        }

    sfid <- fork do
      res <- query $ SearchArticles
        { sort: []
        , filter: Just suggestionFilter
        , limit: BoundedLimit.make authorSuggestionsFetchLimit
        , expectation: SlowerSomethingBetterThanQuickNothing
        , after: Nothing
        , needs: lightNeeds
        }
      case res of
        Success { articles } ->
          modify_ (_search ◁ _authorSuggestions .~ extractAuthorSuggestions scope queryTokens articles)
        _ ->
          modify_ (_search ◁ _authorSuggestions .~ [])
      modify_ (_search ◁ _suggestionsForkId .~ Nothing)

    modify_ (_search ◁ _suggestionsForkId .~ Just sfid)

fetchSearchResults :: MenuM Ɩ
fetchSearchResults = do
  controlledState <- gets (_ ^. _search ◁ _controlled)
  authorFilterState <- gets (_ ^. _search ◁ _authorFilter)
  scope <- gets (_ ^. _search ◁ _scope)

  let
    value = case controlledState of
      Controlled c -> c.query
      Uncontrolled c -> c.query
    { queryText, filter: matchFilter } = buildSearchMatchFilter scope value
    fetchKey :: SearchFetchKey
    fetchKey =
      { query: value
      , authorFilter: authorFilterState <#> \f -> { id: f.id, ofBook: f.ofBook }
      , scope
      }

  lastFetchedKey <- gets (_ ^. _search ◁ _lastFetchedKey)
  mSearchForkId <- gets _.search.forkId
  currentResults <- gets (_ ^. _search ◁ _results)

  let
    alreadyLoadedOrLoading =
      lastFetchedKey == Just fetchKey
        && (isJust mSearchForkId || isSuccess currentResults)

  if alreadyLoadedOrLoading then
    ηι
  else do
    for_ mSearchForkId kill

    -- Do not issue an empty targeted text query when no author pill is active.
    if scope /= ScopeAll && queryText == "" && isNothing authorFilterState then do
      mSugFork <- gets (_ ^. _search ◁ _suggestionsForkId)
      for_ mSugFork kill
      modify_ (_search ◁ _forkId .~ Nothing)
      modify_ (_search ◁ _suggestionsForkId .~ Nothing)
      modify_ (_search ◁ _lastFetchedKey .~ Nothing)
      modify_ (_search ◁ _authorSuggestions .~ [])
      modify_ (_search ◁ _results .~ NotAsked)
      modify_ (_search ◁ _pagination .~ NotSearchedYet)
      modify_ (_search ◁ _currentPageIndex .~ 0)
    else do
      modify_ (_search ◁ _lastFetchedKey .~ Just fetchKey)
      modify_ (_search ◁ _pagination .~ FetchingFirstPage)

      fetchAuthorSuggestions scope authorFilterState queryText

      let
        normSearches@{ contentTokens } = buildHighlightTokens scope authorFilterState queryText
        needed = Needed ι ι
        needs = defaultNeeds
          { id = needed
          , title = Needed
              { untagHtml:
                  { whitelist: TitleClean.defaultUntagWhitelist
                  , blacklistInWhitelist: Tags []
                  }
              }
              ι
          , writtenAt = needed
          , lead =
              Needed
                { fallbackToContentExcerpt: Just { cutStrategy: OnSentenceEnd { min: 200, max: 300, suffix: OnlyOnHardSentenceCut Default }, newlineReplacement: Just " ¶ " }
                , untagHtml:
                    { whitelist: LeadClean.defaultUntagWhitelist
                    , blacklistInWhitelist: Tags []
                    }
                }
                { isFallback: Needed ι ι
                }
          , content =
              if Array.null contentTokens then
                NotNeeded
              else
                Needed
                  { excerpt: YesBestMatchingWords { newlineReplacement: Just " ¶ ", words: contentTokens }
                  , untagHtml:
                      { whitelist: ContentExcerpt.defaultUntagWhitelist
                      , blacklistInWhitelist: Tags []
                      }
                  }
                  ι
          , author = Needed ι { id: Needed ι ι, name: Needed ι ι, biography: NotNeeded, portrait: NotNeeded }
          , books = Needed (Unfolded ι) $ Unfolded
              { id: NotNeeded
              , name: Needed ι ι
              , year: NotNeeded
              , cover: Needed defaultCoverOpt { src: Needed { absolute: true } ι, dimensions: NotNeeded }
              , authors: needed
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
          , slug = needed
          }

        publishResults newItems = do
          modify_ $ (_search ◁ _results .~ Success [ newItems ])
            ◁ (_search ◁ _currentPageIndex .~ 0)
          scrollElementToTopByClass Results.staticClass

        toHtml menuId a =
          { html: item menuId (extractThumb a) normSearches a
          , id: case a.id of
              Given id -> Just id
              _ -> Nothing
          }

      fid <- fork $ do
        menuId <- gets _.id

        -- Fast path: opening search with an empty query in ScopeAll and no author filter
        -- fetches the default latest articles in 1 roundtrip instead of 3 sequential ones.
        if scope == ScopeAll && queryText == "" && isNothing authorFilterState then do
          res <- query $ SearchArticles
            { sort: []
            , filter: Nothing
            , limit: BoundedLimit.make searchPageSize
            , expectation: SlowerSomethingBetterThanQuickNothing
            , after: Nothing
            , needs
            }
          let defaultCtx = { filter: Nothing, expectation: SlowerSomethingBetterThanQuickNothing }
          case res of
            Success { articles, hasNextPage } -> do
              ø $ fork $ cacheSearchArticles articles
              publishResults (articles <#> toHtml menuId)
              modify_ $ (_search ◁ _pagination .~ Displaying { context: defaultCtx, hasNextPage })
            _ -> do
              modify_ (_search ◁ _lastFetchedKey .~ Nothing)
              modify_ $ (_search ◁ _pagination .~ Displaying { context: defaultCtx, hasNextPage: false })
        else do
          let
            baseFilter = case authorFilterState of
              Just { id: authorId, ofBook: true } ->
                let
                  f = ArticleFilter.ArticleBookAuthorHasId authorId
                in
                  if queryText == "" then f else matchFilter && f
              Just { id: authorId, ofBook: false } ->
                let
                  f = ArticleFilter.ArticleAuthorHasId authorId
                in
                  if queryText == "" then f else matchFilter && f
              Nothing -> matchFilter

            buildQuery expectation filter limit = SearchArticles
              { sort: []
              , filter: Just filter
              , limit: BoundedLimit.make limit
              , expectation
              , after: Nothing
              , needs
              }

            ctx1 = { filter: Just baseFilter, expectation: QuickNothingBetterThanSlowerSomething }

          res1 <- query (buildQuery QuickNothingBetterThanSlowerSomething baseFilter searchPageSize)

          case res1 of
            Success { articles: articles1, hasNextPage: hasNextPage1 } -> do
              ø $ fork $ cacheSearchArticles articles1
              let res1Items = articles1 <#> toHtml menuId

              if Array.length articles1 < searchPageSize then do
                -- Never wipe currently visible results with `[]` while fallback queries are still in flight.
                when (not (Array.null res1Items)) $ publishResults res1Items

                let
                  res1Ids = Array.mapMaybe
                    ( \a -> case a.id of
                        Given id -> Just id
                        _ -> Nothing
                    )
                    articles1
                  filter2 = Array.foldl (\acc id -> acc && (ArticleFilter.ArticleHasNotId id)) baseFilter res1Ids
                  limit2 = searchPageSize - Array.length articles1

                res2 <- query (buildQuery SlowerSomethingBetterThanQuickNothing filter2 limit2)
                case res2 of
                  Success { articles: articles2, hasNextPage: hasNextPage2 } -> do
                    ø $ fork $ cacheSearchArticles articles2
                    let
                      res2Items = articles2 <#> toHtml menuId
                      res12Items = res1Items <> res2Items
                      ctx2 = { filter: Just filter2, expectation: SlowerSomethingBetterThanQuickNothing }

                    -- Only pad with unfiltered fallback articles (`res3`) in `ScopeAll` mode.
                    -- Targeted scopes never pad with unrelated articles.
                    if scope == ScopeAll && Array.length articles2 < limit2 then do
                      when (not (Array.null res12Items)) $ publishResults res12Items

                      let
                        limit3 = limit2 - Array.length articles2
                        res12Ids = Array.mapMaybe
                          ( \a -> case a.id of
                              Given id -> Just id
                              _ -> Nothing
                          )
                          (articles1 <> articles2)
                        exclusionFilter = case Array.uncons res12Ids of
                          Nothing -> Nothing
                          Just { head, tail } -> Just $ Array.foldl (\acc id -> acc && (ArticleFilter.ArticleHasNotId id)) (ArticleFilter.ArticleHasNotId head) tail

                        filter3 = case authorFilterState of
                          Just { id: authorId, ofBook: true } ->
                            let
                              authFilter = ArticleFilter.ArticleBookAuthorHasId authorId
                            in
                              case exclusionFilter of
                                Just ex -> Just (authFilter && ex)
                                Nothing -> Just authFilter
                          Just { id: authorId, ofBook: false } ->
                            let
                              authFilter = ArticleFilter.ArticleAuthorHasId authorId
                            in
                              case exclusionFilter of
                                Just ex -> Just (authFilter && ex)
                                Nothing -> Just authFilter
                          Nothing -> exclusionFilter

                      res3 <- query $ SearchArticles
                        { sort: []
                        , filter: filter3
                        , limit: BoundedLimit.make limit3
                        , expectation: SlowerSomethingBetterThanQuickNothing
                        , after: Nothing
                        , needs
                        }
                      let filter3Ctx = { filter: filter3, expectation: SlowerSomethingBetterThanQuickNothing }
                      case res3 of
                        Success { articles: articles3, hasNextPage: hasNextPage3 } -> do
                          ø $ fork $ cacheSearchArticles articles3
                          let res3Items = articles3 <#> toHtml menuId
                          publishResults (res12Items <> res3Items)
                          modify_ $ (_search ◁ _pagination .~ Displaying { context: filter3Ctx, hasNextPage: hasNextPage3 })
                        _ -> do
                          publishResults res12Items
                          modify_ $ (_search ◁ _pagination .~ Displaying { context: filter3Ctx, hasNextPage: false })
                    else do
                      publishResults res12Items
                      modify_ $ (_search ◁ _pagination .~ Displaying { context: ctx2, hasNextPage: hasNextPage2 })
                  _ -> do
                    when (not (Array.null res1Items)) $ publishResults res1Items
                    modify_ (_search ◁ _lastFetchedKey .~ Nothing)
                    modify_ $ (_search ◁ _pagination .~ Displaying { context: ctx1, hasNextPage: false })
              else do
                publishResults res1Items
                modify_ $ (_search ◁ _pagination .~ Displaying { context: ctx1, hasNextPage: hasNextPage1 })
            _ -> do
              modify_ (_search ◁ _lastFetchedKey .~ Nothing)
              modify_ $ (_search ◁ _pagination .~ Displaying { context: ctx1, hasNextPage: false })

        modify_ (_search ◁ _forkId .~ Nothing)

      modify_ (_search ◁ _forkId .~ Just fid)

cacheSearchArticles :: Array Article -> MenuM Ɩ
cacheSearchArticles articles = for_ articles \art -> do
  let
    slugVal = extractRequiredCacheValue "art.slug" art.slug
    titleVal = sanitizeHtml (unwrap (extractRequiredCacheValue "art.title" art.title))

    bookAuthors = case extractRequiredCacheValue "art.books" art.books of
      QueryResult.Unfolded bks -> bks >>= \b -> extractRequiredCacheValue "b.authors" b.authors <#> \a -> sanitizeHtml (untagAll false (unwrap a.name))
      _ -> []

    articleAuthorTxt = extractOptionalCacheValue "art.author" art.author <#> \a ->
      { id: Util.Type.String.ToString.toString (extractRequiredCacheValue "a.id" a.id), name: sanitizeHtml (untagAll false (unwrap (extractRequiredCacheValue "a.name" a.name))) }

    leadVal =
      let
        l = extractRequiredCacheValue "art.lead" art.lead
      in
        { lead: extractOptionalCacheValue "l.lead" l.lead <#> \h -> sanitizeHtml (unwrap h)
        , isFallback: extractRequiredCacheValue "l.isFallback" l.isFallback
        }

    illustrations = extractRequiredCacheValue "art.illustrations" art.illustrations

    firstIll = Array.head illustrations

    imageVal = case firstIll of
      Just ill ->
        let
          isFb = extractRequiredCacheValue "ill.isFallback" ill.isFallback
          illCaption = extractOptionalCacheValue "ill.caption" ill.caption <#> \cap -> sanitizeHtml (unwrap cap)
          image = extractRequiredCacheValue "ill.image" ill.image
          dims = extractRequiredCacheValue "image.dimensions" image.dimensions
          w = extractRequiredCacheValue "dims.width" dims.width
          h = extractRequiredCacheValue "dims.height" dims.height
          src = extractRequiredCacheValue "image.src" image.src
        in
          Just { src: src, dimensions: { width: w, height: h }, caption: illCaption, isFallback: isFb }
      Nothing -> Nothing

  when (Util.Type.String.ToString.toString slugVal /= "") $ putArticleCache (Util.Type.String.ToString.toString slugVal)
    { slug: slugVal
    , title: titleVal
    , bookAuthors: bookAuthors
    , author: articleAuthorTxt
    , lead: leadVal
    , illustration: imageVal
    , writtenAt: extractRequiredCacheValue "art.writtenAt" art.writtenAt
    }

nextSearchPage :: MenuM Ɩ
nextSearchPage = do
  paginationState <- gets (_.search ▷ _.pagination)
  currentPage <- gets (_.search ▷ _.currentPageIndex)
  resultsRes <- gets (_.search ▷ _.results)

  case paginationState of
    Displaying { context: ctx, hasNextPage: true } -> do
      case resultsRes of
        Success pages -> do
          if currentPage + 1 < Array.length pages then do
            -- The next page is already cached!
            modify_ (_search ◁ _currentPageIndex .~ currentPage + 1)
            scrollElementToTopByClass Results.staticClass
          else do
            -- We need to fetch the next page
            modify_ (_search ◁ _pagination .~ FetchingNextPage { context: ctx })

            menuId <- gets _.id
            controlledState <- gets (_ ^. _search ◁ _controlled)
            authorFilterState <- gets (_ ^. _search ◁ _authorFilter)
            scope <- gets (_ ^. _search ◁ _scope)

            let
              searchQuery = case controlledState of
                Controlled c -> c.query
                Uncontrolled c -> c.query

              lastPage = Array.last pages
              lastItem = lastPage >>= Array.last
              afterCursor = case lastItem of
                Just it -> it.id
                Nothing -> Nothing

              value = (buildSearchMatchFilter scope searchQuery).queryText
              normSearches@{ contentTokens } = buildHighlightTokens scope authorFilterState value

              needed = Needed ι ι
              needs = defaultNeeds
                { id = needed
                , title = Needed
                    { untagHtml: { whitelist: TitleClean.defaultUntagWhitelist, blacklistInWhitelist: Tags [] }
                    }
                    ι
                , writtenAt = needed
                , lead = Needed
                    { fallbackToContentExcerpt: Just { cutStrategy: OnSentenceEnd { min: 200, max: 300, suffix: OnlyOnHardSentenceCut Default }, newlineReplacement: Just " ¶ " }
                    , untagHtml: { whitelist: LeadClean.defaultUntagWhitelist, blacklistInWhitelist: Tags [] }
                    }
                    { isFallback: Needed ι ι }
                , content =
                    if Array.null contentTokens then
                      NotNeeded
                    else
                      Needed
                        { excerpt: YesBestMatchingWords { newlineReplacement: Just " ¶ ", words: contentTokens }
                        , untagHtml: { whitelist: ContentExcerpt.defaultUntagWhitelist, blacklistInWhitelist: Tags [] }
                        }
                        ι
                , author = Needed ι { id: Needed ι ι, name: Needed ι ι, biography: NotNeeded, portrait: NotNeeded }
                , books = Needed (Unfolded ι) $ Unfolded
                    { id: NotNeeded, name: Needed ι ι, year: NotNeeded, cover: Needed defaultCoverOpt { src: Needed { absolute: true } ι, dimensions: NotNeeded }, authors: needed, editor: Needed ι ι }
                , illustrations = Needed { priorizeRatio: Just (16.0 / 9.0), fallbackToBookCovers: true }
                    { image: Needed ι { src: Needed { absolute: true } ι, dimensions: Needed ι { width: Needed ι ι, height: Needed ι ι } }
                    , caption: Needed ι ι
                    , isFallback: Needed ι ι
                    }
                , slug = needed
                }

              toHtml mId a =
                { html: item mId (extractThumb a) normSearches a
                , id: case a.id of
                    Given id -> Just id
                    _ -> Nothing
                }

            res <- query $ SearchArticles
              { sort: []
              , filter: ctx.filter
              , limit: BoundedLimit.make searchPageSize
              , expectation: ctx.expectation
              , after: afterCursor
              , needs
              }

            case res of
              Success { articles, hasNextPage: newHasNextPage } -> do
                ø $ fork $ cacheSearchArticles articles
                let
                  newItems = articles <#> toHtml menuId
                  mergedPages = Array.snoc pages newItems
                modify_ (_search ◁ _results .~ Success mergedPages)
                modify_ (_search ◁ _currentPageIndex .~ currentPage + 1)
                modify_ (_search ◁ _pagination .~ Displaying { context: ctx, hasNextPage: newHasNextPage })
                scrollElementToTopByClass Results.staticClass
              _ -> do
                modify_ (_search ◁ _pagination .~ Displaying { context: ctx, hasNextPage: true })
        _ -> ηι
    _ -> ηι

previousSearchPage :: MenuM Ɩ
previousSearchPage = do
  currentPage <- gets (_.search ▷ _.currentPageIndex)
  when (currentPage > 0) do
    modify_ (_search ◁ _currentPageIndex .~ currentPage - 1)
    scrollElementToTopByClass Results.staticClass
