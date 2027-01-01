module Inter.Ui.Type.SearchScope
  ( SearchScope(..)
  , allSearchScopes
  , authorFilteredSearchScopes
  , isAuthorScope
  , searchScopeLabel
  , searchScopePlaceholder
  , searchScopeToUrl
  , searchScopeFromUrl
  , toOptionalUrlScope
  ) where

import Proem

import Data.Generic.Rep (class Generic)
import Data.Maybe (Maybe(..))
import Data.Show.Generic (genericShow)

data SearchScope
  = ScopeAll
  | ScopeArticleTitle
  | ScopeBookTitle
  | ScopeArticleAuthor
  | ScopeBookAuthor

derive instance Eq SearchScope
derive instance Ord SearchScope
derive instance Generic SearchScope _

instance Show SearchScope where
  show = genericShow

-- | Definitive display order: All, then titles, then authors.
allSearchScopes :: Array SearchScope
allSearchScopes =
  [ ScopeAll
  , ScopeArticleTitle
  , ScopeBookTitle
  , ScopeArticleAuthor
  , ScopeBookAuthor
  ]

-- | Visible scopes when a specific author pill is already locked.
authorFilteredSearchScopes :: Array SearchScope
authorFilteredSearchScopes =
  [ ScopeAll
  , ScopeArticleTitle
  , ScopeBookTitle
  ]

isAuthorScope :: SearchScope -> Boolean
isAuthorScope = case _ of
  ScopeArticleAuthor -> true
  ScopeBookAuthor -> true
  _ -> false

searchScopeLabel :: SearchScope -> String
searchScopeLabel = case _ of
  ScopeAll -> "Tout"
  ScopeArticleTitle -> "Titre d'article"
  ScopeBookTitle -> "Titre de livre"
  ScopeArticleAuthor -> "Auteur d'article"
  ScopeBookAuthor -> "Auteur de livre"

searchScopePlaceholder :: Boolean -> SearchScope -> String
searchScopePlaceholder hasAuthorFilter = case _ of
  ScopeAll ->
    if hasAuthorFilter then "Titre, livre ou sujet..."
    else "Titre, auteur, livre ou sujet..."
  ScopeArticleTitle -> "Titre d'article..."
  ScopeBookTitle -> "Titre de livre..."
  ScopeArticleAuthor -> "Nom de l'auteur d'article..."
  ScopeBookAuthor -> "Nom de l'auteur de livre..."

-- | Omit default `ScopeAll` from URL JSON for full backwards compatibility.
searchScopeToUrl :: SearchScope -> Maybe String
searchScopeToUrl = case _ of
  ScopeAll -> Nothing
  ScopeArticleTitle -> Just "article_title"
  ScopeBookTitle -> Just "book_title"
  ScopeArticleAuthor -> Just "article_author"
  ScopeBookAuthor -> Just "book_author"

searchScopeFromUrl :: Maybe String -> SearchScope
searchScopeFromUrl = case _ of
  Just "article_title" -> ScopeArticleTitle
  Just "book_title" -> ScopeBookTitle
  Just "article_author" -> ScopeArticleAuthor
  Just "book_author" -> ScopeBookAuthor
  _ -> ScopeAll

toOptionalUrlScope :: SearchScope -> Maybe SearchScope
toOptionalUrlScope = case _ of
  ScopeAll -> Nothing
  other -> Just other
