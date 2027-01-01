module Infra.Cache.Fs.Test.Cache where

import Proem

import Core.Feat.Effect.Cache (CacheNamespace(..))
import Core.Feat.Effect.Cache as Cache
import Data.Array as Array
import Data.DateTime.Instant (unInstant)
import Data.Either (isLeft, isRight)
import Data.Maybe (Maybe(..))
import Data.String.CodeUnits as CodeUnits
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff, attempt, bracket)
import Effect.Now (now)
import Foreign (Foreign)
import Infra.Cache.Fs.Cache (deleteExpiredCacheIfDueIn, extractExpiresAtMs, interpretCacheIn)
import Node.Encoding (Encoding(UTF8))
import Node.FS.Aff as FS
import Node.Path as Path
import Run (runBaseAff')
import Test.Spec (SpecT, describe, it)
import Test.Util.Assert ((=?))
import Util.Type.String.ToString (toString)
import Util.Type.Ulid (generateUlid)

fullModuleName :: String
fullModuleName = "Infra.Cache.Fs.Test.Cache"

oneHourMs :: Number
oneHourMs = 3600000.0

futureOffsetMs :: Number
futureOffsetMs = 600000.0

pastOffsetMs :: Number
pastOffsetMs = 600000.0

sampleTtlSec :: Int
sampleTtlSec = 600

expectedShardLen :: Int
expectedShardLen = 2

withTempCacheDir :: ∀ a. (String -> Aff a) -> Aff a
withTempCacheDir action = do
  ulid <- ʌ generateUlid
  let dir = "/tmp/b8x-cache-gc-test-" <> toString ulid
  bracket
    (FS.mkdir dir)
    (κ $ ø $ attempt $ FS.rm' dir { force: true, maxRetries: 1, recursive: true, retryDelay: 10 })
    (κ $ action dir)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = describe fullModuleName do
  it "extracts expiresAtMs directly from serialized cache payloads without full JSON decode" do
    extractExpiresAtMs "{\"expiresAtMs\":1798566000000,\"value\":{\"big\":true}}" =? Just 1798566000000.0
    extractExpiresAtMs "{\"value\":{\"title\":\"Books\"},\"expiresAtMs\": 1798566123456.5,\"hashValue\":{}}" =? Just 1798566123456.5
    extractExpiresAtMs "{\"value\":\"no-expiry\"}" =? Nothing
    extractExpiresAtMs "not valid json" =? Nothing

  it "stores query and auth cache entries under sharded namespace folders and round-trips values" do
    withTempCacheDir \dir -> do
      let
        qKey = Cache.cacheKey CacheQuery "GetArticle" { slug: "menaces-sur-le-cloud" } "v1" (Nothing :: Maybe Foreign)
        aKey = Cache.cacheKey CacheAuth "refresh_token" "tok-abc-123" "" (Nothing :: Maybe Foreign)

      readBack <- runBaseAff' $ interpretCacheIn dir do
        Cache.set qKey sampleTtlSec { title: "Menaces sur le cloud" }
        Cache.set aKey sampleTtlSec { email: "reader@books.fr" }
        qVal :: Maybe { title :: String } <- Cache.get qKey
        aVal :: Maybe { email :: String } <- Cache.get aKey
        η { qVal, aVal }

      readBack.qVal =? Just { title: "Menaces sur le cloud" }
      readBack.aVal =? Just { email: "reader@books.fr" }

      -- Verify expected hierarchy: query/GetArticle/<2-char-shard>/*.json and auth/refresh_token/<2-char-shard>/*.json
      qShards <- FS.readdir (Path.concat [ dir, "query", "GetArticle" ])
      aShards <- FS.readdir (Path.concat [ dir, "auth", "refresh_token" ])
      Array.length qShards =? 1
      Array.length aShards =? 1
      (Array.head qShards <#> CodeUnits.length) =? Just expectedShardLen
      (Array.head aShards <#> CodeUnits.length) =? Just expectedShardLen

  it "sweeps expired and corrupt entries recursively across query/auth while preserving fastembed, root files, and throttling" do
    withTempCacheDir \dir -> do
      Milliseconds nowMs <- unInstant <$> ʌ now
      let
        queryShard = Path.concat [ dir, "query", "GetArticle", "ab" ]
        authShard = Path.concat [ dir, "auth", "magic_link", "cd" ]
        fastembedDir = Path.concat [ dir, "fastembed" ]

        expiredQueryFile = Path.concat [ queryShard, "GetArticle_pld_ab12_sub_0_inv_1_slt_2.json" ]
        validQueryFile = Path.concat [ queryShard, "GetArticle_pld_ab99_sub_0_inv_1_slt_2.json" ]
        corruptAuthFile = Path.concat [ authShard, "magic_link_pld_cd00_sub_0_inv_1_slt_2.json" ]
        fastembedModelFile = Path.concat [ fastembedDir, "model_pld_untouched.json" ]
        otherRootFile = Path.concat [ dir, "model_mirror_hash.json" ]
        lockDir = Path.concat [ dir, ".gc.lock" ]
        lastFile = Path.concat [ dir, ".gc.last" ]

      FS.mkdir (Path.concat [ dir, "query" ])
      FS.mkdir (Path.concat [ dir, "query", "GetArticle" ])
      FS.mkdir queryShard
      FS.mkdir (Path.concat [ dir, "auth" ])
      FS.mkdir (Path.concat [ dir, "auth", "magic_link" ])
      FS.mkdir authShard
      FS.mkdir fastembedDir

      FS.writeTextFile UTF8 expiredQueryFile ("{\"expiresAtMs\":" <> show (nowMs - pastOffsetMs) <> ",\"value\":{}}")
      FS.writeTextFile UTF8 validQueryFile ("{\"expiresAtMs\":" <> show (nowMs + futureOffsetMs) <> ",\"value\":{\"ok\":true}}")
      FS.writeTextFile UTF8 corruptAuthFile "{corrupt"
      FS.writeTextFile UTF8 fastembedModelFile "{not-cache-must-survive"
      FS.writeTextFile UTF8 otherRootFile "{\"hash\":\"abc\"}"

      ranFirst <- runBaseAff' (deleteExpiredCacheIfDueIn dir oneHourMs)
      ranFirst =? true

      -- Expired/corrupt entries across query/ and auth/ removed.
      (isLeft <$> attempt (FS.stat expiredQueryFile)) >>= (_ =? true)
      (isLeft <$> attempt (FS.stat corruptAuthFile)) >>= (_ =? true)

      -- Valid entries, fastembed subtree, and root files preserved.
      (isRight <$> attempt (FS.stat validQueryFile)) >>= (_ =? true)
      (isRight <$> attempt (FS.stat fastembedModelFile)) >>= (_ =? true)
      (isRight <$> attempt (FS.stat otherRootFile)) >>= (_ =? true)

      -- GC state lives at root: lock released, timestamp written.
      (isLeft <$> attempt (FS.stat lockDir)) >>= (_ =? true)
      (isRight <$> attempt (FS.stat lastFile)) >>= (_ =? true)

      -- Immediate second call within the 1-hour interval is skipped in O(1).
      ranSecond <- runBaseAff' (deleteExpiredCacheIfDueIn dir oneHourMs)
      ranSecond =? false

      -- Active lock prevents concurrent overlap even when interval is 0.
      FS.mkdir lockDir
      ranWhileLocked <- runBaseAff' (deleteExpiredCacheIfDueIn dir 0.0)
      ranWhileLocked =? false
      FS.rmdir lockDir
