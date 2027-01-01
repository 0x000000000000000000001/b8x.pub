module Inter.Ui.Router.Menu.Core.Search.AuthorSuggestions.Style
  ( fullModuleName
  , staticClass
  , staticStyle
  , authorSuggestions_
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
fullModuleName = "Inter.Ui.Router.Menu.Core.Search.AuthorSuggestions.Style"

staticClass :: String
staticClass = generateStaticClass fullModuleName

staticStyle :: CSS.CSS
staticStyle = do
  staticClass .? do
    CSS.display CSS.flex
    raw_ "flex-direction" "row"
    raw_ "flex-wrap" "wrap"
    raw_ "align-items" "center"
    raw_ "gap" "0.45rem"
    raw_ "width" "100%"
    CSS.marginBottom (CSS.rem 1.25)
    CSS.padding (CSS.rem 0.65) (CSS.rem 0.85) (CSS.rem 0.65) (CSS.rem 0.85)
    CSS.backgroundColor (Color.rgba 255 255 255 0.55)
    CSS.border CSS.solid (CSS.px 1.0) (Color.rgba 0 50 150 0.12)
    CSS.borderRadius (CSS.rem 0.45) (CSS.rem 0.45) (CSS.rem 0.45) (CSS.rem 0.45)

    onTabletLte do
      CSS.marginBottom (CSS.rem 0.9)
      CSS.padding (CSS.rem 0.5) (CSS.rem 0.65) (CSS.rem 0.5) (CSS.rem 0.65)

    ".suggestions-label" ¨? do
      CSS.fontSize (CSS.rem 0.78)
      raw_ "font-weight" "600"
      CSS.color (Color.rgba 70 70 70 0.85)
      CSS.marginRight (CSS.rem 0.25)

    ".author-suggestion-pill" ¨? do
      raw_ "display" "inline-flex"
      CSS.alignItems center
      raw_ "gap" "0.25rem"
      CSS.padding (CSS.rem 0.3) (CSS.rem 0.7) (CSS.rem 0.3) (CSS.rem 0.7)
      CSS.backgroundColor (Color.rgba 230 240 255 0.9)
      CSS.color (Color.rgba 0 50 150 1.0)
      CSS.border CSS.solid (CSS.px 1.0) (Color.rgba 0 50 150 0.18)
      CSS.borderRadius (CSS.rem 0.35) (CSS.rem 0.35) (CSS.rem 0.35) (CSS.rem 0.35)
      CSS.fontSize (CSS.rem 0.8)
      raw_ "line-height" "1.25"
      cursor pointer
      raw_ "transition" "background-color 0.15s ease, border-color 0.15s ease, transform 0.12s ease"

      CSS.hover :& do
        CSS.backgroundColor (Color.rgba 210 228 255 1.0)
        CSS.border CSS.solid (CSS.px 1.0) (Color.rgba 0 50 150 0.45)
        raw_ "transform" "translateY(-1px)"

    ".author-suggestion-kind" ¨? do
      CSS.opacity 0.8

authorSuggestions_ :: ∀ w i. Array (HTML w i) -> HTML w i
authorSuggestions_ = div [ class_ staticClass ]
