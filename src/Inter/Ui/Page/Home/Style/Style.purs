module Inter.Ui.Page.Home.Style.Style
  ( fullModuleName
  , home
  , home_
  , staticClass
  , staticStyle
  ) where

import Proem hiding (div, top)

import CSS (flexDirection, column, flexStart, justifyContent)
import CSS as CSS
import DOM.HTML.Indexed (HTMLdiv)
import Halogen.HTML (HTML, Node, div)
import Util.Style.Classname (class_, generateStaticClass)
import Util.Style.Layout (alignItemsCenter, displayFlex, padding4, widthPct100)
import Util.Style.Selector ((.?))
import Util.Style.MediaQuery (onMobileLte)
import Util.Style.ContainerQuery (containerTypeInlineSize, containerName)

fullModuleName :: String
fullModuleName = "Inter.Ui.Page.Home.Style.Style"

staticClass :: String
staticClass = generateStaticClass fullModuleName

staticStyle :: CSS.CSS
staticStyle = do
  staticClass .? do
    widthPct100
    displayFlex
    flexDirection column
    alignItemsCenter
    justifyContent flexStart
    padding4 2.1 2.0 1.0 2.0

    onMobileLte do
      padding4 1.0 1.0 1.0 1.0

    ".home-main-col" .? do
      containerTypeInlineSize
      containerName "homeMainCol"

home :: ∀ w i. Node HTMLdiv w i
home props = div ([ class_ staticClass ] <> props)

home_ :: ∀ w i. Array (HTML w i) -> HTML w i
home_ = home []
