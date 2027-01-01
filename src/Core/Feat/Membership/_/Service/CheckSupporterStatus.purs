module Core.Feat.Membership.Service.CheckSupporterStatus
  ( minSupportAmountCents
  , supportWindowDays
  , supportWindowMs
  , minAnnualSupportAmountCents
  , annualSupportWindowDays
  , annualSupportWindowMs
  , isCollaboratorEmail
  , isDonationHistoryActive
  , neededAccountEventsFilter
  , neededDonationEventsFilter
  , checkUserSupporterStatus
  , checkUserSupporterStatus_
  , checkSupporterStatus
  ) where

import Proem

import Core.Event.Event (Event(..), LoadedEvent)
import Core.Event.EventStore (EVENT_STORE, loadEvents)
import Core.Event.Filter (Filter, by)
import Core.Event.UserDonated.UserDonated (UserDonated)
import Core.Feat.Effect.Generate (GENERATE, now)
import Core.Feat.Effect.MembershipConfig (READER_MEMBERSHIP_CONFIG, askMembershipConfig)
import Core.Feat.Membership.Message.Command.ChangeUserEmail.Filter as ChangeUserEmail
import Core.Feat.Membership.Message.Command.ChangeUserEmail.Play as ChangeUserEmail
import Core.Mod.Email.Email (Email)
import Core.Mod.Time.Instant (Instant(..))
import Core.Mod.Trace.Subject (Subject(..))
import Core.Mod.Trace.Trace (READER_TRACE, askSubject)
import Core.Mod.User.Id.Id (UserId)
import Core.Mod.User.State as User
import Data.Array as Array
import Data.DateTime.Instant (unInstant)
import Data.Foldable (foldl)
import Data.Maybe (Maybe(..))
import Data.String as String
import Data.Time.Duration (Milliseconds(..))
import Run (Run)
import Type.Row (type (+))
import Util.Type.String.ToString (toString)

-- | Minimum cumulative amount, in cents, donated over the rolling monthly window
-- | (30 days + 5-day grace) for a reader to qualify as an active supporter.
minSupportAmountCents :: Int
minSupportAmountCents = 400

supportWindowDays :: Number
supportWindowDays = 35.0

supportWindowMs :: Number
supportWindowMs = supportWindowDays * 24.0 * 60.0 * 60.0 * 1000.0

-- | Minimum cumulative amount, in cents, donated over the rolling annual window
-- | (365 days + 5-day grace) for a one-off or cumulative annual donor to qualify.
minAnnualSupportAmountCents :: Int
minAnnualSupportAmountCents = 5000

annualSupportWindowDays :: Number
annualSupportWindowDays = 370.0

annualSupportWindowMs :: Number
annualSupportWindowMs = annualSupportWindowDays * 24.0 * 60.0 * 60.0 * 1000.0

-- | Pure check of whether an email belongs to the server-side collaborator allowlist
-- | (case-insensitive and whitespace-trimmed).
isCollaboratorEmail :: Array String -> Email -> Boolean
isCollaboratorEmail collaboratorEmails email =
  let
    normalize = String.trim ▷ String.toLower
    target = normalize (toString email)
  in
    Array.any (\allowed -> normalize allowed == target) collaboratorEmails

-- | Pure evaluation of whether a donation history meets the active supporter threshold:
-- | either >= 4 EUR within the last 35 days, or >= 50 EUR within the last 370 days.
isDonationHistoryActive :: Number -> Array { amount :: Int, date :: Instant } -> Boolean
isDonationHistoryActive currentMs history =
  let
    totalWithin windowMs =
      Array.foldl
        ( \acc d ->
            let
              Milliseconds dMs = unInstant (let (Instant inst) = d.date in inst)
            in
              if currentMs - dMs <= windowMs then acc + d.amount else acc
        )
        0
        history
  in
    totalWithin supportWindowMs >= minSupportAmountCents
      || totalWithin annualSupportWindowMs >= minAnnualSupportAmountCents

neededAccountEventsFilter :: UserId -> Filter
neededAccountEventsFilter = ChangeUserEmail.filter'

neededDonationEventsFilter :: Email -> Filter
neededDonationEventsFilter = by @UserDonated @"thirdPartyEmail"

extractDonation :: LoadedEvent -> Maybe { amount :: Int, date :: Instant }
extractDonation { event } = case event of
  UserDonated { amount, donatedAt } -> Just { amount, date: donatedAt }
  _ -> Nothing

-- | Pure supporter check from pre-loaded account and donation events.
checkUserSupporterStatus_ :: Number -> Array LoadedEvent -> Array LoadedEvent -> Boolean
checkUserSupporterStatus_ currentMs accountEvents donationEvents =
  case foldl ChangeUserEmail.play User.NotRegisteredYet accountEvents of
    User.Registered _ ->
      isDonationHistoryActive currentMs (Array.mapMaybe extractDonation donationEvents)
    _ -> false

-- | Check whether a user has active supporter status directly from the EventStore
-- | (no cross-query projection coupling and zero projection lag).
checkUserSupporterStatus
  :: ∀ fx
   . UserId
  -> Run (EVENT_STORE + GENERATE + READER_MEMBERSHIP_CONFIG + fx) Boolean
checkUserSupporterStatus userId = do
  accountEvents <- loadEvents (neededAccountEventsFilter userId)
  case foldl ChangeUserEmail.play User.NotRegisteredYet accountEvents of
    User.Registered email -> do
      { collaboratorEmails } <- askMembershipConfig
      if isCollaboratorEmail collaboratorEmails email then
        η true
      else do
        donationEvents <- loadEvents (neededDonationEventsFilter email)
        currentMs <- now
        η (isDonationHistoryActive currentMs (Array.mapMaybe extractDonation donationEvents))
    _ -> η false

-- | Check whether the current request subject qualifies for full supporter access
-- | (collaborator allowlist, active donor >= 4 EUR / 35 days or >= 50 EUR / 370 days, or internal trusted caller).
checkSupporterStatus
  :: ∀ fx
   . Run (EVENT_STORE + GENERATE + READER_TRACE + READER_MEMBERSHIP_CONFIG + fx) Boolean
checkSupporterStatus = do
  mSubject <- askSubject
  case mSubject of
    Just (IdentifiedUiHuman { userId }) -> checkUserSupporterStatus userId
    Just CliAdmin -> η true
    Just (InnerSystem _) -> η true
    Just (InitialMigration _) -> η true
    _ -> η false
