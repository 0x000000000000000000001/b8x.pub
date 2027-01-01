module Inter.Ui.Router.Menu.HandleAction.OpenSearch (openSearch) where

import Proem

import Data.Lens ((.~), (^.))
import Data.Maybe (Maybe(..))
import Effect.Aff (Milliseconds(..), delay)
import Halogen (fork, gets, modify_, raise, tell)
import Inter.Ui.Mod.Input.Type.Query as InputQuery
import Inter.Ui.Router.Menu.HandleAction.FetchSearchResults (fetchSearchResults)
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.Output (Output(..))
import Inter.Ui.Router.Menu.Type.State.ActivePanel (ActivePanel(..))
import Inter.Ui.Router.Menu.Type.State.Search (_authorFilter, _controlled, _query, _scope)
import Inter.Ui.Router.Menu.Type.State.State (_activePanel, _search)
import Inter.Ui.Type.ControlledState (ControlledState(..), _Controlled, _Uncontrolled, shouldUseControlledPrism)
import Inter.Ui.Type.IntentOrigin (IntentOrigin(..))

openSearch :: IntentOrigin -> Maybe String -> MenuM Ɩ
openSearch intent mNewQuery = do
  prevPanel <- gets _.activePanel
  let
    wasAlreadySearch = case prevPanel of
      Controlled Search -> true
      Uncontrolled Search -> true
      _ -> false

  usePanelControlledPrism <- shouldUseControlledPrism intent _activePanel
  useSearchControlledPrism <- shouldUseControlledPrism intent (_search ◁ _controlled)

  modify_ (_activePanel ◁ (usePanelControlledPrism ? _Controlled ↔ _Uncontrolled) .~ Search)

  case mNewQuery of
    Just newQuery ->
      modify_ (_search ◁ _controlled ◁ (useSearchControlledPrism ? _Controlled ↔ _Uncontrolled) ◁ _query .~ newQuery)
    _ -> ηι

  controlledState <- gets (_ ^. _search ◁ _controlled)
  authorFilter <- gets (_ ^. _search ◁ _authorFilter)
  scope <- gets (_ ^. _search ◁ _scope)
  let
    query = case controlledState of
      Controlled c -> c.query
      Uncontrolled c -> c.query

  when (intent == Internal && not wasAlreadySearch) $ raise $ SearchOpened { query, authorFilter, scope }

  -- Wait a tiny bit for the Menu to become visible before focusing the input.
  -- Skip re-focusing if Search is already open to avoid redundant DOM focus loops.
  unless wasAlreadySearch do
    _ <- fork $ do
      ʌ' $ delay (Milliseconds 50.0)
      tell (π @"searchInput") ι InputQuery.Focus
    ηι

  fetchSearchResults
