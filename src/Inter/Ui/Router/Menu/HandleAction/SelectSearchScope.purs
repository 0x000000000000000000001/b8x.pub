module Inter.Ui.Router.Menu.HandleAction.SelectSearchScope (handleSelectSearchScope) where

import Proem

import Data.Lens ((.~), (^.))
import Data.Maybe (isJust)
import Data.String as String
import Halogen (gets, modify_, raise, tell)
import Inter.Ui.Mod.Input.Type.Query as InputQuery
import Inter.Ui.Router.Menu.HandleAction.FetchSearchResults (fetchSearchResults)
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.Output (Output(..))
import Inter.Ui.Router.Menu.Type.State.Search (_authorFilter, _authorSuggestions, _controlled, _scope)
import Inter.Ui.Router.Menu.Type.State.State (_search)
import Inter.Ui.Type.ControlledState (ControlledState(..), _Uncontrolled)
import Inter.Ui.Type.SearchScope (SearchScope(..))

handleSelectSearchScope :: SearchScope -> MenuM Ɩ
handleSelectSearchScope clickedScope = do
  currentScope <- gets (_ ^. _search ◁ _scope)
  controlledState <- gets (_ ^. _search ◁ _controlled)
  authorFilter <- gets (_ ^. _search ◁ _authorFilter)

  let
    nextScope =
      if currentScope == clickedScope then ScopeAll
      else clickedScope

    currentQuery = case controlledState of
      Controlled c -> c.query
      Uncontrolled c -> c.query

  modify_ (_search ◁ _scope .~ nextScope)
  modify_ (_search ◁ _controlled ◁ _Uncontrolled ◁ _scope .~ nextScope)

  tell (π @"searchInput") ι InputQuery.Focus

  raise (OpenSearchQueryChanged { query: currentQuery, authorFilter, scope: nextScope })

  if nextScope == ScopeAll || String.trim currentQuery /= "" || isJust authorFilter then
    fetchSearchResults
  else
    modify_ (_search ◁ _authorSuggestions .~ [])
