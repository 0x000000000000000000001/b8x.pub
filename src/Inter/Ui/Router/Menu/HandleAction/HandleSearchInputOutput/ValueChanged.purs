module Inter.Ui.Router.Menu.HandleAction.HandleSearchInputOutput.ValueChanged (handleSearchInputValueChanged) where

import Proem

import Data.Lens ((.~), (^.))
import Halogen (gets, modify_, raise)
import Inter.Ui.Router.Menu.HandleAction.FetchSearchResults (fetchSearchResults)
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.Output (Output(..))
import Inter.Ui.Router.Menu.Type.State.Search (_authorFilter, _controlled, _query, _scope)
import Inter.Ui.Router.Menu.Type.State.State (_search)
import Inter.Ui.Type.ControlledState (_Uncontrolled)

handleSearchInputValueChanged :: String -> MenuM Ɩ
handleSearchInputValueChanged value = do
  modify_ (_search ◁ _controlled ◁ _Uncontrolled ◁ _query .~ value)

  authorFilter <- gets (_ ^. _search ◁ _authorFilter)
  scope <- gets (_ ^. _search ◁ _scope)
  raise (OpenSearchQueryChanged { query: value, authorFilter, scope })

  fetchSearchResults
