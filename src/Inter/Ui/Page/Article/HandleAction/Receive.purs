module Inter.Ui.Page.Article.HandleAction.Receive where

import Proem

import Core.Message.Query.Result (Return(..))
import Data.Maybe (Maybe(..))
import Halogen (gets, modify_)
import Inter.Ui.Capability.ArticleCache.Trans (getArticleCache)
import Inter.Ui.Page.Article.HandleAction.Load (load, refreshArticleSilently)
import Inter.Ui.Page.Article.Type (ArticleM, ConnectedInput)
import Network.RemoteData (RemoteData(..))
import Util.Type.String.ToString (toString)

receive :: ConnectedInput -> ArticleM Ɩ
receive { context: membership, input } = do
  oldInput <- gets _.input
  oldContext <- gets _.context
  oldMembership <- gets _.membership

  when (oldContext /= input.context) $ do
    modify_ _ { context = input.context }

  when (oldMembership /= membership) $ do
    modify_ _ { membership = membership }

  when (oldInput /= input) $ do
    modify_ _ { input = input }

  if oldInput.slug /= input.slug then do
    cached <- getArticleCache (toString input.slug)
    modify_ _ { cachedInfo = cached }
    load
  else when (oldMembership /= membership) do
    articleState <- gets _.article
    let
      needsRefresh = case articleState of
        Success (Just art) ->
          let
            isPaywalled = case art.paywalled of
              Given true -> true
              _ -> false
            isProfitable = case art.profitable of
              Given true -> true
              _ -> false
          in
            (isPaywalled && membership.isSupporter)
              || (isProfitable && not isPaywalled && not membership.isSupporter)
        _ -> true
    -- Silently unlock or re-lock the article in place (without resetting to Loading
    -- or flickering title/hero/related sections) right after login, cross-tab auth sync,
    -- or logout.
    when needsRefresh refreshArticleSilently
