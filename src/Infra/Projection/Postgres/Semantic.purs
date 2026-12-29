module Infra.Projection.Postgres.Semantic
  ( ResolvedEmbeddings
  , SemanticDoc
  , SemanticParts
  , buildSemanticColumnSql
  , combineWeightedUnit
  , ensureSemanticCacheTable
  , extractSemanticParts
  , extractSemanticText
  , formatVectorLiteral
  , hasSemanticPaths
  , maxSemanticBodyWords
  , maxSemanticHeadWords
  , resolvePassageEmbeddings
  , resolveQueryEmbeddings
  , semanticBodyWeight
  , semanticCacheModelId
  , semanticCacheTableSql
  , semanticCosineCeil
  , semanticCosineFloor
  , semanticHeadWeight
  , semanticMinScoreForExpectation
  , semanticPartsHash
  , similarCosineCeil
  , similarCosineFloor
  , similarMinScoreForExpectation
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

-- | S5 strategy: head (A+B+C: title, books, lead, author) gets 55% weight
-- | and body (D: article content) gets 45% weight, combined into one unit vector.
semanticHeadWeight :: Number
semanticHeadWeight = 0.55

semanticBodyWeight :: Number
semanticBodyWeight = 0.45

maxSemanticHeadWords :: Int
maxSemanticHeadWords = 200

maxSemanticBodyWords :: Int
maxSemanticBodyWords = 400

-- | Max documents embedded per `@Python` RPC + cache flush during projection replay.
-- | Keeps each RPC fast on a 2 vCPU VPS, caps ONNX peak memory, and checkpoints
-- | `search.embedding_cache` every 4 articles so restarts never discard work.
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

-- | Cache key includes the assembly strategy so changing weights never mixes
-- | vectors across incompatible strategies.
semanticCacheModelId :: String
semanticCacheModelId = embedModelId <> ":s5-55-45"

-- | Empirical cosine calibration band for Xenova/multilingual-e5-small + S5:
-- | off-topic noise tops around ~0.814; strong matches live in 0.84..0.90+.
semanticCosineFloor :: Number
semanticCosineFloor = 0.80

semanticCosineCeil :: Number
semanticCosineCeil = 0.90

-- | Translate Core's `Expectation` intent into a normalized [0.0, 1.0] cutoff:
-- | - Strict (`QuickNothing...`): >= 0.55 (raw cosine >= 0.855, high-precision Stage 1)
-- | - Tolerant (`SlowerSomething...`): >= 0.25 (raw cosine >= 0.825, cleanly above noise ~0.819)
semanticMinScoreForExpectation :: Expectation -> Number
semanticMinScoreForExpectation = case _ of
  QuickNothingBetterThanSlowerSomething -> 0.55
  SlowerSomethingBetterThanQuickNothing -> 0.25

-- | Empirical passage-to-passage cosine calibration band for Xenova/multilingual-e5-small + S5:
-- | unrelated literary reviews sit around ~0.88..0.90; genuinely close pairs live in 0.92..0.98+.
similarCosineFloor :: Number
similarCosineFloor = 0.85

similarCosineCeil :: Number
similarCosineCeil = 1.0

-- | Translate Core's `Expectation` intent for passage-to-passage similarity (`ByValueSimilarToKey`):
-- | - Strict (`QuickNothing...`): >= 0.45 (raw cosine >= 0.9175, only close thematic pairs)
-- | - Tolerant (`SlowerSomething...`): >= 0.0 (raw cosine >= 0.85, smoothly ranks nearest articles)
similarMinScoreForExpectation :: Expectation -> Number
similarMinScoreForExpectation = case _ of
  QuickNothingBetterThanSlowerSomething -> 0.45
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

ensureSemanticCacheTable
  :: ∀ fx
   . Run (READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + fx) Ɩ
ensureSemanticCacheTable = ø $ Postgres.queryCountEdge semanticCacheTableSql []

-- | Format a 384-dim unit vector into a pgvector literal `[v0,v1,...]`.
-- | Returns Nothing if the vector is empty or has an unexpected dimension
-- | (for example under --single-target js fallback where embedBatch returns []).
formatVectorLiteral :: Array Number -> Maybe String
formatVectorLiteral vec =
  if Array.length vec == embedDim then
    Just ("[" <> String.joinWith "," (map show vec) <> "]")
  else
    Nothing

-- | Weighted linear combination of two vectors, re-normalized to unit L2 length.
combineWeightedUnit :: Number -> Array Number -> Number -> Array Number -> Array Number
combineWeightedUnit w1 v1 w2 v2 =
  if Array.length v1 /= embedDim || Array.length v2 /= embedDim then []
  else
    let
      raw = Array.zipWith (\a b -> w1 * a + w2 * b) v1 v2
      normSq = foldl (\acc x -> acc + x * x) 0.0 raw
      norm = Number.sqrt normSq
    in
      if norm > 0.0 then map (_ / norm) raw else []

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

extractPathsText :: Int -> Array Path -> Foreign -> String
extractPathsText maxWords paths json =
  let
    rawChunks = paths >>= \p -> extractStringsAtPath p json
    cleanChunks =
      rawChunks
        <#> (HtmlClean.clean true ▷ collapseWhitespace)
        # Array.filter (_ /= "")
    joined = String.joinWith ". " cleanChunks
  in
    truncateToWords maxWords joined

type SemanticParts =
  { head :: String
  , body :: String
  }

-- | Split semantic fields into two buckets:
-- | - `head`: A + B + C (title, books, lead, author), capped at 200 words (55% weight)
-- | - `body`: D (article content), capped at 400 words (45% weight)
extractSemanticParts :: IndexPaths -> Foreign -> SemanticParts
extractSemanticParts paths json =
  { head: extractPathsText maxSemanticHeadWords (paths.semanticA <> paths.semanticB <> paths.semanticC) json
  , body: extractPathsText maxSemanticBodyWords paths.semanticD json
  }

semanticPartsHash :: SemanticParts -> Maybe String
semanticPartsHash { head, body } =
  if head == "" && body == "" then Nothing
  else Just (sha256 (head <> "\x00" <> body))

-- | Flat text view (useful for debugging / diagnostics).
extractSemanticText :: IndexPaths -> Foreign -> String
extractSemanticText paths json =
  let
    { head, body } = extractSemanticParts paths json
  in
    if head == "" then body
    else if body == "" then head
    else head <> ". " <> body

type SemanticDoc =
  { hash :: String
  , parts :: SemanticParts
  }

type ResolvedEmbeddings =
  { embeddings :: Map String String
  , cacheHits :: Int
  , computed :: Int
  }

-- | Look up `search.embedding_cache` in one query, compute only cache misses in a
-- | single batched @Python call (combining 55% head + 45% body into one unit
-- | vector when both are present), and persist new embeddings back to the cache.
resolvePassageEmbeddings
  :: ∀ fx
   . Array SemanticDoc
  -> Run (READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + fx) ResolvedEmbeddings
resolvePassageEmbeddings docs = do
  let
    uniqueMap :: Map String SemanticParts
    uniqueMap = foldl
      ( \acc d ->
          if d.parts.head == "" && d.parts.body == "" then acc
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
          -- Pack all non-empty head and body texts in this sub-batch into ONE RPC call.
          let
            packed :: { texts :: Array String, slots :: Array { hash :: String, headIdx :: Maybe Int, bodyIdx :: Maybe Int } }
            packed = foldl
              ( \st (Tuple h p) ->
                  let
                    Tuple texts1 mHeadIdx =
                      if p.head == "" then Tuple st.texts Nothing
                      else Tuple (Array.snoc st.texts p.head) (Just (Array.length st.texts))
                    Tuple texts2 mBodyIdx =
                      if p.body == "" then Tuple texts1 Nothing
                      else Tuple (Array.snoc texts1 p.body) (Just (Array.length texts1))
                  in
                    { texts: texts2
                    , slots: Array.snoc st.slots { hash: h, headIdx: mHeadIdx, bodyIdx: mBodyIdx }
                    }
              )
              { texts: [], slots: [] }
              chunkDocs

          rawVectors <- ʌ' $ embedBatch EmbedPassage packed.texts

          let
            combineSlot slot =
              let
                mVec = case slot.headIdx, slot.bodyIdx of
                  Just hi, Just bi ->
                    case Array.index rawVectors hi, Array.index rawVectors bi of
                      Just vh, Just vb ->
                        let
                          combined = combineWeightedUnit semanticHeadWeight vh semanticBodyWeight vb
                        in
                          if Array.length combined == embedDim then Just combined else Nothing
                      _, _ -> Nothing
                  Just hi, Nothing -> Array.index rawVectors hi
                  Nothing, Just bi -> Array.index rawVectors bi
                  Nothing, Nothing -> Nothing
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
