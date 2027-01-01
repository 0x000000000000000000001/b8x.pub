module Core.Feat.Effect.MembershipConfig
  ( MembershipConfig
  , READER_MEMBERSHIP_CONFIG
  , readerMembershipConfig'
  , runMembershipConfigReader
  , askMembershipConfig
  ) where

import Proem

import Run (Run)
import Run.Reader (Reader, askAt, runReaderAt)
import Type.Row (type (+))

type MembershipConfig =
  { collaboratorEmails :: Array String
  }

type READER_MEMBERSHIP_CONFIG fx = (readerMembershipConfig :: Reader MembershipConfig | fx)

readerMembershipConfig' = π :: Π "readerMembershipConfig"

runMembershipConfigReader :: ∀ fx a. MembershipConfig -> Run (READER_MEMBERSHIP_CONFIG + fx) a -> Run fx a
runMembershipConfigReader = runReaderAt readerMembershipConfig'

askMembershipConfig :: ∀ fx. Run (READER_MEMBERSHIP_CONFIG + fx) MembershipConfig
askMembershipConfig = askAt readerMembershipConfig'
