module Inter.Ui.Router.HandleAction.NavigateToCurrentRouteWithMenuSearchOpen (navigateToCurrentRouteWithMenuSearchOpen) where

import Proem

import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author
import Data.Maybe (Maybe(..))
import Halogen (gets)
import Inter.Ui.Capability.Navigate.Navigate (Route(..))
import Inter.Ui.Capability.Navigate.Trans (navigate)
import Inter.Ui.Router.Type (RouteM)
import Inter.Ui.Type.SearchScope (SearchScope, toOptionalUrlScope)

navigateToCurrentRouteWithMenuSearchOpen
  :: Maybe String
  -> Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
  -> SearchScope
  -> RouteM Ɩ
navigateToCurrentRouteWithMenuSearchOpen query authorFilter scope = do
  let
    openWith = case query of
      Just "" -> Nothing
      other -> other

    urlScope = toOptionalUrlScope scope

    updateSearch searchParams =
      searchParams { openWith = openWith, withAuthorFilter = authorFilter, scope = urlScope }

  route <- gets _.route
  case route of
    Just (Home r) -> navigate (Home r { menu { search = updateSearch r.menu.search } })
    Just (Theme slug r) -> navigate (Theme slug r { menu { search = updateSearch r.menu.search } })
    Just (Article slug r) -> navigate (Article slug r { menu { search = updateSearch r.menu.search } })
    Just (Donate r) -> navigate (Donate r { menu { search = updateSearch r.menu.search } })
    Just (About r) -> navigate (About r { menu { search = updateSearch r.menu.search } })
    Just (Legal r) -> navigate (Legal r { menu { search = updateSearch r.menu.search } })
    Just (Newsletter r) -> navigate (Newsletter r { menu { search = updateSearch r.menu.search } })
    Just NotFound -> ηι
    Nothing -> ηι
