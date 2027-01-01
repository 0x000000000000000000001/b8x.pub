module Inter.Ui.Router.Menu.HandleQuery
  ( handleQuery
  ) where

import Proem

import Data.Lens ((.~))
import Data.Maybe (Maybe(..), isJust)
import Halogen (gets, modify_, tell)
import Inter.Ui.Mod.Input.Type.Query as InputQuery
import Inter.Ui.Router.Menu.HandleAction.GoToMagazineArticles (goToMagazineArticles)
import Inter.Ui.Router.Menu.HandleAction.Open (open)
import Inter.Ui.Router.Menu.HandleAction.OpenSearch (openSearch)
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.Query (Query(..))
import Inter.Ui.Router.Menu.Type.State.Magazine (_page)
import Inter.Ui.Router.Menu.Type.State.Magazine as Magazine
import Inter.Ui.Router.Menu.Type.State.Search (_authorFilter, _authorSuggestions, _controlled, _scope)
import Inter.Ui.Router.Menu.Type.State.State (_magazine, _search)
import Inter.Ui.Type.ControlledState (ControlledState(..), _Controlled, _Uncontrolled, shouldUseControlledPrism)
import Inter.Ui.Type.IntentOrigin (IntentOrigin(..))
import Inter.Ui.Type.SearchScope (SearchScope(..), isAuthorScope, toOptionalUrlScope)

handleQuery :: ∀ a. Query a -> MenuM (Maybe a)
handleQuery = case _ of
  FocusSearchInput next -> do
    tell (π @"searchInput") ι (InputQuery.Focus)
    η (Just next)

  OpenSearch mQuery mAuthorFilter mScope next -> do
    prevOpenState <- gets _.open
    searchState <- gets _.search

    let
      wasMenuOpen = case prevOpenState of
        Controlled o -> o
        Uncontrolled o -> o

      currentQuery = case searchState.controlled of
        Controlled c -> c.query
        Uncontrolled c -> c.query

      targetQuery = mQuery ??⇒ ""

      authorFilterChanged = case mAuthorFilter, searchState.authorFilter of
        Just nextF, Just prevF -> nextF.id /= prevF.id || nextF.ofBook /= prevF.ofBook
        Nothing, Nothing -> false
        _, _ -> true

      rawScope = (mScope >>= toOptionalUrlScope) ??⇒ ScopeAll
      targetScope =
        if isJust mAuthorFilter && isAuthorScope rawScope then ScopeAll
        else rawScope

      shouldSyncInput =
        not wasMenuOpen
          || authorFilterChanged
          || targetQuery /= currentQuery

    -- Open the menu manually.
    open External

    -- Sync author filter from the route.
    when authorFilterChanged do
      modify_ (_search ◁ _authorFilter .~ mAuthorFilter)

    when (authorFilterChanged || targetQuery == "") do
      modify_ (_search ◁ _authorSuggestions .~ [])

    useSearchControlledPrism <- shouldUseControlledPrism External (_search ◁ _controlled)
    when (searchState.scope /= targetScope) do
      modify_ (_search ◁ _scope .~ targetScope)
      modify_ (_search ◁ _controlled ◁ (useSearchControlledPrism ? _Controlled ↔ _Uncontrolled) ◁ _scope .~ targetScope)

    when shouldSyncInput do
      tell (π @"searchInput") ι (InputQuery.SetValue targetQuery)

    -- Then open search and sync the query value (clearing it when `mQuery` is `Nothing`,
    -- e.g. after clicking an author name or "Explorer ses archives").
    openSearch External (Just targetQuery)

    η (Just next)

  OpenMagazineIssue param next -> do
    case param of
      Just slug -> goToMagazineArticles External Nothing slug
      Nothing -> modify_ (_magazine ◁ _page .~ Magazine.Years)
    η (Just next)
