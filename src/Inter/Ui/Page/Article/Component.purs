module Inter.Ui.Page.Article.Component
  ( component
  , article_
  , article
  ) where

import Proem

import Data.Map as Map
import Data.Maybe (Maybe(..), isJust)
import Data.Symbol (class IsSymbol)
import Halogen (Component, ComponentHTML, Slot, defaultEval, mkComponent, mkEval)
import Halogen.HTML (slot)
import Halogen.Store.Connect (connect)
import Halogen.Store.Select (selectEq)
import Inter.Ui.Page.Article.HandleAction.Index (handleAction)
import Inter.Ui.Page.Article.Render (render)
import Inter.Ui.Page.Article.Type (Action(..), Input, Output, Query)
import Inter.Ui.Type.Slot (NoSlotAddressIndex, noSlotAddressIndex)
import Inter.Ui.Type.State (withId)
import Inter.Ui.UiM (UiM)
import Network.RemoteData (RemoteData(..))
import Prim.Row (class Cons)

component :: Component Query Input Output UiM
component =
  connect (selectEq \store -> { isLoggedIn: isJust store.me, isSupporter: store.isAdFree }) $ mkComponent
    { initialState: withId \{ context: membership, input } ->
        { input
        , membership
        , article: NotAsked
        , loadForkId: Nothing
        , cachedInfo: Nothing
        , relatedArticles: NotAsked
        , issueArticles: NotAsked
        , bookAuthorInfos: Map.empty
        , context: input.context
        }
    , render
    , eval: mkEval defaultEval
        { handleAction = handleAction
        , initialize = Just Initialize
        , receive = Just ◁ Receive
        }
    }

article_
  :: ∀ @label action slots slotAddressIndex
   . Cons label (Slot Query Output slotAddressIndex) _ slots
  => IsSymbol label
  => Ord slotAddressIndex
  => Input
  -> slotAddressIndex
  -> (Output -> action)
  -> ComponentHTML action slots UiM
article_ input slotAddressIndex handler =
  slot
    (π @label)
    slotAddressIndex
    component
    input
    handler

type SlotsWithArticle slots = (article :: Slot Query Output NoSlotAddressIndex | slots)

article
  :: ∀ action slots
   . Input
  -> (Output -> action)
  -> ComponentHTML action (SlotsWithArticle slots) UiM
article input handler =
  article_
    @"article"
    input
    noSlotAddressIndex
    handler
