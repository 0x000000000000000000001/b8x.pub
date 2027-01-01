module Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Style.Style where

import Proem hiding (div)

import CSS (CSS, column, flexDirection)
import DOM.HTML.Indexed (HTMLdiv, HTMLspan)
import Halogen.HTML (HTML, IProp, div, span)
import Util.Style.Base (raw_)
import Util.Style.Classname (class_, generateStaticClass, refineClass')
import Util.Style.Color (colorRed)
import Util.Style.Layout (displayFlex)
import Util.Style.MediaQuery (onTabletLte)
import Util.Style.Selector ((.?))
import Util.Style.Typography (fontSizeRem)

fullModuleName :: String
fullModuleName = "Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Style.Style"

staticClass :: String
staticClass = generateStaticClass fullModuleName

readMoreStaticClass :: String
readMoreStaticClass = refineClass' staticClass "read-more"

readMoreArrowStaticClass :: String
readMoreArrowStaticClass = refineClass' staticClass "read-more-arrow"

staticStyle :: CSS
staticStyle = do
  staticClass .? do
    displayFlex
    flexDirection column
    raw_ "flex" "1"
    raw_ "min-width" "0"

    onTabletLte do
      raw_ "display" "contents"

  readMoreStaticClass .? do
    raw_ "display" "inline-flex"
    raw_ "align-items" "center"
    raw_ "gap" "0.28rem"
    raw_ "margin-top" "0.55rem"
    raw_ "font-family" "'Inter', -apple-system, BlinkMacSystemFont, sans-serif"
    raw_ "font-weight" "600"
    fontSizeRem 0.82
    colorRed
    raw_ "opacity" "0.85"
    raw_ "transition" "opacity 150ms ease"

    onTabletLte do
      raw_ "grid-column" "1 / -1"
      raw_ "margin-top" "0.25rem"

  readMoreArrowStaticClass .? do
    raw_ "display" "inline-block"
    raw_ "transition" "transform 150ms ease"

core :: ∀ w i. Array (IProp HTMLdiv i) -> Array (HTML w i) -> HTML w i
core props = div ([ class_ staticClass ] <> props)

core_ :: ∀ w i. Array (HTML w i) -> HTML w i
core_ = core []

readMore :: ∀ w i. Array (IProp HTMLdiv i) -> Array (HTML w i) -> HTML w i
readMore props = div ([ class_ readMoreStaticClass ] <> props)

readMore_ :: ∀ w i. Array (HTML w i) -> HTML w i
readMore_ = readMore []

readMoreArrow :: ∀ w i. Array (IProp HTMLspan i) -> Array (HTML w i) -> HTML w i
readMoreArrow props = span ([ class_ readMoreArrowStaticClass ] <> props)

readMoreArrow_ :: ∀ w i. Array (HTML w i) -> HTML w i
readMoreArrow_ = readMoreArrow []
