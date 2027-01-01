module Inter.Ui.Router.Menu.Type.Input where

import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author
import Core.Mod.MagazineIssue.Slug.Slug (Slug)
import Data.Maybe (Maybe)
import Halogen.Store.Connect (Connected)
import Inter.Ui.Router.Menu.Type.State.ActivePanel (ActivePanel)
import Inter.Ui.Store.Store as GlobalStore
import Inter.Ui.Type.ControlledProp (ControlledProp)
import Inter.Ui.Type.Device (Device)
import Inter.Ui.Type.SearchScope (SearchScope)

type Input =
  { open :: ControlledProp Boolean
  , activePanel :: ControlledProp ActivePanel
  , search ::
      ControlledProp
        { query :: String
        , withAuthorFilter :: Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
        , scope :: SearchScope
        }
  , magazineIssueOpen :: ControlledProp (Maybe Slug)
  }

type ConnectedInput = Connected { me :: Maybe GlobalStore.Me, device :: Device } Input
