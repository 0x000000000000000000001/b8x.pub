module Inter.Ui.Router.Footer.Footer
  (footer
  ) where

import Proem hiding (div)

import CSS (inline)
import Data.Maybe (Maybe(..))
import Halogen (ComponentHTML)
import Halogen.HTML (a, text, div)
import Halogen.HTML.Core (ClassName(..))
import Halogen.HTML.Properties (classes, href, target)
import Inter.Ui.Capability.Navigate.Navigate (Route(..))
import Inter.Ui.Mod.Link.Component (link_)
import Inter.Ui.Router.Footer.Style.Style as Style
import Inter.Ui.Router.Type (Action(..), Slots)
import Inter.Ui.UiM (UiM)
import Util.Html.Clean.Render.Render (SanitizedHtmlString(..), render)

footer :: ComponentHTML Action Slots UiM
footer =
  Style.footer_
    [ div [ classes [ ClassName "footer-row" ] ]
        [ link_ @"link"
            { route: Just (About { consumeMagicLoginToken: Nothing, menu: { search: { openWith: Nothing, withAuthorFilter: Nothing, scope: Nothing }, magazineIssueOpen: Nothing } })
            , classes: Just [ "footer-link" ]
            , display: inline
            , children: [ text "Qui nous sommes" ]
            }
            HandleLinkOutput "about"
        , link_ @"link"
            { route: Just (Legal { consumeMagicLoginToken: Nothing, menu: { search: { openWith: Nothing, withAuthorFilter: Nothing, scope: Nothing }, magazineIssueOpen: Nothing } })
            , classes: Just [ "footer-link" ]
            , display: inline
            , children: [ text "Mentions légales" ]
            }
            HandleLinkOutput "legal"
        ]
    , div [ classes [ ClassName "footer-row" ] ]
        [ a [ href "https://www.instagram.com/magazinebooks/", target "_blank" ] [ render (SanitizedHtmlString instagramSvg) ]
        , a [ href "https://www.facebook.com/MagazineBooks", target "_blank" ] [ render (SanitizedHtmlString facebookSvg) ]
        , a [ href "https://x.com/Booksmag", target "_blank" ] [ render (SanitizedHtmlString xSvg) ]
        , a [ href "https://fr.linkedin.com/company/sas-books", target "_blank" ] [ render (SanitizedHtmlString linkedinSvg) ]
        ]
    ]

instagramSvg :: String
instagramSvg =
  """<svg viewBox="0 0 24 24" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><path fill-rule="evenodd" clip-rule="evenodd" d="M7.8 2h8.4C19.4 2 22 4.6 22 7.8v8.4a5.8 5.8 0 0 1-5.8 5.8H7.8C4.6 22 2 19.4 2 16.2V7.8A5.8 5.8 0 0 1 7.8 2zm-.2 2A3.6 3.6 0 0 0 4 7.6v8.8C4 18.39 5.61 20 7.6 20h8.8a3.6 3.6 0 0 0 3.6-3.6V7.6C20 5.61 18.39 4 16.4 4H7.6zm9.65 1.5a1.25 1.25 0 0 1 1.25 1.25A1.25 1.25 0 0 1 17.25 8 1.25 1.25 0 0 1 16 6.75a1.25 1.25 0 0 1 1.25-1.25zM12 7a5 5 0 0 1 5 5 5 5 0 0 1-5 5 5 5 0 0 1-5-5 5 5 0 0 1 5-5zm0 2a3 3 0 0 0-3 3 3 3 0 0 0 3 3 3 3 0 0 0 3-3 3 3 0 0 0-3-3z"/></svg>"""

facebookSvg :: String
facebookSvg =
  """<svg viewBox="0 0 24 24" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><path d="M22 12c0-5.52-4.48-10-10-10S2 6.48 2 12c0 4.84 3.44 8.87 8 9.8V15H8v-3h2V9.5C10 7.57 11.57 6 13.5 6H16v3h-2c-.55 0-1 .45-1 1v2h3v3h-3v6.95c5.05-.5 9-4.76 9-9.95z"/></svg>"""

xSvg :: String
xSvg =
  """<svg viewBox="0 0 24 24" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><path d="M18.244 2.25h3.308l-7.227 8.26 8.502 11.24H16.17l-5.214-6.817L4.99 21.75H1.68l7.73-8.835L1.254 2.25H8.08l4.713 6.231zm-1.161 17.52h1.833L7.084 4.126H5.117z"/></svg>"""

linkedinSvg :: String
linkedinSvg =
  """<svg viewBox="0 0 24 24" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><path d="M20.447 20.452h-3.554v-5.569c0-1.328-.027-3.037-1.852-3.037-1.853 0-2.136 1.445-2.136 2.939v5.667H9.351V9h3.414v1.561h.046c.477-.9 1.637-1.85 3.37-1.85 3.601 0 4.267 2.37 4.267 5.455v6.286zM5.337 7.433c-1.144 0-2.063-.926-2.063-2.065 0-1.138.92-2.063 2.063-2.063 1.14 0 2.064.925 2.064 2.063 0 1.139-.925 2.065-2.064 2.065zm1.782 13.019H3.555V9h3.564v11.452zM22.225 0H1.771C.792 0 0 .774 0 1.729v20.542C0 23.227.792 24 1.771 24h20.451C23.2 24 24 23.227 24 22.271V1.729C24 .774 23.2 0 22.222 0h.003z"/></svg>"""
