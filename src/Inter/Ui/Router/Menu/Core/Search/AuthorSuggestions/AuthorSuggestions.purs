module Inter.Ui.Router.Menu.Core.Search.AuthorSuggestions.AuthorSuggestions
  ( authorSuggestions
  ) where

import Proem hiding (div)

import Data.Array as Array
import Data.Maybe (isJust)
import Halogen (ComponentHTML)
import Halogen.HTML as HH
import Halogen.HTML.Core (ClassName(..))
import Halogen.HTML.Events (onClick)
import Halogen.HTML.Properties as HP
import Inter.Ui.Router.Menu.Core.Search.AuthorSuggestions.Style (authorSuggestions_)
import Inter.Ui.Router.Menu.Type.Action (Action(..))
import Inter.Ui.Router.Menu.Type.Slots (Slots)
import Inter.Ui.Router.Menu.Type.State.Search (AuthorFilterValue)
import Inter.Ui.Router.Menu.Type.State.State (State)
import Inter.Ui.UiM (UiM)
import Util.Type.String.ToString (toString)

authorSuggestions :: State -> Array (ComponentHTML Action Slots UiM)
authorSuggestions { search: { authorFilter, authorSuggestions: suggestions } } =
  if isJust authorFilter || Array.null suggestions then []
  else
    [ authorSuggestions_
        ( [ HH.span
              [ HP.classes [ ClassName "suggestions-label" ] ]
              [ HH.text "Épingler pour une nouvelle recherche ciblée :" ]
          ]
            <> map renderSuggestion suggestions
        )
    ]
  where
  renderSuggestion :: AuthorFilterValue -> ComponentHTML Action Slots UiM
  renderSuggestion suggestion =
    let
      kindPrefix = if suggestion.ofBook then "Livre de : " else "Article de : "
    in
      HH.button
        [ HP.type_ HP.ButtonButton
        , HP.classes [ ClassName "author-suggestion-pill" ]
        , onClick \_ -> SelectAuthorSuggestion suggestion
        ]
        [ HH.span
            [ HP.classes [ ClassName "author-suggestion-kind" ] ]
            [ HH.text kindPrefix ]
        , HH.strong_ [ HH.text (toString suggestion.name) ]
        ]
