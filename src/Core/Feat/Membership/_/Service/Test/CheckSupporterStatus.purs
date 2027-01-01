module Core.Feat.Membership.Service.Test.CheckSupporterStatus where

import Proem

import Core.Feat.Membership.Service.CheckSupporterStatus
  ( isCollaboratorEmail
  , isDonationHistoryActive
  , minAnnualSupportAmountCents
  , minSupportAmountCents
  )
import Core.Mod.Email.Email as Email
import Core.Mod.Time.Instant (Instant(..))
import Data.DateTime.Instant as DateTimeInstant
import Data.Maybe (fromMaybe)
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff)
import Test.Spec (SpecT, describe, it)
import Test.Util.Assert ((=?))

fullModuleName :: String
fullModuleName = "Core.Feat.Membership.Service.Test.CheckSupporterStatus"

baseTimestampMs :: Number
baseTimestampMs = 1798588800000.0

oneDayMs :: Number
oneDayMs = 24.0 * 60.0 * 60.0 * 1000.0

mkInstant :: Number -> Instant
mkInstant ms = Instant (fromMaybe bottom (DateTimeInstant.instant (Milliseconds ms)))

spec :: SpecT Aff Ɩ Aff Ɩ
spec = describe fullModuleName do
  it "evaluates the 4 EUR / 35-day and 50 EUR / 370-day rolling supporter thresholds accurately" do
    -- Empty history or below 400 cents does not qualify.
    isDonationHistoryActive baseTimestampMs [] =? false
    isDonationHistoryActive baseTimestampMs
      [ { amount: minSupportAmountCents - 1, date: mkInstant (baseTimestampMs - oneDayMs) } ]
      =? false

    -- Exact 400 cents within 35 days qualifies.
    isDonationHistoryActive baseTimestampMs
      [ { amount: minSupportAmountCents, date: mkInstant (baseTimestampMs - 10.0 * oneDayMs) } ]
      =? true

    -- Cumulative donations reaching 400 cents within 35 days qualify.
    isDonationHistoryActive baseTimestampMs
      [ { amount: 200, date: mkInstant (baseTimestampMs - 20.0 * oneDayMs) }
      , { amount: 200, date: mkInstant (baseTimestampMs - 5.0 * oneDayMs) }
      ]
      =? true

    -- Donations below 50 EUR and older than 35 days do not qualify.
    isDonationHistoryActive baseTimestampMs
      [ { amount: 1000, date: mkInstant (baseTimestampMs - 36.0 * oneDayMs) } ]
      =? false

    -- Mixed history below both thresholds (300 < 400 in 35d, 1300 < 5000 in 370d) does not qualify.
    isDonationHistoryActive baseTimestampMs
      [ { amount: 1000, date: mkInstant (baseTimestampMs - 40.0 * oneDayMs) }
      , { amount: 300, date: mkInstant (baseTimestampMs - 2.0 * oneDayMs) }
      ]
      =? false

    -- Annual threshold: 49.99 EUR at 60 days does not qualify.
    isDonationHistoryActive baseTimestampMs
      [ { amount: minAnnualSupportAmountCents - 1, date: mkInstant (baseTimestampMs - 60.0 * oneDayMs) } ]
      =? false

    -- Annual threshold: exact 50 EUR at 60 days and at 365 days qualifies.
    isDonationHistoryActive baseTimestampMs
      [ { amount: minAnnualSupportAmountCents, date: mkInstant (baseTimestampMs - 60.0 * oneDayMs) } ]
      =? true
    isDonationHistoryActive baseTimestampMs
      [ { amount: minAnnualSupportAmountCents, date: mkInstant (baseTimestampMs - 365.0 * oneDayMs) } ]
      =? true

    -- Annual threshold: cumulative donations reaching 50 EUR within 370 days qualify.
    isDonationHistoryActive baseTimestampMs
      [ { amount: 2500, date: mkInstant (baseTimestampMs - 200.0 * oneDayMs) }
      , { amount: 2500, date: mkInstant (baseTimestampMs - 50.0 * oneDayMs) }
      ]
      =? true

    -- Annual threshold: 50 EUR older than 370 days is expired.
    isDonationHistoryActive baseTimestampMs
      [ { amount: minAnnualSupportAmountCents, date: mkInstant (baseTimestampMs - 371.0 * oneDayMs) } ]
      =? false

  it "matches collaborator emails case-insensitively and trims surrounding whitespace" do
    let allowlist = [ "olivpv@gmail.com", "  Pauline.Toulet@insas.be " ]
    isCollaboratorEmail allowlist (Email.unsafeFromString "olivpv@gmail.com") =? true
    isCollaboratorEmail allowlist (Email.unsafeFromString "OLIVPV@GMAIL.COM") =? true
    isCollaboratorEmail allowlist (Email.unsafeFromString "pauline.toulet@insas.be") =? true
    isCollaboratorEmail allowlist (Email.unsafeFromString "reader@example.com") =? false
    isCollaboratorEmail [] (Email.unsafeFromString "olivpv@gmail.com") =? false
