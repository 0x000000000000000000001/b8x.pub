module Inter.Ui.Router.Menu.Type.Action where

import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author
import Core.Mod.MagazineIssue.Slug.Slug (Slug)
import Core.Mod.Newsletter.Id.Id (NewsletterId)
import Core.Mod.Time.Month (Month)
import Core.Mod.Time.Year (Year)
import Data.Maybe (Maybe)
import Inter.Ui.Mod.Input.Type.Output as InputOutput
import Inter.Ui.Mod.Link.Type as Link
import Inter.Ui.Router.Menu.Type.Input (ConnectedInput)
import Inter.Ui.Type.SearchScope (SearchScope)
import Web.UIEvent.MouseEvent (MouseEvent)

data Action
  = Open
  | Close
  | HandleSearchInputOutput InputOutput.Output
  | HandleLinkOutput Link.Output
  | FetchSearchResults
  | NextSearchPage
  | PreviousSearchPage
  | RemoveAuthorFilter
  | SelectSearchScope SearchScope
  | SelectAuthorSuggestion { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
  | CloseSearch
  | CloseActivePanel
  | OpenSearch
  | OpenNewsletter
  | CloseNewsletter
  | GoToNewsletterMonths Year
  | GoToNewsletterArticles Year Month (Maybe NewsletterId) Boolean
  | OpenMagazine
  | CloseMagazine
  | GoToMagazineCovers Year
  | GoToMagazineArticles Year Slug
  | DoNothing
  | Receive ConnectedInput
  | Initialize
  | HandleDocMouseMove MouseEvent
  | HandleDocClick MouseEvent
  | Logout
  | OpenLoginModal
