module Inter.Ui.Router.Menu.Menu where

import Proem hiding (top, div)

import Data.Maybe (Maybe(..), isJust)
import Halogen (ComponentHTML)
import Inter.Ui.Capability.Navigate.Navigate (Route(..))
import Inter.Ui.Router.Menu.Component as Component
import Inter.Ui.Router.Menu.Type.State.ActivePanel (ActivePanel(..))
import Inter.Ui.Router.Type (Action(..))
import Inter.Ui.Router.Type as Router
import Inter.Ui.Type.ControlledProp (ControlledProp(..))
import Inter.Ui.Type.SearchScope (SearchScope(..), toOptionalUrlScope)
import Inter.Ui.UiM (UiM)

menu
  :: Router.State
  -> ComponentHTML Router.Action Router.Slots UiM
menu { route, isUrlLoaded } =
  let
    mMenu = case route of
      Just (Home { menu: m }) -> Just m
      Just (Theme _ { menu: m }) -> Just m
      Just (Article _ { menu: m }) -> Just m
      Just (Donate { menu: m }) -> Just m
      Just (About { menu: m }) -> Just m
      Just (Legal { menu: m }) -> Just m
      Just (Newsletter { menu: m }) -> Just m
      Just NotFound -> Nothing
      Nothing -> Nothing

    openWith = mMenu >>= _.search ▷ _.openWith
    withAuthorFilter = mMenu >>= _.search ▷ _.withAuthorFilter
    urlScope = (mMenu >>= _.search ▷ _.scope) >>= toOptionalUrlScope
    scope = urlScope ??⇒ ScopeAll
    magazineIssueOpen = mMenu >>= _.magazineIssueOpen
    isSearchParamActive = isJust openWith || isJust withAuthorFilter || isJust urlScope
  in
    Component.menu
      { open:
          let
            open = isSearchParamActive || isJust magazineIssueOpen
          in
            isUrlLoaded
              ? (Uncontrolled open)
              ↔ Controlled open
      , activePanel:
          let
            active =
              if isJust magazineIssueOpen then Magazines
              else if isSearchParamActive then Search
              else None
          in
            isUrlLoaded
              ? Uncontrolled active
              ↔ Controlled active
      , search:
          let
            rec =
              { query: openWith ??⇒ ""
              , withAuthorFilter
              , scope
              }
          in
            isUrlLoaded
              ? Uncontrolled rec
              ↔ Controlled rec
      , magazineIssueOpen:
          isUrlLoaded
            ? Uncontrolled magazineIssueOpen
            ↔ Controlled magazineIssueOpen
      }
      HandleMenuOutput
