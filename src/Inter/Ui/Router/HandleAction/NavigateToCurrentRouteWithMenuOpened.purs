module Inter.Ui.Router.HandleAction.NavigateToCurrentRouteWithMenuOpened (navigateToCurrentRouteWithMenuOpened) where

import Proem

import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author
import Core.Mod.MagazineIssue.Slug.Slug (Slug)
import Data.Maybe (Maybe(..))
import Halogen (gets)
import Inter.Ui.Capability.Navigate.Navigate (Route(..))
import Inter.Ui.Capability.Navigate.Trans (navigate)
import Inter.Ui.Router.Type (RouteM)
import Inter.Ui.Type.SearchScope (SearchScope, toOptionalUrlScope)

navigateToCurrentRouteWithMenuOpened
  :: Maybe String
  -> Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
  -> SearchScope
  -> Maybe Slug
  -> RouteM Ɩ
navigateToCurrentRouteWithMenuOpened query authorFilter scope magazineIssueOpen = do
  let
    openWith = case query of
      Just "" -> Nothing
      other -> other

    urlScope = toOptionalUrlScope scope

    updateSearch searchParams =
      searchParams { openWith = openWith, withAuthorFilter = authorFilter, scope = urlScope }

  route <- gets _.route
  case route of
    Just (Home r) -> navigate (Home r { menu { search = updateSearch r.menu.search, magazineIssueOpen = magazineIssueOpen } })
    Just (Theme slugTheme r) -> navigate (Theme slugTheme r { menu { search = updateSearch r.menu.search, magazineIssueOpen = magazineIssueOpen } })
    Just (Article slugArt r) -> navigate (Article slugArt r { menu { search = updateSearch r.menu.search, magazineIssueOpen = magazineIssueOpen } })
    Just (Donate r) -> navigate (Donate r { menu { search = updateSearch r.menu.search, magazineIssueOpen = magazineIssueOpen } })
    Just (About r) -> navigate (About r { menu { search = updateSearch r.menu.search, magazineIssueOpen = magazineIssueOpen } })
    Just (Legal r) -> navigate (Legal r { menu { search = updateSearch r.menu.search, magazineIssueOpen = magazineIssueOpen } })
    Just (Newsletter r) -> navigate (Newsletter r { menu { search = updateSearch r.menu.search, magazineIssueOpen = magazineIssueOpen } })
    Just NotFound -> ηι
    Nothing -> ηι
