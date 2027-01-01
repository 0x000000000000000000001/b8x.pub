module Inter.Ui.Router.HandleAction.HandleMenuOutput.OpenSearchQueryChanged (handleMenuOutputOpenSearchQueryChanged) where

import Proem

import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author
import Data.Maybe (Maybe(..))
import Inter.Ui.Router.HandleAction.NavigateToCurrentRouteWithMenuSearchOpen (navigateToCurrentRouteWithMenuSearchOpen)
import Inter.Ui.Router.Type (RouteM)
import Inter.Ui.Type.SearchScope (SearchScope)

handleMenuOutputOpenSearchQueryChanged
  :: { query :: String, authorFilter :: Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }, scope :: SearchScope }
  -> RouteM Ɩ
handleMenuOutputOpenSearchQueryChanged { query, authorFilter, scope } =
  navigateToCurrentRouteWithMenuSearchOpen (Just query) authorFilter scope
