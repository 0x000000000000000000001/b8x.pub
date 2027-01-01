module Inter.Ui.Router.Menu.HandleAction.HandleSearchInputOutput.Focused (handleSearchInputFocused) where

import Proem

import Data.Maybe (Maybe(..))
import Halogen (gets)
import Inter.Ui.Router.Menu.HandleAction.OpenSearch (openSearch)
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.State.ActivePanel (ActivePanel(..))
import Inter.Ui.Type.ControlledState (ControlledState(..))
import Inter.Ui.Type.IntentOrigin (IntentOrigin(..))

handleSearchInputFocused :: MenuM Ɩ
handleSearchInputFocused = do
  activePanel <- gets _.activePanel
  let
    activePanel' = case activePanel of
      Controlled a -> a
      Uncontrolled a -> a
  unless (activePanel' == Search) do
    openSearch Internal Nothing
