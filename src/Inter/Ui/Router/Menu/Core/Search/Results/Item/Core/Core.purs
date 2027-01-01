module Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Core where

import Core.Feat.Review.Message.Query.SearchArticles.Result (Article)
import Halogen.HTML (HTML, text)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.BooksAndAuthors.BooksAndAuthors (booksAndAuthors)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Content.Content (content)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.TextWithMatchingWords.TextWithMatchingWords (SearchHighlights)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Title.Title (title)
import Inter.Ui.Router.Menu.Core.Search.Results.Item.Core.Style.Style (core_, readMoreArrow_, readMore_)

core :: ∀ w i. SearchHighlights -> Article -> HTML w i
core normSearches article =
  core_
    [ title normSearches article
    , booksAndAuthors normSearches article
    , content normSearches article
    , readMore_ [ text "Lire l'article ", readMoreArrow_ [ text "→" ] ]
    ]
