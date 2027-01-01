module Inter.Ui.Page.Article.Type where

import Proem

import Core.Mod.Article.Slug.Slug (Slug)
import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author
import Data.Lens (Lens')
import Data.Lens.Record (prop)
import Data.Map (Map)
import Data.Maybe (Maybe)
import Halogen (ForkId, HalogenM, Slot)
import Halogen.Store.Connect (Connected)
import Inter.Ui.Capability.ArticleCache.ArticleCache (AlreadyKnown)
import Inter.Ui.Mod.AdPlaceholder.Type as AdPlaceholder
import Inter.Ui.Mod.ArticleCard.Type as ArticleCard
import Inter.Ui.Mod.Link.Type as Link
import Inter.Ui.Type.Device (Device)
import Inter.Ui.Type.Model (UiArticle, UiAuthorInfo, UiSearchArticle)
import Inter.Ui.Type.Query (NoQuery)
import Inter.Ui.Type.Remote (Remote)
import Inter.Ui.Type.State (WithId)
import Inter.Ui.UiM (UiM)
import Web.UIEvent.MouseEvent (MouseEvent)

type MembershipContext =
  { isLoggedIn :: Boolean
  , isSupporter :: Boolean
  }

type Input = { slug :: Slug, context :: Device }

type ConnectedInput = Connected MembershipContext Input

data Output = ArticleNotFound

type Slots =
  ( articleCard :: Slot ArticleCard.Query ArticleCard.Output String
  , adPlaceholder :: Slot AdPlaceholder.Query AdPlaceholder.Output String
  )

type State = WithId
  ( input :: Input
  , membership :: MembershipContext
  , article :: Remote (Maybe UiArticle)
  , loadForkId :: Maybe ForkId
  , cachedInfo :: Maybe AlreadyKnown
  , relatedArticles :: Remote (Array UiSearchArticle)
  , issueArticles :: Remote (Array UiSearchArticle)
  , bookAuthorInfos :: Map AuthorId (Remote UiAuthorInfo)
  , context :: Device
  )

article' = π :: Π "article"

_article :: ∀ a r. Lens' { article :: a | r } a
_article = prop article'

loadForkId' = π :: Π "loadForkId"

_loadForkId :: ∀ a r. Lens' { loadForkId :: a | r } a
_loadForkId = prop loadForkId'

relatedArticles' = π :: Π "relatedArticles"

_relatedArticles :: ∀ a r. Lens' { relatedArticles :: a | r } a
_relatedArticles = prop relatedArticles'

issueArticles' = π :: Π "issueArticles"

_issueArticles :: ∀ a r. Lens' { issueArticles :: a | r } a
_issueArticles = prop issueArticles'

data Action
  = Initialize
  | Load
  | Receive ConnectedInput
  | HandleArticleCardOutput String
  | HandleAdLinkOutput Link.Output
  | ClickAuthor MouseEvent { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
  | LoadBookAuthorInfo AuthorId
  | OpenLoginModal
  | GoToDonate MouseEvent

type Query :: ∀ k. k -> Type
type Query = NoQuery

type ArticleM a = HalogenM State Action Slots Output UiM a
