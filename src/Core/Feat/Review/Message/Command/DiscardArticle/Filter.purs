module Core.Feat.Review.Message.Command.DiscardArticle.Filter where

import Core.Event.Filter (Filter)
import Core.Feat.Review.Message.Command.DiscardArticle.Payload (Payload)
import Core.Mod.Article.State as Article

filter :: Payload -> Filter
filter { article } = Article.filter article
