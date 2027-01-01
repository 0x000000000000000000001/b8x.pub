module Inter.Ui.Router.Menu.Type.Output where

import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author
import Core.Mod.MagazineIssue.Slug.Slug (Slug)
import Data.Maybe (Maybe)
import Inter.Ui.Type.SearchScope (SearchScope)

data WithSearchOpen = YesWithQuery String | No

data Output
  = OpenSearchQueryChanged
      { query :: String
      , authorFilter :: Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
      , scope :: SearchScope
      }
  | SearchOpened
      { query :: String
      , authorFilter :: Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
      , scope :: SearchScope
      }
  | SearchClosed
  | Opened
      { search :: WithSearchOpen
      , authorFilter :: Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
      , scope :: SearchScope
      , magazineIssueOpen :: Maybe Slug
      }
  | Closed
  | AuthorFilterRemoved
  | MagazineIssueOpened Slug
  | MagazineIssueClosed
