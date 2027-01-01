module Inter.Ui.Page.Article.Content.Paywall.Style
  ( fullModuleName
  , staticClass
  , staticStyle
  , paywall_
  ) where

import Proem hiding (div)

import CSS (CSS, alignItems, backgroundColor, border, borderRadius, color, column, display, flex, flexDirection, fontFamily, fontSize, hover, justifyContent, marginBottom, marginTop, padding, px, rem, solid, width)
import CSS.Common (center)
import CSS.Cursor (cursor, pointer)
import CSS.Font (serif)
import CSS.String (fromString)
import Color as Color
import Data.NonEmpty ((:|))
import Halogen.HTML (HTML, div)
import Util.Style.Base (raw)
import Util.Style.Classname (class_, generateStaticClass)
import Util.Style.MediaQuery (onMobileLte)
import Util.Style.Selector ((.?), (:&), (¨?))
import Util.Style.Typography (textAlignCenter)

fullModuleName :: String
fullModuleName = "Inter.Ui.Page.Article.Content.Paywall.Style"

staticClass :: String
staticClass = generateStaticClass fullModuleName

staticStyle :: CSS
staticStyle = do
  staticClass .? do
    width (fromString "100%")
    raw "max-width" "45rem"
    raw "margin" "0 auto"
    raw "position" "relative"
    marginBottom (rem 2.5)

    ".paywall-blur" ¨? do
      raw "user-select" "none"
      raw "pointer-events" "none"
      raw "filter" "blur(5.5px)"
      raw "mask-image" "linear-gradient(to bottom, rgba(0, 0, 0, 0.85) 0%, rgba(0, 0, 0, 0.35) 55%, rgba(0, 0, 0, 0) 100%)"
      raw "font-size" "145%"
      raw "line-height" "1.8"
      raw "letter-spacing" "0.01rem"
      color (Color.rgba 51 51 51 0.85)
      raw "overflow" "hidden"
      raw "max-height" "11rem"

      onMobileLte do
        raw "font-size" "115%"
        raw "line-height" "1.6"
        raw "max-height" "9rem"

    ".paywall-card" ¨? do
      raw "position" "relative"
      raw "z-index" "2"
      marginTop (rem (-5.5))
      padding (rem 2.5) (rem 2.25) (rem 2.5) (rem 2.25)
      backgroundColor Color.white
      borderRadius (rem 1.0) (rem 1.0) (rem 1.0) (rem 1.0)
      border solid (px 1.0) (Color.rgba 220 20 60 0.14)
      raw "border-top" "4px solid hsl(353.9, 81.7%, 47.3%)"
      raw "box-shadow" "0 14px 38px rgba(0, 0, 0, 0.08)"
      display flex
      flexDirection column
      alignItems center
      textAlignCenter

      onMobileLte do
        marginTop (rem (-4.2))
        padding (rem 1.75) (rem 1.25) (rem 1.75) (rem 1.25)

    ".paywall-eyebrow" ¨? do
      raw "text-transform" "uppercase"
      raw "letter-spacing" "0.09em"
      raw "font-weight" "700"
      fontSize (rem 0.8)
      color (Color.rgba 220 20 60 1.0)
      marginBottom (rem 0.75)

    ".paywall-title" ¨? do
      fontFamily [ "Georgia" ] (serif :| [])
      fontSize (rem 1.65)
      raw "line-height" "1.3"
      raw "font-weight" "700"
      color (Color.rgba 20 20 20 1.0)
      marginTop (px 0.0)
      marginBottom (rem 1.0)

      onMobileLte do
        fontSize (rem 1.35)

    ".paywall-status" ¨? do
      fontSize (rem 0.95)
      raw "line-height" "1.5"
      color (Color.rgba 160 25 45 1.0)
      backgroundColor (Color.rgba 220 20 60 0.06)
      borderRadius (rem 0.5) (rem 0.5) (rem 0.5) (rem 0.5)
      padding (rem 0.65) (rem 1.0) (rem 0.65) (rem 1.0)
      raw "max-width" "36rem"
      marginTop (px 0.0)
      marginBottom (rem 1.15)

    ".paywall-copy" ¨? do
      fontSize (rem 1.05)
      raw "line-height" "1.65"
      color (Color.rgba 75 75 75 1.0)
      raw "max-width" "36rem"
      marginTop (px 0.0)
      marginBottom (rem 1.75)

      onMobileLte do
        fontSize (rem 0.98)

    ".paywall-signature" ¨? do
      raw "display" "block"
      marginTop (rem 0.85)
      raw "font-style" "italic"
      color (Color.rgba 110 110 110 1.0)

    ".paywall-actions" ¨? do
      display flex
      raw "flex-direction" "row"
      raw "flex-wrap" "wrap"
      justifyContent center
      alignItems center
      raw "gap" "0.9rem"
      width (fromString "100%")

    ".paywall-btn-primary" ¨? do
      raw "display" "inline-flex"
      alignItems center
      justifyContent center
      padding (rem 0.85) (rem 1.6) (rem 0.85) (rem 1.6)
      backgroundColor (Color.rgba 220 20 60 1.0)
      color Color.white
      raw "font-weight" "600"
      fontSize (rem 1.0)
      borderRadius (rem 2.0) (rem 2.0) (rem 2.0) (rem 2.0)
      raw "text-decoration" "none"
      border solid (px 1.0) (Color.rgba 220 20 60 1.0)
      cursor pointer
      raw "transition" "background-color 0.2s ease, transform 0.15s ease"

      hover :& do
        backgroundColor (Color.rgba 180 0 0 1.0)
        color Color.white
        raw "transform" "translateY(-1px)"

    ".paywall-btn-secondary" ¨? do
      raw "display" "inline-flex"
      alignItems center
      justifyContent center
      padding (rem 0.85) (rem 1.5) (rem 0.85) (rem 1.5)
      backgroundColor Color.white
      color (Color.rgba 40 40 40 1.0)
      raw "font-weight" "600"
      fontSize (rem 1.0)
      borderRadius (rem 2.0) (rem 2.0) (rem 2.0) (rem 2.0)
      border solid (px 1.0) (Color.rgba 0 0 0 0.2)
      cursor pointer
      raw "transition" "border-color 0.2s ease, color 0.2s ease, background-color 0.2s ease"

      hover :& do
        border solid (px 1.0) (Color.rgba 220 20 60 0.7)
        color (Color.rgba 220 20 60 1.0)
        backgroundColor (Color.rgba 253 249 247 1.0)

paywall_ :: ∀ w i. Array (HTML w i) -> HTML w i
paywall_ = div [ class_ staticClass ]
