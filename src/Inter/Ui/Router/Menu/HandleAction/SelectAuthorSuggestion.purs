module Inter.Ui.Router.Menu.HandleAction.SelectAuthorSuggestion (handleSelectAuthorSuggestion) where

import Proem

import Data.Lens ((.~))
import Data.Maybe (Maybe(..))
import Halogen (modify_, raise, tell)
import Inter.Ui.Mod.Input.Type.Query as InputQuery
import Inter.Ui.Router.Menu.HandleAction.FetchSearchResults (fetchSearchResults)
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.Output (Output(..))
import Inter.Ui.Router.Menu.Type.State.Search
  ( AuthorFilterValue
  , _authorFilter
  , _authorSuggestions
  , _controlled
  , _query
  , _scope
  )
import Inter.Ui.Router.Menu.Type.State.State (_search)
import Inter.Ui.Type.ControlledState (_Uncontrolled)
import Inter.Ui.Type.SearchScope (SearchScope(..))

handleSelectAuthorSuggestion :: AuthorFilterValue -> MenuM Ɩ
handleSelectAuthorSuggestion suggestion = do
  modify_ (_search ◁ _authorSuggestions .~ [])
  modify_ (_search ◁ _authorFilter .~ Just suggestion)
  modify_ (_search ◁ _scope .~ ScopeAll)
  modify_ (_search ◁ _controlled ◁ _Uncontrolled ◁ _query .~ "")
  modify_ (_search ◁ _controlled ◁ _Uncontrolled ◁ _scope .~ ScopeAll)

  tell (π @"searchInput") ι (InputQuery.SetValue "")
  tell (π @"searchInput") ι InputQuery.Focus

  raise (OpenSearchQueryChanged { query: "", authorFilter: Just suggestion, scope: ScopeAll })

  fetchSearchResults
