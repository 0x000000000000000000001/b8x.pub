module Inter.Ui.Router.HandleAction.HandleMenuOutput.Opened (handleMenuOutputOpened) where

import Proem

import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author
import Core.Mod.MagazineIssue.Slug.Slug (Slug)
import Data.Maybe (Maybe(..))
import Inter.Ui.Router.HandleAction.NavigateToCurrentRouteWithMenuOpened (navigateToCurrentRouteWithMenuOpened)
import Inter.Ui.Router.Menu.Type.Output (WithSearchOpen(..))
import Inter.Ui.Router.Type (RouteM)
import Inter.Ui.Type.SearchScope (SearchScope(..))

handleMenuOutputOpened
  :: { search :: WithSearchOpen
     , authorFilter :: Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
     , scope :: SearchScope
     , magazineIssueOpen :: Maybe Slug
     }
  -> RouteM Ɩ
handleMenuOutputOpened { search: withSearchOpen, authorFilter, scope, magazineIssueOpen } = do
  let
    query = case withSearchOpen of
      YesWithQuery q -> Just q
      No -> Nothing

    activeAuthorFilter = case withSearchOpen of
      YesWithQuery _ -> authorFilter
      No -> Nothing

    activeScope = case withSearchOpen of
      YesWithQuery _ -> scope
      No -> ScopeAll

  navigateToCurrentRouteWithMenuOpened query activeAuthorFilter activeScope magazineIssueOpen
