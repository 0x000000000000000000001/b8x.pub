module Infra.Projection.Postgres.Semantic
  ( ResolvedEmbeddings
  , SemanticDoc
  , SemanticParts
  , WeightedVector
  , buildSemanticColumnSql
  , chunkTextWords
  , combineWeightedUnits
  , ensureSemanticCacheTable
  , extractSemanticParts
  , extractSemanticText
  , formatVectorLiteral
  , hasSemanticPaths
  , maxSemanticBodyChunks
  , maxSemanticMetaWords
  , maxSemanticTitleWords
  , meanUnitVector
  , purgeStaleEmbeddingCache
  , purgeStaleEmbeddingCacheOlderThanDays
  , resolvePassageEmbeddings
  , resolveQueryEmbeddings
  , semanticBodyChunkWords
  , semanticBodyWeight
  , semanticCacheModelId
  , semanticCacheTableSql
  , semanticCosineCeil
  , semanticCosineFloor
  , semanticMetaWeight
  , semanticMinScoreForExpectation
  , semanticPartsHash
  , semanticTitleWeight
  , similarCosineCeil
  , similarCosineFloor
  , similarMinScoreForExpectation
  , staleEmbeddingCacheRetentionDays
  ) where

import Proem

import Control.Monad.Except (runExcept)
import Core.Mod.Projection.Finder.Expectation.Expectation (Expectation(..))
import Core.Mod.Projection.SearchIndex (IndexPaths, Path)
import Data.Array as Array
import Data.Either (Either(..), hush)
import Data.Foldable (foldM, foldl)
import Data.Map (Map)
import Data.Map as Map
import Data.Maybe (Maybe(..))
import Data.Number as Number
import Data.String (Pattern(..), Replacement(..), replaceAll)
import Data.String as String
import Data.String.Regex as Regex
import Data.String.Regex.Flags (global)
import Data.String.Regex.Unsafe (unsafeRegex)
import Data.Tuple (Tuple(..))
import Foreign (Foreign)
import Foreign as Foreign
import Foreign.Index (readProp)
import Foreign.Object as Object
import Infra.Client.Postgres.Postgres (READER_POSTGRES_EDGE_CLIENT)
import Infra.Client.Postgres.Postgres as Postgres
import Infra.Embed.Embed (EmbedKind(..), embedBatch, embedDim, embedModelId)
import Run (AFF, EFFECT, Run)
import Type.Row (type (+))
import Util.Aff (ʌ')
import Util.Crypto.Hash (sha256)
import Util.Html.Clean.Clean as HtmlClean
import Yoga.JSON (readImpl, writeImpl)

-- | S6 strategy: three-tier weighted assembly into a single unit halfvec(384):
-- | - `title` (semanticA: title) gets 30% weight, keeping sharp title signal undiluted
-- | - `meta` (semanticB + semanticC: books, lead, authors) gets 25% weight
-- | - `bodyChunks` (semanticD: balanced 350-word chunks across the full article,
-- |   up to 6 evenly spaced chunks, mean-pooled and unit-normalized) gets 45% weight
semanticTitleWeight :: Number
semanticTitleWeight = 0.30

semanticMetaWeight :: Number
semanticMetaWeight = 0.25

semanticBodyWeight :: Number
semanticBodyWeight = 0.45

unitWeight :: Number
unitWeight = 1.0

maxSemanticTitleWords :: Int
maxSemanticTitleWords = 60

maxSemanticMetaWords :: Int
maxSemanticMetaWords = 200

semanticBodyChunkWords :: Int
semanticBodyChunkWords = 350

maxSemanticBodyChunks :: Int
maxSemanticBodyChunks = 6

midpointScale :: Int
midpointScale = 2

-- | Max documents embedded per `@Python` RPC + cache flush during projection replay.
-- | Keeps each RPC fast on a 2 vCPU VPS, caps ONNX peak memory (Native.py mini-batches
-- | by length in slices of 4), and checkpoints `search.embedding_cache` every 4 articles
-- | so restarts never discard work.
passageEmbedChunkSize :: Int
passageEmbedChunkSize = 4

chunkArray :: ∀ a. Int -> Array a -> Array (Array a)
chunkArray size xs =
  if size <= 0 || Array.length xs <= size then [ xs ]
  else
    let
      { before, after } = Array.splitAt size xs
    in
      Array.cons before (chunkArray size after)

-- | Cache key includes the assembly strategy so changing weights or chunking
-- | never mixes vectors across incompatible strategies.
semanticCacheModelId :: String
semanticCacheModelId = embedModelId <> ":s6-30-25-45-c6"

-- | Empirical cosine calibration band for Xenova/multilingual-e5-small + S6:
-- | 3-tier + multi-chunk unit pooling shifts the anisotropic cosine cone up by ~+0.020
-- | compared to S5; off-topic noise centers around ~0.818 (p95 ~0.840) and strong matches
-- | live in 0.87..0.92+.
semanticCosineFloor :: Number
semanticCosineFloor = 0.82

semanticCosineCeil :: Number
semanticCosineCeil = 0.92

-- | Translate Core's `Expectation` intent into a normalized [0.0, 1.0] cutoff:
-- | - Strict (`QuickNothing...`): >= 0.55 (raw cosine >= 0.875, high-precision Stage 1)
-- | - Tolerant (`SlowerSomething...`): >= 0.25 (raw cosine >= 0.845, cleanly above noise p95 ~0.840)
semanticMinScoreForExpectation :: Expectation -> Number
semanticMinScoreForExpectation = case _ of
  QuickNothingBetterThanSlowerSomething -> 0.55
  SlowerSomethingBetterThanQuickNothing -> 0.25

-- | Empirical passage-to-passage cosine calibration band for Xenova/multilingual-e5-small + S6:
-- | 3-tier + multi-chunk pooling shifts pairwise cosines up by ~+0.045 (unrelated median ~0.918,
-- | p95 ~0.940); genuinely close pairs live in 0.94..0.98+.
similarCosineFloor :: Number
similarCosineFloor = 0.89

similarCosineCeil :: Number
similarCosineCeil = 1.0

-- | Translate Core's `Expectation` intent for passage-to-passage similarity (`ByValueSimilarToKey`):
-- | - Strict (`QuickNothing...`): >= 0.50 (raw cosine >= 0.945, only close thematic pairs above p95)
-- | - Tolerant (`SlowerSomething...`): >= 0.0 (raw cosine >= 0.89, smoothly ranks nearest articles)
similarMinScoreForExpectation :: Expectation -> Number
similarMinScoreForExpectation = case _ of
  QuickNothingBetterThanSlowerSomething -> 0.50
  SlowerSomethingBetterThanQuickNothing -> 0.0

hasSemanticPaths :: IndexPaths -> Boolean
hasSemanticPaths paths =
  not (Array.null paths.semanticA)
    || not (Array.null paths.semanticB)
    || not (Array.null paths.semanticC)
    || not (Array.null paths.semanticD)

semanticCacheTableSql :: String
semanticCacheTableSql =
  """
  CREATE EXTENSION IF NOT EXISTS vector;
  CREATE SCHEMA IF NOT EXISTS search;
  CREATE TABLE IF NOT EXISTS search.embedding_cache (
      text_hash TEXT NOT NULL,
      model TEXT NOT NULL,
      embedding halfvec($dim) NOT NULL,
      created_at TIMESTAMP NOT NULL DEFAULT (NOW() AT TIME ZONE 'UTC'),
      PRIMARY KEY (text_hash, model)
  );
  """
    # replaceAll (Pattern "$dim") (Replacement (show embedDim))

buildSemanticColumnSql :: String -> String -> String -> IndexPaths -> String
buildSemanticColumnSql sanitizedSchemaName sanitizedTableName fullTableName paths =
  if not (hasSemanticPaths paths) then ""
  else
    """
    ALTER TABLE $fullTableName ADD COLUMN IF NOT EXISTS value_embedding halfvec($dim);
    CREATE INDEX IF NOT EXISTS idx_$sanitizedSchemaName_$sanitizedTableName_value_embedding_hnsw ON $fullTableName USING hnsw (value_embedding halfvec_cosine_ops);
    """
      # replaceAll (Pattern "$fullTableName") (Replacement fullTableName)
      # replaceAll (Pattern "$sanitizedSchemaName") (Replacement sanitizedSchemaName)
      # replaceAll (Pattern "$sanitizedTableName") (Replacement sanitizedTableName)
      # replaceAll (Pattern "$dim") (Replacement (show embedDim))

-- | Grace window before stale embedding cache rows from retired strategies are purged.
-- | Protects rolling deploys and quick rollbacks while preventing unbounded stale growth.
staleEmbeddingCacheRetentionDays :: Int
staleEmbeddingCacheRetentionDays = 7

ensureSemanticCacheTable
  :: ∀ fx
   . Run (READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + fx) Ɩ
ensureSemanticCacheTable = ø $ Postgres.queryCountEdge semanticCacheTableSql []

-- | Remove rows in `search.embedding_cache` belonging to retired strategies (`model <> active`)
-- | once older than `retentionDays`. Safe to call on fresh databases before the table exists.
purgeStaleEmbeddingCacheOlderThanDays
  :: ∀ fx
   . Int
  -> Run (READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + fx) Int
purgeStaleEmbeddingCacheOlderThanDays retentionDays = do
  let
    sql =
      """
      WITH deleted AS (
        DELETE FROM search.embedding_cache
        WHERE model <> $1
          AND created_at < (NOW() AT TIME ZONE 'UTC') - make_interval(days => $2)
        RETURNING 1
      )
      SELECT count(*)::int AS deleted_count FROM deleted
      """
    params = [ writeImpl semanticCacheModelId, writeImpl retentionDays ]
  res <- Postgres.tryQueryEdge sql params
  case res of
    Right rows ->
      case Array.head rows >>= (\row -> hush (runExcept (readProp "deleted_count" row >>= readImpl))) of
        Just n -> η n
        Nothing -> η 0
    Left _ -> η 0

purgeStaleEmbeddingCache
  :: ∀ fx
   . Run (READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + fx) Int
purgeStaleEmbeddingCache = purgeStaleEmbeddingCacheOlderThanDays staleEmbeddingCacheRetentionDays

-- | Format a 384-dim unit vector into a pgvector literal `[v0,v1,...]`.
-- | Returns Nothing if the vector is empty or has an unexpected dimension
-- | (for example under --single-target js fallback where embedBatch returns []).
formatVectorLiteral :: Array Number -> Maybe String
formatVectorLiteral vec =
  if Array.length vec == embedDim then
    Just ("[" <> String.joinWith "," (map show vec) <> "]")
  else
    Nothing

type WeightedVector =
  { weight :: Number
  , vec :: Array Number
  }

normalizeUnit :: Array Number -> Maybe (Array Number)
normalizeUnit vec =
  if Array.length vec /= embedDim then Nothing
  else
    let
      normSq = foldl (\acc x -> acc + x * x) 0.0 vec
      norm = Number.sqrt normSq
    in
      if norm > 0.0 then Just (map (_ / norm) vec) else Nothing

-- | Weighted linear combination of valid 384-dim vectors, re-normalized to unit L2 length.
-- | Missing tiers are omitted by the caller; L2 normalization automatically preserves
-- | exact relative weight proportions among the present tiers.
combineWeightedUnits :: Array WeightedVector -> Maybe (Array Number)
combineWeightedUnits parts =
  if Array.null parts || Array.any (\p -> p.weight <= 0.0 || Array.length p.vec /= embedDim) parts then
    Nothing
  else
    case Array.uncons parts of
      Nothing -> Nothing
      Just { head, tail } ->
        let
          initial = map (_ * head.weight) head.vec
          summed = foldl
            (\acc p -> Array.zipWith (\a x -> a + p.weight * x) acc p.vec)
            initial
            tail
        in
          normalizeUnit summed

-- | Equal-weight mean pooling of valid 384-dim vectors, re-normalized to unit L2 length.
meanUnitVector :: Array (Array Number) -> Maybe (Array Number)
meanUnitVector vecs =
  combineWeightedUnits (map (\vec -> { weight: unitWeight, vec }) vecs)

collapseWhitespace :: String -> String
collapseWhitespace s =
  String.trim (Regex.replace (unsafeRegex "\\s+" global) " " s)

extractStringsAtPath :: Path -> Foreign -> Array String
extractStringsAtPath path json =
  case Array.uncons path of
    Nothing ->
      case runExcept (Foreign.readString json) of
        Right s -> [ s ]
        Left _ ->
          case runExcept (Foreign.readArray json) of
            Right arr -> Array.mapMaybe (\el -> hush (runExcept (Foreign.readString el))) arr
            Left _ -> []
    Just { head, tail } ->
      case runExcept (readImpl json) of
        Left _ -> []
        Right (obj :: Object.Object Foreign) ->
          case Object.lookup head obj of
            Nothing -> []
            Just child -> extractStringsAtPath tail child

truncateToWords :: Int -> String -> String
truncateToWords maxWords s =
  let
    words = Array.filter (_ /= "") (String.split (Pattern " ") s)
  in
    String.joinWith " " (Array.take maxWords words)

-- | Select at most `maxCount` evenly spaced items, always preserving the first
-- | and last elements when downsampling (`maxCount >= 2`).
pickEvenlySpaced :: ∀ a. Int -> Array a -> Array a
pickEvenlySpaced maxCount xs =
  let
    total = Array.length xs
  in
    if maxCount <= 0 || total == 0 then []
    else if total <= maxCount then xs
    else if maxCount == 1 then Array.take 1 xs
    else
      let
        span = maxCount - 1
        denom = span * midpointScale
        indices = Array.range 0 span <#> \i ->
          (i * (total - 1) * midpointScale + span) / denom
      in
        Array.mapMaybe (Array.index xs) indices

-- | Partition text into balanced contiguous chunks of at most `maxChunkWords` words
-- | (avoiding noisy short tail fragments), then select up to `maxChunks` evenly
-- | spaced chunks covering start, middle, and end of long documents.
chunkTextWords :: Int -> Int -> String -> Array String
chunkTextWords maxChunkWords maxChunks s =
  if maxChunkWords <= 0 || maxChunks <= 0 then []
  else
    let
      words = Array.filter (_ /= "") (String.split (Pattern " ") s)
      totalWords = Array.length words
    in
      if totalWords == 0 then []
      else
        let
          numChunks = (totalWords + maxChunkWords - 1) / maxChunkWords
          allChunks = Array.range 0 (numChunks - 1) <#> \k ->
            let
              start = (k * totalWords) / numChunks
              end = ((k + 1) * totalWords) / numChunks
            in
              String.joinWith " " (Array.slice start end words)
        in
          pickEvenlySpaced maxChunks allChunks

extractPathsRawText :: Array Path -> Foreign -> String
extractPathsRawText paths json =
  let
    rawChunks = paths >>= \p -> extractStringsAtPath p json
    cleanChunks =
      rawChunks
        <#> (HtmlClean.clean true ▷ collapseWhitespace)
        # Array.filter (_ /= "")
  in
    String.joinWith ". " cleanChunks

extractPathsText :: Int -> Array Path -> Foreign -> String
extractPathsText maxWords paths json =
  truncateToWords maxWords (extractPathsRawText paths json)

type SemanticParts =
  { title :: String
  , meta :: String
  , bodyChunks :: Array String
  }

isSemanticPartsEmpty :: SemanticParts -> Boolean
isSemanticPartsEmpty { title, meta, bodyChunks } =
  title == "" && meta == "" && Array.null bodyChunks

-- | Split semantic fields into three tiers:
-- | - `title`: A (title), capped at 60 words (30% weight)
-- | - `meta`: B + C (books, lead, authors), capped at 200 words (25% weight)
-- | - `bodyChunks`: D (article content), up to 6 balanced 350-word chunks across the full text (45% weight)
extractSemanticParts :: IndexPaths -> Foreign -> SemanticParts
extractSemanticParts paths json =
  { title: extractPathsText maxSemanticTitleWords paths.semanticA json
  , meta: extractPathsText maxSemanticMetaWords (paths.semanticB <> paths.semanticC) json
  , bodyChunks: chunkTextWords semanticBodyChunkWords maxSemanticBodyChunks (extractPathsRawText paths.semanticD json)
  }

semanticPartsHash :: SemanticParts -> Maybe String
semanticPartsHash parts@{ title, meta, bodyChunks } =
  if isSemanticPartsEmpty parts then Nothing
  else Just (sha256 (title <> "\x00" <> meta <> "\x00" <> String.joinWith "\x1F" bodyChunks))

-- | Flat text view (useful for debugging / diagnostics).
extractSemanticText :: IndexPaths -> Foreign -> String
extractSemanticText paths json =
  let
    { title, meta, bodyChunks } = extractSemanticParts paths json
    segments = Array.filter (_ /= "") ([ title, meta ] <> bodyChunks)
  in
    String.joinWith ". " segments

type SemanticDoc =
  { hash :: String
  , parts :: SemanticParts
  }

type ResolvedEmbeddings =
  { embeddings :: Map String String
  , cacheHits :: Int
  , computed :: Int
  }

type PackedSlot =
  { hash :: String
  , titleIdx :: Maybe Int
  , metaIdx :: Maybe Int
  , bodyStartIdx :: Int
  , bodyCount :: Int
  }

-- | Look up `search.embedding_cache` in one query, compute only cache misses in
-- | chunked `@Python` batches (assembling 30% title + 25% meta + 45% mean-pooled
-- | body chunks into one unit vector), and persist new embeddings back to the cache.
resolvePassageEmbeddings
  :: ∀ fx
   . Array SemanticDoc
  -> Run (READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + fx) ResolvedEmbeddings
resolvePassageEmbeddings docs = do
  let
    uniqueMap :: Map String SemanticParts
    uniqueMap = foldl
      ( \acc d ->
          if isSemanticPartsEmpty d.parts then acc
          else Map.insert d.hash d.parts acc
      )
      Map.empty
      docs

    uniqueEntries :: Array (Tuple String SemanticParts)
    uniqueEntries = Map.toUnfoldable uniqueMap

  if Array.null uniqueEntries then
    η { embeddings: Map.empty, cacheHits: 0, computed: 0 }
  else do
    let
      hashes = map (\(Tuple h _) -> h) uniqueEntries
      placeholders = Array.mapWithIndex (\i _ -> "$" <> show (i + 2)) hashes
      lookupSql =
        "SELECT text_hash, embedding::text AS embedding FROM search.embedding_cache WHERE model = $1 AND text_hash IN ("
          <> String.joinWith ", " placeholders
          <> ")"
      lookupParams = [ writeImpl semanticCacheModelId ] <> map writeImpl hashes

    cachedRows <- do
      resOrErr <- Postgres.tryQueryEdge lookupSql lookupParams
      case resOrErr of
        Right rows -> η rows
        Left _ -> do
          ensureSemanticCacheTable
          Postgres.queryEdge lookupSql lookupParams

    let
      cachedMap :: Map String String
      cachedMap = foldl
        ( \acc row ->
            case runExcept (Tuple <$> (readProp "text_hash" row >>= readImpl) <*> (readProp "embedding" row >>= readImpl)) of
              Right (Tuple h emb) -> Map.insert h emb acc
              Left _ -> acc
        )
        Map.empty
        cachedRows

      misses :: Array (Tuple String SemanticParts)
      misses = Array.filter (\(Tuple h _) -> not (Map.member h cachedMap)) uniqueEntries

    if Array.null misses then
      η { embeddings: cachedMap, cacheHits: Map.size cachedMap, computed: 0 }
    else do
      let
        embedChunk
          :: { accMap :: Map String String, computed :: Int }
          -> Array (Tuple String SemanticParts)
          -> Run (READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + fx) { accMap :: Map String String, computed :: Int }
        embedChunk state chunkDocs = do
          -- Pack all non-empty title, meta, and body chunks in this sub-batch into ONE RPC call.
          let
            packed :: { texts :: Array String, slots :: Array PackedSlot }
            packed = foldl
              ( \st (Tuple h p) ->
                  let
                    Tuple texts1 mTitleIdx =
                      if p.title == "" then Tuple st.texts Nothing
                      else Tuple (Array.snoc st.texts p.title) (Just (Array.length st.texts))
                    Tuple texts2 mMetaIdx =
                      if p.meta == "" then Tuple texts1 Nothing
                      else Tuple (Array.snoc texts1 p.meta) (Just (Array.length texts1))
                    bodyStartIdx = Array.length texts2
                    bodyCount = Array.length p.bodyChunks
                    texts3 = texts2 <> p.bodyChunks
                  in
                    { texts: texts3
                    , slots: Array.snoc st.slots
                        { hash: h
                        , titleIdx: mTitleIdx
                        , metaIdx: mMetaIdx
                        , bodyStartIdx
                        , bodyCount
                        }
                    }
              )
              { texts: [], slots: [] }
              chunkDocs

          rawVectors <- ʌ' $ embedBatch EmbedPassage packed.texts

          let
            combineSlot :: PackedSlot -> Maybe (Tuple String String)
            combineSlot slot =
              let
                titlePart :: Maybe WeightedVector
                titlePart =
                  slot.titleIdx
                    >>= Array.index rawVectors
                    <#> \vec -> { weight: semanticTitleWeight, vec }

                metaPart :: Maybe WeightedVector
                metaPart =
                  slot.metaIdx
                    >>= Array.index rawVectors
                    <#> \vec -> { weight: semanticMetaWeight, vec }

                bodyPart :: Maybe WeightedVector
                bodyPart =
                  if slot.bodyCount <= 0 then Nothing
                  else
                    let
                      rawBodyVecs = Array.slice slot.bodyStartIdx (slot.bodyStartIdx + slot.bodyCount) rawVectors
                    in
                      if Array.length rawBodyVecs /= slot.bodyCount then Nothing
                      else meanUnitVector rawBodyVecs <#> \vec -> { weight: semanticBodyWeight, vec }

                expectedTiers =
                  (case slot.titleIdx of
                    Just _ -> 1
                    Nothing -> 0)
                    + (case slot.metaIdx of
                        Just _ -> 1
                        Nothing -> 0)
                    + (if slot.bodyCount > 0 then 1 else 0)

                presentTiers = Array.catMaybes [ titlePart, metaPart, bodyPart ]
                mVec =
                  if Array.length presentTiers /= expectedTiers then Nothing
                  else combineWeightedUnits presentTiers
              in
                mVec >>= formatVectorLiteral <#> \lit -> Tuple slot.hash lit

            newPairs :: Array (Tuple String String)
            newPairs = Array.mapMaybe combineSlot packed.slots

          unless (Array.null newPairs) do
            let
              valueClauses = Array.mapWithIndex
                ( \i _ ->
                    let
                      base = i * 3
                    in
                      "($" <> show (base + 1) <> ", $" <> show (base + 2) <> ", $" <> show (base + 3) <> "::halfvec)"
                )
                newPairs
              insertSql =
                "INSERT INTO search.embedding_cache (text_hash, model, embedding) VALUES "
                  <> String.joinWith ", " valueClauses
                  <> " ON CONFLICT (text_hash, model) DO NOTHING"
              insertParams = newPairs >>= \(Tuple h lit) ->
                [ writeImpl h, writeImpl semanticCacheModelId, writeImpl lit ]
            ø $ Postgres.queryCountEdge insertSql insertParams

          let
            accMap' = foldl (\acc (Tuple h lit) -> Map.insert h lit acc) state.accMap newPairs

          η { accMap: accMap', computed: state.computed + Array.length newPairs }

      finalState <- foldM embedChunk { accMap: cachedMap, computed: 0 } (chunkArray passageEmbedChunkSize misses)
      η { embeddings: finalState.accMap, cacheHits: Map.size cachedMap, computed: finalState.computed }

-- | Pre-compute query embeddings for a batch of unique trimmed query strings
-- | in a single `@Python` call (backed by Native.py's LRU cache for repeated queries).
resolveQueryEmbeddings
  :: ∀ fx
   . Array String
  -> Run (EFFECT + AFF + fx) (Map String String)
resolveQueryEmbeddings rawQueries = do
  let
    uniqueQueries = Array.nub (Array.filter (_ /= "") (map String.trim rawQueries))
  if Array.null uniqueQueries then
    η Map.empty
  else do
    vecs <- ʌ' $ embedBatch EmbedQuery uniqueQueries
    let
      pairs = Array.mapMaybe
        ( \(Tuple q v) ->
            formatVectorLiteral v <#> \lit -> Tuple q lit
        )
        (Array.zip uniqueQueries vecs)
    η (Map.fromFoldable pairs)
