module Inter.Ui.Router.Menu.Core.Search.ScopeBar.ScopeBar
  ( scopeBar
  ) where

import Proem hiding (div)

import Data.Maybe (isJust)
import Halogen (ComponentHTML)
import Halogen as H
import Halogen.HTML as HH
import Halogen.HTML.Core (ClassName(..))
import Halogen.HTML.Events (onClick)
import Halogen.HTML.Properties as HP
import Inter.Ui.Router.Menu.Core.Search.ScopeBar.Style (scopeBar_)
import Inter.Ui.Router.Menu.Type.Action (Action(..))
import Inter.Ui.Router.Menu.Type.Slots (Slots)
import Inter.Ui.Router.Menu.Type.State.ActivePanel (ActivePanel(..))
import Inter.Ui.Router.Menu.Type.State.State (State)
import Inter.Ui.Type.ControlledState (ControlledState(..))
import Inter.Ui.Type.SearchScope
  ( SearchScope
  , allSearchScopes
  , authorFilteredSearchScopes
  , searchScopeLabel
  )
import Inter.Ui.UiM (UiM)

scopeBar :: State -> Array (ComponentHTML Action Slots UiM)
scopeBar { activePanel, search: { scope: activeScope, authorFilter } } =
  let
    activePanel' = case activePanel of
      Controlled a -> a
      Uncontrolled a -> a
    isOpen = activePanel' == Search
    visibleScopes =
      if isJust authorFilter then authorFilteredSearchScopes
      else allSearchScopes

    renderPill :: SearchScope -> ComponentHTML Action Slots UiM
    renderPill sc =
      let
        isActive = sc == activeScope
        pillClasses =
          if isActive then [ ClassName "scope-pill", ClassName "active" ]
          else [ ClassName "scope-pill" ]
      in
        HH.button
          [ HP.type_ HP.ButtonButton
          , HP.classes pillClasses
          , HP.attr (H.AttrName "aria-pressed") (if isActive then "true" else "false")
          , onClick \_ -> SelectSearchScope sc
          ]
          [ HH.text (searchScopeLabel sc) ]
  in
    if not isOpen then []
    else [ scopeBar_ (map renderPill visibleScopes) ]
