module Inter.Ui.Capability.Navigate.Navigate where

import Proem hiding ((/))

import Control.Alt ((<|>))
import Core.Mod.Article.Slug.Slug (Slug, unsafeFromString)
import Core.Mod.MagazineIssue.Slug.Slug as MagazineIssueSlug
import Core.Mod.Article.Theme.Theme (Theme(..)) as ArticleTheme
import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Author.Name.Name as Author

import Core.Mod.Html.Html as Html
import Data.Either (Either(..))

import Data.Generic.Rep (class Generic)
import Data.Maybe (Maybe(..), isNothing)
import Data.Profunctor (dimap)
import Data.Show.Generic (genericShow)
import Data.Tuple (Tuple(..))
import Effect (Effect)
import Foreign (unsafeToForeign)
import Foreign.Object as Object
import Inter.Api.Social.Meta.Type (Meta, defaultDescription, defaultMeta, defaultTitle)
import Inter.Ui.Analytics (trackPageView)
import Inter.Ui.Type.SearchScope (SearchScope(..), searchScopeFromUrl, searchScopeToUrl, toOptionalUrlScope)
import Routing.Duplex (RouteDuplex', as, optional, params, path, print, root, segment)
import Routing.Duplex.Generic (noArgs, product, sum)
import Routing.Duplex.Generic.Syntax ((/))
import Run (EFFECT, Run)
import Run as Run
import Yoga.JSON as Yoga.JSON
import Type.Row (type (+))
import Util.Html.Dom.Dom (setMetaContent, setMetaRobotsDefault)
import Util.Type.String.ToString (toString, fromString)
import Web.HTML (window)
import Web.HTML.HTMLDocument (setTitle)
import Web.HTML.History (DocumentTitle(..), URL(..), pushState)
import Web.HTML.Window (document, history)

foreign import _dispatchPopStateEvent :: Effect Ɩ

type MenuParams =
  { search ::
      { openWith :: Maybe String
      , withAuthorFilter :: Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }
      , scope :: Maybe SearchScope
      }
  , magazineIssueOpen :: Maybe MagazineIssueSlug.Slug
  }

type Params =
  { menu :: MenuParams
  , consumeMagicLoginToken :: Maybe String
  }

data Route
  = Home Params
  | Theme ArticleTheme.Theme Params
  -- Static single-segment routes must precede article slugs.
  | Newsletter Params
  | Article Slug Params
  | Donate Params
  | About Params
  | Legal Params
  | NotFound

derive instance Generic Route _
derive instance Eq Route
derive instance Ord Route

