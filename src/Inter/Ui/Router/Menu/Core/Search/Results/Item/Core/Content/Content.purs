module Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Content.Content where

import Proem

import Core.Message.Query.Result (Return(..))
import Core.Feat.Review.Message.Query.SearchArticles.Result (Article)
import Halogen.HTML (HTML)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Content.Style (content_)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.TextWithMatchingWords.TextWithMatchingWords (SearchHighlights, textWithMatchingWords)
import Util.Type.String.ToString (toString)

import Data.Array as Array
import Data.Maybe (Maybe(..))

content :: ∀ w i. SearchHighlights -> Article -> HTML w i
content normSearches { lead, content: content' } =
  let
    leadText = case lead of
      Given l -> case l.lead of
        Given (Just h) -> toString h
        _ -> ""
      _ -> ""

    contentText = case content' of
      Given c -> toString c
      _ -> ""

    str =
      if not (Array.null normSearches.contentTokens) then
        if contentText /= "" then contentText else leadText
      else
        if leadText /= "" then leadText else contentText
  in
    content_ [ textWithMatchingWords normSearches.contentTokens str ]
