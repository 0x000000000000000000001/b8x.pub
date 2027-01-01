module Core.Feat.Review.Message.Command.AddArticleToNewsRelatedWhitelist.AddArticleToNewsRelatedWhitelist where

import Proem

import Core.Feat.Review.Message.Command.AddArticleToNewsRelatedWhitelist.Command (AddArticleToNewsRelatedWhitelist(..))
import Core.Feat.Review.Message.Command.AddArticleToNewsRelatedWhitelist.Payload (Payload)
import Core.Feat.Review.Message.Command.AddArticleToNewsRelatedWhitelist.Result (Result)
import Core.Message.Command.Command (Result) as Command
import Core.Message.Command.Compose (child)
import Core.Message.Command.Handle.Exception (TooMuchConcurrency)
import Core.Message.Command.Handle.Handle (handleCommand)

import Config.PublicConfig (READER_PUBLIC_CONFIG)
import Core.Feat.Effect.MembershipConfig (READER_MEMBERSHIP_CONFIG)
import Core.Event.EventStore (EVENT_STORE)
import Core.Exception.Index (EXCEPT_LOGIC)
import Core.Feat.Effect.Cache (CACHE)
import Core.Feat.Effect.Excerpt (EXCERPT)
import Core.Feat.Effect.Generate (GENERATE)
import Core.Feat.Effect.Sleep (SLEEP)
import Core.Feat.Effect.Mail (MAIL)
import Core.Feat.Effect.Newsletter (NEWSLETTER)
import Core.Feat.Effect.RateLimit (RATE_LIMIT)
import Core.Message.Command.Handle.Download (DOWNLOAD)
import Core.Message.Command.Handle.Upload (UPLOAD)
import Core.Message.Queue (QUEUE)
import Core.Mod.Projection.Index (PROJECTION_READ)
import Core.Mod.Trace.Trace (READER_TRACE)
import Data.Either (Either)
import Run (Run)
import Type.Row (type (+))

childAddArticleToNewsRelatedWhitelist
  :: ∀ fx
   . Payload
  -> Run
       ( EVENT_STORE
           + EXCEPT_LOGIC
           + PROJECTION_READ
           + DOWNLOAD
           + UPLOAD
           + NEWSLETTER
           + RATE_LIMIT
           + CACHE
           + MAIL
           + READER_TRACE
           + EXCERPT
           + GENERATE
           + SLEEP
           + READER_PUBLIC_CONFIG
           + READER_MEMBERSHIP_CONFIG
           
           + fx
       )
       (Either TooMuchConcurrency (Command.Result Result))
childAddArticleToNewsRelatedWhitelist = child @AddArticleToNewsRelatedWhitelist

addArticleToNewsRelatedWhitelist
  :: ∀ fx
   . Payload
  -> Run
       ( EVENT_STORE
           + EXCEPT_LOGIC
           + QUEUE
           + PROJECTION_READ
           + DOWNLOAD
           + UPLOAD
           + NEWSLETTER
           + RATE_LIMIT
           + CACHE
           + MAIL
           + EXCERPT
           + GENERATE
           + SLEEP
           + READER_TRACE
           + READER_PUBLIC_CONFIG
           + READER_MEMBERSHIP_CONFIG
           
           + fx
       )
       Result
addArticleToNewsRelatedWhitelist = handleCommand true ◁ AddArticleToNewsRelatedWhitelist
