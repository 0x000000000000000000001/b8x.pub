module Inter.Ui.Router.Menu.HandleAction.CloseSearch (closeSearch) where

import Proem

import Data.Foldable (for_)
import Data.Lens ((.~), (^.))
import Data.Maybe (Maybe(..))
import Halogen (gets, kill, modify_, raise)
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.Output (Output(..))
import Inter.Ui.Router.Menu.Type.State.ActivePanel (ActivePanel(..))
import Inter.Ui.Router.Menu.Type.State.Search (_suggestionsForkId)
import Inter.Ui.Router.Menu.Type.State.State (_activePanel, _search)
import Inter.Ui.Type.ControlledState (_Controlled, _Uncontrolled, shouldUseControlledPrism)
import Inter.Ui.Type.IntentOrigin (IntentOrigin(..))

closeSearch :: IntentOrigin -> MenuM Ɩ
closeSearch intent = do
  useControlledPrism <- shouldUseControlledPrism intent _activePanel

  mSugFork <- gets (_ ^. _search ◁ _suggestionsForkId)
  for_ mSugFork kill
  modify_ (_search ◁ _suggestionsForkId .~ Nothing)

  modify_ (_activePanel ◁ (useControlledPrism ? _Controlled ↔ _Uncontrolled) .~ None)

  when (intent == Internal) $ raise SearchClosed
