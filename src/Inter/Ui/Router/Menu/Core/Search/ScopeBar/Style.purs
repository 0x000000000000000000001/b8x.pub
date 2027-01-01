module Inter.Ui.Router.Menu.Core.Search.ScopeBar.Style
  ( fullModuleName
  , staticClass
  , staticStyle
  , scopeBar_
  ) where

import Proem hiding (div)

import CSS as CSS
import CSS.Common (center)
import CSS.Cursor (cursor, pointer)
import Color as Color
import Halogen.HTML (HTML, div)
import Util.Style.Base (raw_)
import Util.Style.Classname (class_, generateStaticClass)
import Util.Style.MediaQuery (onTabletLte)
import Util.Style.Selector ((.?), (:&), (¨?))

fullModuleName :: String
fullModuleName = "Inter.Ui.Router.Menu.Core.Search.ScopeBar.Style"

staticClass :: String
staticClass = generateStaticClass fullModuleName

staticStyle :: CSS.CSS
staticStyle = do
  staticClass .? do
    CSS.display CSS.flex
    raw_ "flex-direction" "row"
    raw_ "flex-wrap" "nowrap"
    raw_ "align-items" "center"
    raw_ "gap" "0.45rem"
    raw_ "width" "100%"
    raw_ "flex-shrink" "0"
    raw_ "overflow-x" "auto"
    raw_ "scrollbar-width" "none"
    raw_ "-ms-overflow-style" "none"
    CSS.marginBottom (CSS.rem 1.25)
    raw_ "padding-bottom" "0.15rem"

    onTabletLte do
      CSS.marginBottom (CSS.rem 0.75)
      raw_ "gap" "0.35rem"

    ".scope-pill" ¨? do
      raw_ "display" "inline-flex"
      CSS.alignItems center
      CSS.justifyContent center
      raw_ "flex-shrink" "0"
      raw_ "white-space" "nowrap"
      CSS.padding (CSS.rem 0.35) (CSS.rem 0.8) (CSS.rem 0.35) (CSS.rem 0.8)
      CSS.fontSize (CSS.rem 0.82)
      raw_ "font-weight" "500"
      raw_ "line-height" "1.2"
      CSS.borderRadius (CSS.rem 999.0) (CSS.rem 999.0) (CSS.rem 999.0) (CSS.rem 999.0)
      CSS.border CSS.solid (CSS.px 1.0) (Color.rgba 0 0 0 0.14)
      CSS.backgroundColor (Color.rgba 255 255 255 0.65)
      CSS.color (Color.rgba 45 45 45 0.9)
      cursor pointer
      raw_ "transition" "background-color 0.15s ease, border-color 0.15s ease, color 0.15s ease"

      onTabletLte do
        CSS.fontSize (CSS.rem 0.76)
        CSS.padding (CSS.rem 0.3) (CSS.rem 0.68) (CSS.rem 0.3) (CSS.rem 0.68)

      CSS.hover :& do
        CSS.backgroundColor (Color.rgba 255 255 255 0.95)
        CSS.border CSS.solid (CSS.px 1.0) (Color.rgba 0 50 150 0.45)
        CSS.color (Color.rgba 0 50 150 1.0)

    ".scope-pill.active" ¨? do
      CSS.backgroundColor (Color.rgba 0 50 150 1.0)
      CSS.border CSS.solid (CSS.px 1.0) (Color.rgba 0 50 150 1.0)
      CSS.color Color.white
      raw_ "font-weight" "600"

      CSS.hover :& do
        CSS.backgroundColor (Color.rgba 0 40 125 1.0)
        CSS.border CSS.solid (CSS.px 1.0) (Color.rgba 0 40 125 1.0)
        CSS.color Color.white

scopeBar_ :: ∀ w i. Array (HTML w i) -> HTML w i
scopeBar_ = div [ class_ staticClass ]
