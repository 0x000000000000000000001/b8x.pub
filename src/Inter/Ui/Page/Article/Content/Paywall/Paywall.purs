module Inter.Ui.Page.Article.Content.Paywall.Paywall
  ( paywall
  ) where

import Proem

import Data.Maybe (Maybe(..))
import Halogen (ComponentHTML)
import Halogen as H
import Halogen.HTML as HH
import Halogen.HTML.Core (ClassName(..))
import Halogen.HTML.Events (onClick)
import Halogen.HTML.Properties as HP
import Inter.Ui.Capability.Navigate.Navigate (Route(..), routePath)
import Inter.Ui.Page.Article.Content.Paywall.Style (paywall_)
import Inter.Ui.Page.Article.Type (Action(..), MembershipContext, Slots)
import Inter.Ui.UiM (UiM)

helloAssoDonateUrl :: String
helloAssoDonateUrl = "https://www.helloasso.com/associations/les-amis-de-books/formulaires/2"

donateRoute :: Route
donateRoute = Donate
  { consumeMagicLoginToken: Nothing
  , menu:
      { magazineIssueOpen: Nothing
      , search:
          { openWith: Nothing
          , withAuthorFilter: Nothing
          , scope: Nothing
          }
      }
  }

-- | Decorative neutral placeholder prose shown under CSS blur/mask so the reader
-- | sees a classic press fade-out without ever exposing gated text in the DOM.
blurredPreviewPlaceholder :: Array String
blurredPreviewPlaceholder =
  [ "L'analyse se poursuit au fil des ouvrages recensés, confrontant les sources historiques, les récits de terrain et les grands débats contemporains qui éclairent l'actualité sous un angle inattendu."
  , "Dans la suite de ce dossier, la rédaction met en perspective ces thèses, leurs nuances et leurs prolongements dans la vie culturelle, politique et scientifique internationale."
  ]

paywall :: ∀ r. { membership :: MembershipContext | r } -> ComponentHTML Action Slots UiM
paywall state =
  paywall_
    [ HH.div
        [ HP.classes [ ClassName "paywall-blur" ]
        , HP.attr (H.AttrName "aria-hidden") "true"
        ]
        (blurredPreviewPlaceholder <#> \para -> HH.p_ [ HH.text para ])
    , HH.div
        [ HP.classes [ ClassName "paywall-card" ] ]
        ( [ HH.div
              [ HP.classes [ ClassName "paywall-eyebrow" ] ]
              [ HH.text "Suite réservée aux soutiens" ]
          , HH.h2
              [ HP.classes [ ClassName "paywall-title" ] ]
              [ HH.text "La suite de cet article est réservée aux soutiens de Books" ]
          ]
            <>
              ( if state.membership.isLoggedIn then
                  [ HH.p
                      [ HP.classes [ ClassName "paywall-status" ] ]
                      [ HH.text "Vous êtes connecté(e), mais aucun don actif (à partir de "
                      , HH.strong_ [ HH.text "50 €" ]
                      , HH.text " sur douze mois ou "
                      , HH.strong_ [ HH.text "4 € / mois" ]
                      , HH.text ") n’est encore associé à votre compte."
                      ]
                  ]
                else []
              )
            <>
              [ HH.p
                  [ HP.classes [ ClassName "paywall-copy" ] ]
                  [ HH.text "Vous pouvez continuer à lire cet article si vous avez obtenu l’accès à la totalité des archives du magazine papier (douze années). Vous pourrez aussi lire tranquillement les textes de notre site sans être importuné par la publicité. Pour ce faire (et nous soutenir), faites un don (à partir de "
                  , HH.strong_ [ HH.text "50 €" ]
                  , HH.text ") ou, mieux, installez un don régulier (à partir de "
                  , HH.strong_ [ HH.text "4 € par mois" ]
                  , HH.text "). Ces dons sont défiscalisés pour l’année en cours à hauteur de "
                  , HH.strong_ [ HH.text "66 %" ]
                  , HH.text ". Nous n’avons pas d’actionnaires, nous sommes juste des plumes passionnées."
                  , HH.br_
                  , HH.br_
                  , HH.text "Vos dons sont recevables sur "
                  , HH.a
                      [ HP.href helloAssoDonateUrl
                      , HP.target "_blank"
                      , HP.rel "noopener noreferrer"
                      ]
                      [ HH.text "HelloAsso" ]
                  , HH.text ", qui vous fournit automatiquement un reçu fiscal. Un message vous sera adressé au bout de douze mois pour vous inviter à renouveler votre geste."
                  , HH.span
                      [ HP.classes [ ClassName "paywall-signature" ] ]
                      [ HH.text "Olivier Postel-Vinay" ]
                  ]
              , HH.div
                  [ HP.classes [ ClassName "paywall-actions" ] ]
                  ( [ HH.a
                        [ HP.classes [ ClassName "paywall-btn-primary" ]
                        , HP.href (routePath donateRoute)
                        , onClick GoToDonate
                        ]
                        [ HH.text "Soutenir Books (dès 4 € / mois ou 50 €)" ]
                    ]
                      <>
                        ( if state.membership.isLoggedIn then []
                          else
                            [ HH.button
                                [ HP.classes [ ClassName "paywall-btn-secondary" ]
                                , HP.type_ HP.ButtonButton
                                , onClick \_ -> OpenLoginModal
                                ]
                                [ HH.text "Déjà donateur ? Se connecter" ]
                            ]
                        )
                  )
              ]
        )
    ]
