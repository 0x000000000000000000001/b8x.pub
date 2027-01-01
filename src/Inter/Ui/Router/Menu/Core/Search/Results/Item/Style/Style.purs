module Inter.Ui.Router.Menu.Core.Search.Results.Item.Style.Style where

import Proem hiding (top, div)

import CSS (CSS, alignItems, background, flexShrink, flexStart, hover, position, relative, rgba)
import DOM.HTML.Indexed (HTMLdiv)
import Halogen.HTML (HTML, IProp, div)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Style.Style (readMoreArrowStaticClass, readMoreStaticClass)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Title.Style as TitleStyle
import Inter.Ui.Type.InstanceId (InstanceId)
import Util.Style.Classname (classes, generateStaticClass, inferInstanceClass)
import Util.Style.Color (colorRed)
import Util.Style.Transform (transformTranslateRem)
import Util.Style.Layout (displayFlex, marginBottom, overflowHidden, padding2, widthPct100)
import Util.Style.Effect (borderRadiusRem1, boxShadow, cursorPointer)
import Util.Style.MediaQuery (onTabletLte)
import Util.Style.Selector ((.?), (:&))
import Util.Style.Base (raw_)

fullModuleName :: String
fullModuleName = "Inter.Ui.Router.Menu.Core.Search.Results.Item.Style.Style"

staticClass :: String
staticClass = generateStaticClass fullModuleName

class' :: InstanceId -> String
class' = inferInstanceClass staticClass

staticStyle :: CSS
staticStyle = do
  staticClass .? do
    displayFlex
    alignItems flexStart
    padding2 1.0 1.2
    marginBottom 1.0
    cursorPointer
    background $ rgba 255 255 255 0.8
    borderRadiusRem1 0.6
    boxShadow 0.0 0.2 0.6 $ rgba 0 0 0 0.04
    position relative
    flexShrink 0.0
    overflowHidden
    widthPct100

    hover :& do
      background $ rgba 255 255 255 0.95
      boxShadow 0.0 0.4 1.2 $ rgba 0 0 0 0.08
      transformTranslateRem 0.0 (-0.1)

      TitleStyle.staticClass .? do
        colorRed
        raw_ "text-decoration" "underline"
        raw_ "text-underline-offset" "0.15em"

      readMoreStaticClass .? do
        raw_ "opacity" "1"

      readMoreArrowStaticClass .? do
        raw_ "transform" "translateX(0.22rem)"

    onTabletLte do
      raw_ "display" "grid !important"
      raw_ "grid-template-columns" "auto 1fr"
      raw_ "row-gap" "0.5rem"

item :: ∀ w i. InstanceId -> Array (IProp HTMLdiv i) -> Array (HTML w i) -> HTML w i
item id props = div ([ classes [ staticClass, class' id ] ] <> props)

item_ :: ∀ w i. InstanceId -> Array (HTML w i) -> HTML w i
item_ id = item id []
