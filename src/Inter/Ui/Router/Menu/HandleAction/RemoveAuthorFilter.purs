module Inter.Ui.Router.Menu.HandleAction.RemoveAuthorFilter where

import Proem

import Data.Lens ((.~))
import Data.Maybe (Maybe(..))
import Halogen (modify_, raise)
import Inter.Ui.Router.Menu.HandleAction.FetchSearchResults (fetchSearchResults)
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.Output (Output(..))
import Inter.Ui.Router.Menu.Type.State.Search (_authorFilter, _authorSuggestions)
import Inter.Ui.Router.Menu.Type.State.State (_search)

handleActionRemoveAuthorFilter :: MenuM Ɩ
handleActionRemoveAuthorFilter = do
  modify_ (_search ◁ _authorSuggestions .~ [])
  modify_ (_search ◁ _authorFilter .~ Nothing)
  fetchSearchResults
  raise AuthorFilterRemoved
