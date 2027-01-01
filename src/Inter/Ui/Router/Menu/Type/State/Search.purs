module Inter.Ui.Router.Menu.Type.State.Search where

import Proem

import Core.Feat.Review.Message.Query.SearchArticles.Projection.Projection (ArticleFilter)
import Core.Mod.Article.Id.Id (ArticleId)
import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author
import Core.Mod.Projection.Finder.Expectation.Expectation (Expectation)
import Data.Lens (Lens')
import Data.Lens.Record (prop)
import Data.Maybe (Maybe)
import Halogen.HTML (ComponentHTML)
import Halogen.Query (ForkId)
import Inter.Ui.Router.Menu.Type.Action (Action)
import Inter.Ui.Router.Menu.Type.Slots (Slots)
import Inter.Ui.Type.ControlledState as Base
import Inter.Ui.Type.Remote (Remote)
import Inter.Ui.Type.SearchScope (SearchScope)
import Inter.Ui.UiM (UiM)

type AuthorFilterValue =
  { id :: AuthorId
  , name :: Author.Name
  , ofBook :: Boolean
  }

type ControlledState = Base.ControlledState
  { query :: String
  , withAuthorFilter :: Maybe AuthorFilterValue
  , scope :: SearchScope
  }

type SearchItem =
  { html :: ComponentHTML Action Slots UiM
  , id :: Maybe ArticleId
  }

type SearchFetchKey =
  { query :: String
  , authorFilter :: Maybe { id :: AuthorId, ofBook :: Boolean }
  , scope :: SearchScope
  }

type SearchContext = { filter :: Maybe ArticleFilter, expectation :: Expectation }

data PaginationState
  = NotSearchedYet
  | FetchingFirstPage
  | Displaying { context :: SearchContext, hasNextPage :: Boolean }
  | FetchingNextPage { context :: SearchContext }

type State =
  { results :: Remote (Array (Array SearchItem))
  , currentPageIndex :: Int
  , pagination :: PaginationState
  , controlled :: ControlledState
  , forkId :: Maybe ForkId
  , suggestionsForkId :: Maybe ForkId
  , lastFetchedKey :: Maybe SearchFetchKey
  , authorFilter :: Maybe AuthorFilterValue
  , scope :: SearchScope
  , authorSuggestions :: Array AuthorFilterValue
  }

controlled' = π :: Π "controlled"

_controlled :: ∀ a r. Lens' { controlled :: a | r } a
_controlled = prop controlled'

results' = π :: Π "results"

_results :: ∀ a r. Lens' { results :: a | r } a
_results = prop results'

forkId' = π :: Π "forkId"

_forkId :: ∀ a r. Lens' { forkId :: a | r } a
_forkId = prop forkId'

suggestionsForkId' = π :: Π "suggestionsForkId"

_suggestionsForkId :: ∀ a r. Lens' { suggestionsForkId :: a | r } a
_suggestionsForkId = prop suggestionsForkId'

lastFetchedKey' = π :: Π "lastFetchedKey"

_lastFetchedKey :: ∀ a r. Lens' { lastFetchedKey :: a | r } a
_lastFetchedKey = prop lastFetchedKey'

query' = π :: Π "query"

_query :: ∀ a r. Lens' { query :: a | r } a
_query = prop query'

pagination' = π :: Π "pagination"

_pagination :: ∀ a r. Lens' { pagination :: a | r } a
_pagination = prop pagination'

authorFilter' = π :: Π "authorFilter"

_authorFilter :: ∀ a r. Lens' { authorFilter :: a | r } a
_authorFilter = prop authorFilter'

scope' = π :: Π "scope"

_scope :: ∀ a r. Lens' { scope :: a | r } a
_scope = prop scope'

authorSuggestions' = π :: Π "authorSuggestions"

_authorSuggestions :: ∀ a r. Lens' { authorSuggestions :: a | r } a
_authorSuggestions = prop authorSuggestions'

currentPageIndex' = π :: Π "currentPageIndex"

_currentPageIndex :: ∀ a r. Lens' { currentPageIndex :: a | r } a
_currentPageIndex = prop currentPageIndex'

withAuthorFilter' = π :: Π "withAuthorFilter"

_withAuthorFilter :: ∀ a r. Lens' { withAuthorFilter :: a | r } a
_withAuthorFilter = prop withAuthorFilter'
