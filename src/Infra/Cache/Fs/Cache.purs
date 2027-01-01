module Infra.Cache.Fs.Cache
  ( interpretCache
  , interpretCacheIn
  , deleteExpiredCache
  , deleteExpiredCache_
  , deleteExpiredCacheIn
  , deleteExpiredCacheIfDue
  , deleteExpiredCacheIfDueIn
  , extractExpiresAtMs
  , ensureCacheDir
  , cacheDir
  ) where

import Proem

import Control.Monad.Except as Control.Monad.Except
import Core.Feat.Effect.Cache
  ( CACHE
  , Cache(..)
  , CacheKey
  , CacheNamespace
  , cache'
  , cacheNamespaceDir
  , innerSalt
  , managedCacheNamespaces
  , unCacheKey
  )
import Data.DateTime.Instant (unInstant)
import Data.Either (Either(..))
import Data.Foldable (traverse_)
import Data.Int (toNumber)
import Data.Maybe (Maybe(..))
import Data.Number as Number
import Data.String (Pattern(..), contains)
import Data.String as String
import Data.String.CodeUnits as CodeUnits
import Data.String.Regex as Regex
import Data.String.Regex.Flags (global)
import Data.String.Regex.Unsafe (unsafeRegex)
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple.Nested ((/\))
import Effect.Aff (Aff, attempt, finally)
import Effect.Exception (Error)
import Effect.Now (now)
import Foreign (Foreign)
import Foreign.Object as Object
import Node.Encoding (Encoding(UTF8))
import Node.FS.Aff as FS
import Node.FS.Stats as Stats
import Node.Path as Path
import Run (AFF, EFFECT, Run, interpret, on, send)
import Type.Row (type (+))
import Util.Aff (ʌ')
import Util.Crypto.Hash (xxhash64)
import Util.File.Path (_rootDirAbsolutePath)
import Util.Type.Ulid as Ulid
import Yoga.JSON as JSON

cacheDir :: String
cacheDir = _rootDirAbsolutePath <> "var/api/cache"

gcLockName :: String
gcLockName = ".gc.lock"

gcLastRunFileName :: String
gcLastRunFileName = ".gc.last"

gcStaleLockMs :: Number
gcStaleLockMs = 7200000.0 -- 2 hours

expiresAtJsonKey :: String
expiresAtJsonKey = "\"expiresAtMs\":"

shardHexLength :: Int
shardHexLength = 2

defaultShardBucket :: String
defaultShardBucket = "00"

defaultPrefixDir :: String
defaultPrefixDir = "default"

-- | Managed hierarchy depth under each namespace: <namespace>/<prefix>/<shard>/<entry>.json
maxSweepDepth :: Int
maxSweepDepth = 3

ensureCacheDir :: ∀ fx. Run (EFFECT + AFF + fx) Ɩ
ensureCacheDir = ʌ' do
  ø $ attempt $ FS.mkdir (_rootDirAbsolutePath <> "var")
  ø $ attempt $ FS.mkdir (_rootDirAbsolutePath <> "var/api")
  ø $ attempt $ FS.mkdir cacheDir

type CacheKeyInfixes =
  { payload :: String
  , subject :: String
  , invalidationVersion :: String
  , salt :: String
  }

cacheKeyInfixes :: CacheKeyInfixes
cacheKeyInfixes =
  { payload: "_pld_"
  , subject: "_sub_"
  , invalidationVersion: "_inv_"
  , salt: "_slt_"
  }

type CacheFileLocation =
  { namespaceDir :: String
  , prefixDir :: String
  , shardDir :: String
  , filePath :: String
  }

sanitizePathSegment :: String -> String
sanitizePathSegment segment =
  let
    cleaned = Regex.replace (unsafeRegex "[^A-Za-z0-9_-]+" global) "_" segment
  in
    if cleaned == "" then defaultPrefixDir else cleaned

shardBucket :: String -> String
shardBucket hash =
  let
    bucket = CodeUnits.take shardHexLength hash
  in
    if CodeUnits.length bucket == shardHexLength then bucket else defaultShardBucket

buildCacheLocation :: ∀ fx. String -> CacheKey -> Run (EFFECT + AFF + fx) CacheFileLocation
buildCacheLocation baseDir key = do
  let { namespace, prefix, payload, invalidationVersion, subject } = unCacheKey key
  hash <- ʌ' $ xxhash64 $ JSON.writeJSON payload
  subHash <- case subject of
    Nothing -> η "0"
    Just s -> ʌ' $ xxhash64 $ JSON.writeJSON s
  invHash <- ʌ' $ xxhash64 invalidationVersion
  let
    nsDir = Path.concat [ baseDir, cacheNamespaceDir namespace ]
    pfxDir = Path.concat [ nsDir, sanitizePathSegment prefix ]
    shdDir = Path.concat [ pfxDir, shardBucket hash ]
    keyStr = prefix <> cacheKeyInfixes.payload <> hash <> cacheKeyInfixes.subject <> subHash <> cacheKeyInfixes.invalidationVersion <> invHash <> cacheKeyInfixes.salt <> innerSalt
    filePath = Path.concat [ shdDir, keyStr <> ".json" ]
  η { namespaceDir: nsDir, prefixDir: pfxDir, shardDir: shdDir, filePath }

ensureEntryDirs :: String -> CacheFileLocation -> Aff Ɩ
ensureEntryDirs baseDir loc = do
  ø $ attempt $ FS.mkdir baseDir
  ø $ attempt $ FS.mkdir loc.namespaceDir
  ø $ attempt $ FS.mkdir loc.prefixDir
  ø $ attempt $ FS.mkdir loc.shardDir

type CacheEntry =
  { value :: Foreign
  , expiresAtMs :: Number
  , hashValue :: Foreign
  }

isCacheEntryFileName :: String -> Boolean
isCacheEntryFileName fileName = contains (Pattern cacheKeyInfixes.payload) fileName && contains (Pattern ".json") fileName

isHiddenEntry :: String -> Boolean
isHiddenEntry name = CodeUnits.take 1 name == "."

encodeCacheEntry :: CacheEntry -> Foreign
encodeCacheEntry entry =
  JSON.writeImpl
    $ Object.fromFoldable
        [ "expiresAtMs" /\ JSON.writeImpl entry.expiresAtMs
        , "value" /\ entry.value
        , "hashValue" /\ entry.hashValue
        ]

-- | Fast extraction of `expiresAtMs` from a serialized cache entry without
-- | running a full `JSON.parse` over large cached response payloads.
extractExpiresAtMs :: String -> Maybe Number
extractExpiresAtMs raw = do
  idx <- String.indexOf (Pattern expiresAtJsonKey) raw
  let
    afterKey = String.trim (String.drop (idx + String.length expiresAtJsonKey) raw)
    numStr = CodeUnits.takeWhile isJsonNumberChar afterKey
  Number.fromString numStr
  where
  isJsonNumberChar :: Char -> Boolean
  isJsonNumberChar c =
    (c >= '0' && c <= '9')
      || c == '.'
      || c == '-'
      || c == '+'
      || c == 'e'
      || c == 'E'

readCurrentMs :: Aff Number
readCurrentMs = do
  Milliseconds ms <- unInstant <$> ʌ now
  η ms

sweepCacheFile :: String -> Number -> String -> Aff (Either Error Ɩ)
sweepCacheFile targetDir currentMs fileName =
  -- Only cache entries matching our infix naming belong to this GC.
  if isCacheEntryFileName fileName then
    attempt do
      let filePath = Path.concat [ targetDir, fileName ]
      content <- FS.readTextFile UTF8 filePath
      case extractExpiresAtMs content of
        Just expiresAtMs ->
          when (currentMs > expiresAtMs) (FS.unlink filePath)
        Nothing ->
          case (JSON.readJSON_ content :: Maybe CacheEntry) of
            Nothing -> FS.unlink filePath
            Just { expiresAtMs } ->
              when (currentMs > expiresAtMs) (FS.unlink filePath)
  else
    η (Right ι)

-- | Recursively sweep a managed namespace subtree without calling `stat` on
-- | individual cache entry `.json` files.
sweepManagedDir :: Int -> String -> Number -> Aff Ɩ
sweepManagedDir remainingDepth dir currentMs = do
  entriesErr <- attempt $ FS.readdir dir
  case entriesErr of
    Left _ -> η ι
    Right entries ->
      traverse_ handleEntry entries
  where
  handleEntry :: String -> Aff Ɩ
  handleEntry name =
    if isCacheEntryFileName name then
      ø $ sweepCacheFile dir currentMs name
    else if remainingDepth > 0 && not (isHiddenEntry name) then do
      let subPath = Path.concat [ dir, name ]
      statErr <- attempt $ FS.stat subPath
      case statErr of
        Right st | Stats.isDirectory st ->
          sweepManagedDir (remainingDepth - 1) subPath currentMs
        _ -> η ι
    else
      η ι

-- | Sweep only managed namespaces (`query/`, `auth/`) recursively, without ever
-- | touching root files or unrelated sibling directories such as `fastembed/`.
sweepCacheRoot :: String -> Number -> Aff Ɩ
sweepCacheRoot baseDir currentMs =
  traverse_ sweepNamespace managedCacheNamespaces
  where
  sweepNamespace :: CacheNamespace -> Aff Ɩ
  sweepNamespace ns =
    sweepManagedDir maxSweepDepth (Path.concat [ baseDir, cacheNamespaceDir ns ]) currentMs

deleteExpiredCacheIn :: ∀ fx. String -> Run (EFFECT + AFF + fx) (Either Error (Array Foreign))
deleteExpiredCacheIn dir = do
  dirErr <- ʌ' $ attempt $ FS.readdir dir
  case dirErr of
    Left e -> η $ Left e
    Right _ -> do
      currentMs <- ʌ' readCurrentMs
      ʌ' $ sweepCacheRoot dir currentMs
      η $ Right []

deleteExpiredCache :: ∀ fx. Run (EFFECT + AFF + fx) (Either Error (Array Foreign))
deleteExpiredCache = do
  ensureCacheDir
  deleteExpiredCacheIn cacheDir

deleteExpiredCache_ :: ∀ fx. Run (EFFECT + AFF + fx) Ɩ
deleteExpiredCache_ = ø deleteExpiredCache

-- | Run cache garbage collection at most once per `minIntervalMs` across all
-- | worker replicas using a shared timestamp file and atomic lock directory
-- | kept at the root of `dir` (so purging `query/` never disturbs GC state).
deleteExpiredCacheIfDueIn :: ∀ fx. String -> Number -> Run (EFFECT + AFF + fx) Boolean
deleteExpiredCacheIfDueIn dir minIntervalMs = do
  let
    lockDir = Path.concat [ dir, gcLockName ]
    lastRunFile = Path.concat [ dir, gcLastRunFileName ]
  currentMs <- ʌ' readCurrentMs
  isDue <- ʌ' $ checkDue lastRunFile currentMs minIntervalMs
  if not isDue then
    η false
  else do
    acquired <- ʌ' $ tryAcquireLock lockDir currentMs
    if not acquired then
      η false
    else do
      -- Stamp immediately so recycled workers do not start overlapping sweeps
      -- before the current pass completes.
      ø $ ʌ' $ attempt $ FS.writeTextFile UTF8 lastRunFile (show currentMs)
      ʌ' $ finally (ø $ attempt $ FS.rmdir lockDir) do
        nowMs <- readCurrentMs
        sweepCacheRoot dir nowMs
        doneMs <- readCurrentMs
        ø $ attempt $ FS.writeTextFile UTF8 lastRunFile (show doneMs)
      η true
  where
  checkDue :: String -> Number -> Number -> Aff Boolean
  checkDue lastRunFile currentMs intervalMs = do
    rawErr <- attempt $ FS.readTextFile UTF8 lastRunFile
    case rawErr of
      Left _ -> η true
      Right raw ->
        case Number.fromString (String.trim raw) of
          Just lastMs -> η (currentMs - lastMs >= intervalMs)
          Nothing -> η true

  tryAcquireLock :: String -> Number -> Aff Boolean
  tryAcquireLock lockDir currentMs = do
    mkErr <- attempt $ FS.mkdir lockDir
    case mkErr of
      Right _ -> η true
      Left _ -> do
        statErr <- attempt $ FS.stat lockDir
        case statErr of
          Right st -> do
            let Milliseconds lockMtimeMs = Stats.modifiedTimeMs st
            if currentMs - lockMtimeMs > gcStaleLockMs then do
              ø $ attempt $ FS.rmdir lockDir
              retryErr <- attempt $ FS.mkdir lockDir
              case retryErr of
                Right _ -> η true
                Left _ -> η false
            else
              η false
          Left _ -> η false

deleteExpiredCacheIfDue :: ∀ fx. Number -> Run (EFFECT + AFF + fx) Boolean
deleteExpiredCacheIfDue minIntervalMs = do
  ensureCacheDir
  deleteExpiredCacheIfDueIn cacheDir minIntervalMs

interpretCacheIn
  :: ∀ fx a
   . String
  -> Run (CACHE + EFFECT + AFF + fx) a
  -> Run (EFFECT + AFF + fx) a
interpretCacheIn baseDir = interpret (on cache' handle send)
  where
  handle :: ∀ fx' a'. Cache a' -> Run (EFFECT + AFF + fx') a'
  handle (Get key next) = do
    loc <- buildCacheLocation baseDir key
    fileContentErr <- ʌ' $ attempt $ FS.readTextFile UTF8 loc.filePath
    case fileContentErr of
      Left _ -> η $ next Nothing
      Right content -> case (JSON.readJSON_ content :: Maybe CacheEntry) of
        Nothing -> do
          -- Delete corrupted file
          _ <- ʌ' $ attempt $ FS.unlink loc.filePath
          η $ next Nothing
        Just entry -> do
          currentInstant <- ʌ now
          let
            (Milliseconds currentMs) = unInstant currentInstant
          if currentMs > entry.expiresAtMs then do
            _ <- ʌ' $ attempt $ FS.unlink loc.filePath
            η $ next Nothing
          else do
            case Control.Monad.Except.runExcept (JSON.readImpl entry.value) of
              Left _err -> do
                _ <- ʌ' $ attempt $ FS.unlink loc.filePath
                η $ next Nothing
              Right val ->
                η $ next (Just val)

  handle (Set key ttlSec value next) = do
    loc <- buildCacheLocation baseDir key
    currentInstant <- ʌ now
    let
      (Milliseconds currentMs) = unInstant currentInstant
    ulid <- ʌ Ulid.generateUlid
    let
      -- Append a unique ULID to the tmp file name to prevent race conditions
      -- (e.g. concurrent Set operations overwriting the same .tmp file).
      tmpFilePath = loc.filePath <> "." <> Ulid.toString ulid <> ".tmp"
      expiresAtMs = currentMs + (toNumber ttlSec * 1000.0)
      { payload: keyPayload } = unCacheKey key
      entry = { value, expiresAtMs, hashValue: keyPayload }
      content = JSON.writeJSON (encodeCacheEntry entry)
    _ <- ʌ' $ writeAtomicWithDirFallback baseDir loc tmpFilePath content
    η $ next ι

  writeAtomicWithDirFallback :: String -> CacheFileLocation -> String -> String -> Aff (Either Error Ɩ)
  writeAtomicWithDirFallback rootDir loc tmpFilePath content = do
    firstWrite <- attempt $ FS.writeTextFile UTF8 tmpFilePath content
    writeReady <- case firstWrite of
      Right _ -> η (Right ι)
      Left _ -> do
        ensureEntryDirs rootDir loc
        attempt $ FS.writeTextFile UTF8 tmpFilePath content
    case writeReady of
      Left err -> η (Left err)
      Right _ ->
        -- POSIX atomic rename: ensures readers never observe partial writes.
        attempt $ FS.rename tmpFilePath loc.filePath

interpretCache
  :: ∀ fx a
   . Run (CACHE + EFFECT + AFF + fx) a
  -> Run (EFFECT + AFF + fx) a
interpretCache = interpretCacheIn cacheDir