menuSearchCodec :: RouteDuplex' String -> RouteDuplex' { openWith :: Maybe String, withAuthorFilter :: Maybe { id :: AuthorId, name :: Author.Name, ofBook :: Boolean }, scope :: Maybe SearchScope }
menuSearchCodec = as toString' fromString'
  where
  toString' { openWith, withAuthorFilter, scope } =
    let
      base =
        [ Tuple "input" (Yoga.JSON.writeImpl openWith)
        , Tuple "authorFilter" (Yoga.JSON.writeImpl (withAuthorFilter <#> \f -> { id: toString f.id, name: toString f.name, ofBook: f.ofBook }))
        ]
      scopePair = case scope >>= searchScopeToUrl of
        Just s -> [ Tuple "scope" (Yoga.JSON.writeImpl s) ]
        Nothing -> []
    in
      Yoga.JSON.writeJSON (Object.fromFoldable (base <> scopePair))
  fromString' s = case Yoga.JSON.readJSON s of
    Right (json :: { input :: Maybe String, authorFilter :: Maybe { id :: String, name :: String, ofBook :: Boolean }, scope :: Maybe String }) ->
      let
        filter = json.authorFilter >>= \f -> (fromString f.id) <#> \id -> { id, name: Html.unsafeFromString f.name, ofBook: f.ofBook }
        scope = toOptionalUrlScope (searchScopeFromUrl json.scope)
      in
        Right { openWith: json.input, withAuthorFilter: filter, scope }
    Left _ -> Left "Invalid Search JSON"

menuMagazineIssueCodec :: RouteDuplex' String -> RouteDuplex' MagazineIssueSlug.Slug
menuMagazineIssueCodec = as toString fromString'
  where
  fromString' s = Right (MagazineIssueSlug.unsafeFromString s)

themeSlugCodec :: RouteDuplex' ArticleTheme.Theme
themeSlugCodec = as toSlug fromSlug segment
  where
  toSlug = case _ of
    ArticleTheme.Literature -> "litterature"
    ArticleTheme.Science -> "science"
    ArticleTheme.History -> "histoire"
    ArticleTheme.Ideas -> "idees"
    ArticleTheme.Politics -> "politique"
  fromSlug = case _ of
    "litterature" -> Right ArticleTheme.Literature
    "science" -> Right ArticleTheme.Science
    "histoire" -> Right ArticleTheme.History
    "idees" -> Right ArticleTheme.Ideas
    "politique" -> Right ArticleTheme.Politics
    _ -> Left "Invalid Theme Slug"

routeCodec :: RouteDuplex' Route
routeCodec = root $ sum routeConfig
  where
  routeConfig =
    { "Home": dimap to from $ params
        { menuSearchOpenWith: optional ◁ menuSearchCodec
        , menuMagazineIssueOpen: optional ◁ menuMagazineIssueCodec
        , consumeMagicLoginToken: optional :: RouteDuplex' String -> RouteDuplex' (Maybe String)
        }
    , "Theme": path "theme" $ product themeSlugCodec $ dimap to from $ params
        { menuSearchOpenWith: optional ◁ menuSearchCodec
        , menuMagazineIssueOpen: optional ◁ menuMagazineIssueCodec
        , consumeMagicLoginToken: optional :: RouteDuplex' String -> RouteDuplex' (Maybe String)
        }
    , "Newsletter": path "newsletter" $ dimap to from $ params
        { menuSearchOpenWith: optional ◁ menuSearchCodec
        , menuMagazineIssueOpen: optional ◁ menuMagazineIssueCodec
        , consumeMagicLoginToken: optional :: RouteDuplex' String -> RouteDuplex' (Maybe String)
        }
    , "Article": product (as toString (Right ◁ unsafeFromString) segment) $ dimap to from $ params
        { menuSearchOpenWith: optional ◁ menuSearchCodec
        , menuMagazineIssueOpen: optional ◁ menuMagazineIssueCodec
        , consumeMagicLoginToken: optional :: RouteDuplex' String -> RouteDuplex' (Maybe String)
        }
    , "Donate": path "page" $ path "don" $ dimap to from $ params
        { menuSearchOpenWith: optional ◁ menuSearchCodec
        , menuMagazineIssueOpen: optional ◁ menuMagazineIssueCodec
        , consumeMagicLoginToken: optional :: RouteDuplex' String -> RouteDuplex' (Maybe String)
        }
    , "About": path "page" $ path "qui-nous-sommes" $ dimap to from $ params
        { menuSearchOpenWith: optional ◁ menuSearchCodec
        , menuMagazineIssueOpen: optional ◁ menuMagazineIssueCodec
        , consumeMagicLoginToken: optional :: RouteDuplex' String -> RouteDuplex' (Maybe String)
        }
    , "Legal": path "page" $ path "mentions-legales" $ dimap to from $ params
        { menuSearchOpenWith: optional ◁ menuSearchCodec
        , menuMagazineIssueOpen: optional ◁ menuMagazineIssueCodec
        , consumeMagicLoginToken: optional :: RouteDuplex' String -> RouteDuplex' (Maybe String)
        }
    , "NotFound": "404" / noArgs
    }

  to { consumeMagicLoginToken, menu: { search, magazineIssueOpen } } =
    { consumeMagicLoginToken
    , menuSearchOpenWith:
        if isNothing search.openWith
          && isNothing search.withAuthorFilter
          && (isNothing search.scope || search.scope == Just ScopeAll) then
          Nothing
        else
          Just search
    , menuMagazineIssueOpen: magazineIssueOpen
    }

  from { consumeMagicLoginToken, menuSearchOpenWith, menuMagazineIssueOpen } =
    { consumeMagicLoginToken
    , menu:
        { search: case menuSearchOpenWith of
            Just s -> s
            Nothing -> { openWith: Nothing, withAuthorFilter: Nothing, scope: Nothing }
        , magazineIssueOpen: menuMagazineIssueOpen
        }
    }

routePath :: Route -> String
routePath = print routeCodec

instance Show Route where
  show = genericShow

data Navigate a
  = Navigate Route a
  | UpdateMeta (Maybe Meta) a

derive instance Functor Navigate

type NAVIGATE fx = (navigate :: Navigate | fx)

navigate' = π :: Π "navigate"

navigate_ :: ∀ fx. Route -> Run (NAVIGATE + fx) Ɩ
navigate_ route = Run.lift navigate' (Navigate route unit)

updateMeta_ :: ∀ fx. Maybe Meta -> Run (NAVIGATE + fx) Ɩ
updateMeta_ meta = Run.lift navigate' (UpdateMeta meta unit)

interpretNavigate :: ∀ fx. Run (NAVIGATE + EFFECT + fx) ~> Run (EFFECT + fx)
interpretNavigate = Run.interpret (Run.on navigate' handle Run.send)
  where
  handle :: ∀ a fx'. Navigate a -> Run (EFFECT + fx') a
  handle (Navigate route next) = do
    let
      path = routePath route

    ʌ $ do
      hist <- window >>= history
      pushState (unsafeToForeign {}) (DocumentTitle "") (URL path) hist
      _dispatchPopStateEvent

      setMetaRobotsDefault

    η next

  handle (UpdateMeta meta next) = do
    let
      mTitle = meta >>= _.title
      mDesc = meta >>= _.description
      title = (mTitle <|> defaultMeta.title) ??⇒ defaultTitle
      description = (mDesc <|> defaultMeta.description) ??⇒ defaultDescription

    ʌ $ do
      doc <- window >>= document

      setTitle title doc

      setMetaContent "description" description
      setMetaContent "og:title" title
      setMetaContent "og:description" description

      -- The metadata is settled: this is the right moment to report the
      -- navigation to Google Analytics.
      trackPageView

    η next
