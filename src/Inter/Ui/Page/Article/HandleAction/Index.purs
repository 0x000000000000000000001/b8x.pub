module Inter.Ui.Page.Article.HandleAction.Index
  ( handleAction
  ) where

import Proem

import Data.Maybe (Maybe(..))
import Halogen (gets)
import Halogen as H
import Inter.Ui.Capability.Modal.Trans (openLoginModal)
import Inter.Ui.Capability.Navigate.Navigate (Route(..))
import Inter.Ui.Capability.Navigate.Trans (navigate)
import Inter.Ui.Page.Article.HandleAction.Initialize (initialize)
import Inter.Ui.Page.Article.HandleAction.Load (load)
import Inter.Ui.Page.Article.HandleAction.LoadBookAuthorInfo (loadBookAuthorInfo)
import Inter.Ui.Page.Article.HandleAction.Receive (receive)
import Inter.Ui.Page.Article.Type (Action(..), ArticleM)
import Web.Event.Event (preventDefault, stopPropagation)
import Web.UIEvent.MouseEvent as MouseEvent

handleAction :: Action -> ArticleM Ɩ
handleAction = case _ of
  Initialize -> initialize
  Load -> load
  Receive input -> receive input
  HandleArticleCardOutput _ -> ηι
  HandleAdLinkOutput _ -> ηι
  LoadBookAuthorInfo id -> loadBookAuthorInfo id
  OpenLoginModal -> openLoginModal
  GoToDonate e -> do
    ʌ $ H.liftEffect $ stopPropagation (MouseEvent.toEvent e)
    ʌ $ H.liftEffect $ preventDefault (MouseEvent.toEvent e)
    navigate (Donate { consumeMagicLoginToken: Nothing, menu: { magazineIssueOpen: Nothing, search: { openWith: Nothing, withAuthorFilter: Nothing, scope: Nothing } } })
  ClickAuthor e authorInfo -> do
    ʌ $ H.liftEffect $ stopPropagation (MouseEvent.toEvent e)
    ʌ $ H.liftEffect $ preventDefault (MouseEvent.toEvent e)
    { slug } <- gets _.input
    navigate (Article slug { consumeMagicLoginToken: Nothing, menu: { magazineIssueOpen: Nothing, search: { openWith: Nothing, withAuthorFilter: Just authorInfo, scope: Nothing } } })
