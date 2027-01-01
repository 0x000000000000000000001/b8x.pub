module Core.Feat.Review.Message.Query.GetArticle.GetArticle where

import Proem

import Config.PublicConfig (READER_PUBLIC_CONFIG)
import Core.Feat.Effect.MembershipConfig (READER_MEMBERSHIP_CONFIG)
import Core.Event.EventStore (EVENT_STORE)
import Core.Exception.Index (EXCEPT_LOGIC)
import Core.Feat.Effect.Cache (CACHE)
import Core.Feat.Review.Message.Query.GetArticle.Payload (Payload)
import Core.Feat.Review.Message.Query.GetArticle.Query (GetArticle(..))
import Core.Feat.Review.Message.Query.GetArticle.Result (Result)
import Core.Message.Query.Query as Query
import Core.Mod.Projection.Index (PROJECTION_READ)
import Run (Run)
import Type.Row (type (+))
import Core.Mod.Trace.Trace (READER_TRACE)
import Core.Feat.Effect.Excerpt (EXCERPT)
import Core.Feat.Effect.Generate (GENERATE)

getArticle
  :: ∀ fx
   . Payload
  -> Run
       ( EVENT_STORE
           + EXCEPT_LOGIC
           + PROJECTION_READ
           + READER_PUBLIC_CONFIG
           + READER_MEMBERSHIP_CONFIG
           + CACHE
           
           + EXCERPT
           + GENERATE
           + READER_TRACE
           + fx
       )
       Result
getArticle = Query.handleWithCache ◁ GetArticle
