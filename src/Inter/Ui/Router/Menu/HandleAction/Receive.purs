module Inter.Ui.Router.Menu.HandleAction.Receive where

import Proem

import Data.Lens ((.~))
import Data.Maybe (Maybe(..), isJust)
import Halogen (get, gets, modify_)
import Inter.Ui.Router.Menu.HandleAction.Close (close)
import Inter.Ui.Router.Menu.HandleAction.CloseActivePanel (closeActivePanel)
import Inter.Ui.Router.Menu.HandleAction.GoToMagazineArticles (goToMagazineArticles)
import Inter.Ui.Router.Menu.HandleAction.Open (open)
import Inter.Ui.Router.Menu.HandleAction.OpenMagazine (openMagazine)
import Inter.Ui.Router.Menu.HandleAction.OpenNewsletter (openNewsletter)
import Inter.Ui.Router.Menu.HandleAction.OpenSearch (openSearch)
import Inter.Ui.Router.Menu.Type.Input (ConnectedInput)
import Inter.Ui.Router.Menu.Type.MenuM (MenuM)
import Inter.Ui.Router.Menu.Type.State.ActivePanel (ActivePanel(..))
import Inter.Ui.Router.Menu.Type.State.Magazine as Magazine
import Inter.Ui.Router.Menu.Type.State.Search (_authorFilter, _controlled, _scope)
import Inter.Ui.Router.Menu.Type.State.State (_activePanel, _open, _search)
import Inter.Ui.Type.ControlledProp as ControlledProp
import Inter.Ui.Type.ControlledState as ControlledState
import Inter.Ui.Type.IntentOrigin (IntentOrigin(..))
import Inter.Ui.Type.SearchScope (SearchScope(..), isAuthorScope)

receive :: ConnectedInput -> MenuM Ɩ
receive input = do
  modify_ \st -> st { context = input.context }
  let { open: open', activePanel: activePanel', search: search', magazineIssueOpen: magazineIssueOpen' } = input.input

  { open: open_
  , activePanel: activePanel_
  , search:
      { controlled: controlled_
      }
  , magazine:
      { page: page_
      }
  } <- get

  case controlled_ of
    ControlledState.Controlled _ -> do
      searchRec <- case search' of
        ControlledProp.Controlled c -> η c
        ControlledProp.Uncontrolled c -> do
          let
            normalizedScope =
              if isJust c.withAuthorFilter && isAuthorScope c.scope then ScopeAll
              else c.scope
          modify_ (_search ◁ _controlled .~ ControlledState.Uncontrolled { query: c.query, withAuthorFilter: c.withAuthorFilter, scope: normalizedScope })
          η (c { scope = normalizedScope })

      let
        normalizedScope =
          if isJust searchRec.withAuthorFilter && isAuthorScope searchRec.scope then ScopeAll
          else searchRec.scope

      searchState <- gets _.search
      when (searchState.scope /= normalizedScope) do
        modify_ (_search ◁ _scope .~ normalizedScope)

      case searchRec.withAuthorFilter of
        Just { id: authorId, name, ofBook } ->
          case searchState.authorFilter of
            Just filterState | filterState.id == authorId && filterState.ofBook == ofBook -> ηι
            _ -> do
              modify_ (_search ◁ _authorFilter .~ Just { id: authorId, name, ofBook })
        Nothing ->
          case searchState.authorFilter of
            Just _ -> do
              modify_ (_search ◁ _authorFilter .~ Nothing)
            Nothing -> ηι

    _ -> ηι

  case open_ of
    ControlledState.Controlled _ -> do
      newOpen <- do
        case open' of
          ControlledProp.Controlled o -> η o
          ControlledProp.Uncontrolled o -> do
            modify_ (_open .~ ControlledState.Uncontrolled o)
            η o

      case newOpen of
        true -> open External
        false -> close External

    _ -> ηι

  case activePanel_ of
    ControlledState.Controlled _ -> do
      newActivePanel <- case activePanel' of
        ControlledProp.Controlled a -> η a
        ControlledProp.Uncontrolled a -> do
          modify_ (_activePanel .~ ControlledState.Uncontrolled a)
          η a

      case newActivePanel of
        Search -> do
          newSearchQuery <- case search' of
            ControlledProp.Controlled c -> η $ Just c.query
            ControlledProp.Uncontrolled c -> η $ Just c.query
          openSearch External newSearchQuery
        Newsletters -> openNewsletter External
        Magazines -> do
          case magazineIssueOpen' of
            ControlledProp.Controlled (Just slug) -> do
              case page_ of
                Magazine.Articles p | p.slug == slug -> ηι
                _ -> goToMagazineArticles External Nothing slug
            ControlledProp.Uncontrolled (Just slug) -> do
              case page_ of
                Magazine.Articles p | p.slug == slug -> ηι
                _ -> goToMagazineArticles External Nothing slug
            _ -> do
              case page_ of
                Magazine.Years -> ηι
                _ -> openMagazine External
        None -> closeActivePanel External

    _ -> ηι
