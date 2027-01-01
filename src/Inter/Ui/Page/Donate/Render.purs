module Inter.Ui.Page.Donate.Render where

import Proem hiding (div, top)

import Data.Maybe (Maybe(..))
import Halogen (ComponentHTML)
import Halogen.HTML (a, br_, button, div, em, h1, h2, h3, p, span, strong, text)
import Halogen.HTML.Core (ClassName(..))
import Halogen.HTML.Events (onClick)
import Halogen.HTML.Properties (classes, href, rel, target)
import Inter.Ui.Page.Donate.Style.Index (sheet)
import Inter.Ui.Page.Donate.Style.Style (donate_)
import Inter.Ui.Page.Donate.Type (Action(..), Slots, State)
import Inter.Ui.UiM (UiM)

helloAssoDonateUrl :: String
helloAssoDonateUrl = "https://www.helloasso.com/associations/les-amis-de-books/formulaires/2"

render :: State -> ComponentHTML Action Slots UiM
render state =
  donate_
    [ sheet
    , div [ classes [ ClassName "donate-container" ] ]
        [ h2 [ classes [ ClassName "donate-subtitle" ] ] [ text "Double proposition" ]
        , h1 [ classes [ ClassName "donate-title" ] ] [ text "Soutenez-nous !" ]
        , p [ classes [ ClassName "donate-text" ] ]
            [ text "Vous aimez "
            , em [] [ text "Books" ]
            , text ", mais les pubs ne sont pas votre tasse de thé et vous souhaitez avoir accès aux archives de feu le magazine papier ? Pour supprimer la pub et avoir le privilège de consulter en texte intégral douze années d’archives, nous vous suggérons de nous soutenir en nous faisant un don (à partir de "
            , strong [] [ text "50 €" ]
            , text ") ou, mieux, d’installer un don régulier (à partir de "
            , strong [] [ text "4 € par mois" ]
            , text "). Ces dons sont défiscalisés pour l’année en cours à hauteur de "
            , strong [] [ text "66 %" ]
            , text ". Nous n’avons pas d’actionnaires, nous sommes juste des plumes passionnées."
            , br_
            , br_
            , text "Vos dons sont recevables sur "
            , a [ href helloAssoDonateUrl, target "_blank", rel "noopener noreferrer" ] [ text "HelloAsso" ]
            , text ", qui vous fournit automatiquement un reçu fiscal."
            , br_
            , br_
            , text "Un message vous sera adressé au bout de douze mois pour vous inviter à renouveler votre geste."
            , span [ classes [ ClassName "donate-signature" ] ] [ text "Olivier Postel-Vinay" ]
            ]
        , div [ classes [ ClassName "donate-steps" ] ]
            ( [ renderStep "1" "Choisissez votre soutien"
                  ( if state.isLoggedIn then
                      [ text "Sur HelloAsso, choisissez un don régulier (à partir de 4 € / mois) ou un don ponctuel (à partir de 50 € pour un an) afin de supprimer la publicité et accéder aux douze années d’archives. Pensez simplement à "
                      , strong [] [ text "utiliser votre e-mail habituel" ]
                      , text " (celui qui vous a permis de vous connecter ici) !"
                      ]
                    else
                      [ text "Sur HelloAsso, choisissez un don régulier (à partir de 4 € / mois) ou un don ponctuel (à partir de 50 € pour un an) afin de supprimer la publicité et accéder aux douze années d’archives. Pensez simplement à "
                      , strong [] [ text "utiliser votre e-mail habituel" ]
                      , text " ! Il vous servira pour vous connecter sur notre site."
                      ]
                  )
                  (Just helloAssoDonateUrl)
                  Nothing
              ]
                <>
                  ( if state.isLoggedIn then []
                    else
                      [ renderStep "2" "Connectez-vous ici"
                          [ text "Connectez-vous avec ce même e-mail en un clic, via notre lien magique sécurisé (aucun mot de passe à retenir)." ]
                          Nothing
                          (Just OpenLoginModal)
                      ]
                  )
                <>
                  [ renderStep (if state.isLoggedIn then "2" else "3") "Bonne lecture !"
                      [ text "Votre navigation est débarrassée de toute bannière publicitaire et vous bénéficiez de l’accès intégral aux douze années d’archives du magazine !" ]
                      Nothing
                      Nothing
                  ]
            )
        ]
    ]

renderStep :: String -> String -> Array (ComponentHTML Action Slots UiM) -> Maybe String -> Maybe Action -> ComponentHTML Action Slots UiM
renderStep num title desc mLink mAction =
  div [ classes [ ClassName "donate-step" ] ]
    [ div [ classes [ ClassName "step-number" ] ] [ text num ]
    , div [ classes [ ClassName "step-content" ] ]
        [ h3 [ classes [ ClassName "step-title" ] ] [ text title ]
        , p [ classes [ ClassName "step-desc" ] ] desc
        , case mLink of
            Just link -> a [ classes [ ClassName "step-action" ], href link, target "_blank", rel "noopener noreferrer" ] [ text "Soutenir sur HelloAsso" ]
            Nothing -> case mAction of
              Just action -> button [ classes [ ClassName "step-action" ], onClick \_ -> action ] [ text "Me connecter" ]
              Nothing -> text ""
        ]
    ]
