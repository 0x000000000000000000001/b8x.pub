module Infra.Projection.Postgres.Test.Semantic where

import Proem

import Config.InternalConfig (internalConfig)
import Control.Monad.Except (runExcept)
import Core.Mod.Projection.SearchIndex (IndexPaths)
import Data.Array as Array
import Data.Either (Either(..))
import Data.Foldable (foldl)
import Data.Map as Map
import Data.Maybe (Maybe(..))
import Data.Number as Number
import Data.String as String
import Data.Tuple (Tuple(..))
import Effect.Aff (Aff, bracket)
import Foreign.Index (readProp)
import Infra.Client.Postgres.Postgres as Postgres
import Infra.Client.Postgres.Test.Helper (createTestEdgeDb, dropTestEdgeDb, generateTestEdgeDbName)
import Infra.Embed.Embed (EmbedKind(..), embedDim, embedOne)
import Infra.Projection.Postgres.Projection (tableCreationSql)
import Infra.Projection.Postgres.Semantic
  ( chunkTextWords
  , combineWeightedUnits
  , ensureSemanticCacheTable
  , extractSemanticParts
  , formatVectorLiteral
  , hasSemanticPaths
  , maxSemanticBodyChunks
  , meanUnitVector
  , purgeStaleEmbeddingCacheOlderThanDays
  , resolvePassageEmbeddings
  , semanticBodyChunkWords
  , semanticBodyWeight
  , semanticCacheModelId
  , semanticMetaWeight
  , semanticPartsHash
  , semanticTitleWeight
  , staleEmbeddingCacheRetentionDays
  )
import Run (AFF, EFFECT, Run, runBaseAff')
import Test.Spec (SpecT, describe, it)
import Test.Spec.Assertions (fail)
import Test.Util.Assert ((<=?), (=?), (>?))
import Type.Row (type (+))
import Yoga.JSON (readImpl, writeImpl)

fullModuleName :: String
fullModuleName = "Infra.Projection.Postgres.Test.Semantic"

schemaName :: String
schemaName = "proj_test_semantic_storage"

tableName :: String
tableName = "articles"

mediumBodyFillerWords :: Int
mediumBodyFillerWords = 450

megaHalfFillerWords :: Int
megaHalfFillerWords = 1500

mediumExpectedChunks :: Int
mediumExpectedChunks = 3

lateBodyPrefixWords :: Int
lateBodyPrefixWords = 500

floatTolerance :: Number
floatTolerance = 0.000001

samplePaths :: IndexPaths
samplePaths =
  { raw: [ [ "id" ], [ "slug" ] ]
  , normalized: [ [ "title" ] ]
  , fullTextA: [ [ "title" ] ]
  , fullTextB: [ [ "lead" ] ]
  , fullTextC: []
  , fullTextD: []
  , inverted: []
  , semanticA: [ [ "title" ] ]
  , semanticB: [ [ "books", "names" ], [ "lead" ] ]
  , semanticC: [ [ "author", "name" ] ]
  , semanticD: [ [ "content" ] ]
  }

basisVector :: Int -> Array Number
basisVector activeIdx =
  Array.range 0 (embedDim - 1) <#> \i -> if i == activeIdx then 1.0 else 0.0

vectorNorm :: Array Number -> Number
vectorNorm vec = Number.sqrt (foldl (\acc x -> acc + x * x) 0.0 vec)

wordCount :: String -> Int
wordCount s = Array.length (Array.filter (_ /= "") (String.split (String.Pattern " ") s))

withIsolatedEdgeClient :: ∀ a. (Postgres.Client -> Aff a) -> Aff a
withIsolatedEdgeClient runWithClient = do
  dbName <- generateTestEdgeDbName
  let
    edgeConfig = internalConfig.db.edge
    testEdgeConfig = edgeConfig { database = dbName, host = edgeConfig.directHost }
  bracket
    (createTestEdgeDb edgeConfig dbName)
    (κ $ dropTestEdgeDb edgeConfig dbName)
    ( κ $ bracket
        (Postgres.createClient testEdgeConfig)
        Postgres.closeClient
        runWithClient
    )

runEdge :: ∀ a. Postgres.Client -> Run (Postgres.READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + ()) a -> Aff a
runEdge client ma = runBaseAff' (Postgres.runPostgresEdgeClientReader client ma)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = describe fullModuleName do
  it "splits 3-tier S6 parts, balances body chunks across full articles, and tracks late-body edits in hash" do
    hasSemanticPaths samplePaths =? true
    let
      filler = String.joinWith " " (Array.replicate mediumBodyFillerWords "mot")
      mediumDoc1 = writeImpl
        { id: "art-1"
        , slug: "odyssee-v1"
        , title: "L&#39;odyss&eacute;e immobile"
        , lead: "<p>R&eacute;cit sur <strong>l'isolement</strong> d'un gardien de phare.</p><!-- cmt -->"
        , author: { name: "Claire Delacroix" }
        , books: { names: [ "L'Archipel des brumes" ] }
        , content: "<p>DEBUT_V1</p> " <> filler <> " MILIEU_TOKEN " <> filler <> " FIN_V1"
        }
      mediumDocNonSemEdit = writeImpl
        { id: "art-1"
        , slug: "odyssee-v2-changed-slug"
        , title: "L&#39;odyss&eacute;e immobile"
        , lead: "<p>R&eacute;cit sur <strong>l'isolement</strong> d'un gardien de phare.</p><!-- cmt -->"
        , author: { name: "Claire Delacroix" }
        , books: { names: [ "L'Archipel des brumes" ] }
        , content: "<p>DEBUT_V1</p> " <> filler <> " MILIEU_TOKEN " <> filler <> " FIN_V1"
        }
      mediumDocLateEdit = writeImpl
        { id: "art-1"
        , slug: "odyssee-v1"
        , title: "L&#39;odyss&eacute;e immobile"
        , lead: "<p>R&eacute;cit sur <strong>l'isolement</strong> d'un gardien de phare.</p><!-- cmt -->"
        , author: { name: "Claire Delacroix" }
        , books: { names: [ "L'Archipel des brumes" ] }
        , content: "<p>DEBUT_V1</p> " <> filler <> " MILIEU_TOKEN " <> filler <> " FIN_V2_LATE_EDIT"
        }

      parts1 = extractSemanticParts samplePaths mediumDoc1
      parts2 = extractSemanticParts samplePaths mediumDocNonSemEdit
      partsLate = extractSemanticParts samplePaths mediumDocLateEdit

    parts1.title =? "L'odyssée immobile"
    String.contains (String.Pattern "L'Archipel des brumes") parts1.meta =? true
    String.contains (String.Pattern "Claire Delacroix") parts1.meta =? true
    Array.length parts1.bodyChunks =? mediumExpectedChunks
    Array.all (\chunk -> wordCount chunk <= semanticBodyChunkWords) parts1.bodyChunks =? true
    (Array.head parts1.bodyChunks <#> String.contains (String.Pattern "DEBUT_V1")) =? Just true
    (Array.last parts1.bodyChunks <#> String.contains (String.Pattern "FIN_V1")) =? Just true

    -- Non-semantic field edit keeps hash identical; late body edit (> 900 words in) changes hash.
    semanticPartsHash parts1 =? semanticPartsHash parts2
    (semanticPartsHash parts1 /= semanticPartsHash partsLate) =? true

    -- Mega-article (> 3,000 words) downsamples evenly to maxSemanticBodyChunks covering start and end.
    let
      megaHalf = String.joinWith " " (Array.replicate megaHalfFillerWords "paragraphe")
      megaText = "START_MEGA " <> megaHalf <> " MID_MEGA " <> megaHalf <> " END_MEGA"
      megaChunks = chunkTextWords semanticBodyChunkWords maxSemanticBodyChunks megaText
    Array.length megaChunks =? maxSemanticBodyChunks
    Array.all (\chunk -> wordCount chunk <= semanticBodyChunkWords) megaChunks =? true
    (Array.head megaChunks <#> String.contains (String.Pattern "START_MEGA")) =? Just true
    (Array.last megaChunks <#> String.contains (String.Pattern "END_MEGA")) =? Just true

  it "combines weighted 3-tier vectors and mean-pools body chunks into normalized unit vectors" do
    let
      e0 = basisVector 0
      e1 = basisVector 1
      e2 = basisVector 2
      expectedNorm = Number.sqrt
        ( semanticTitleWeight * semanticTitleWeight
            + semanticMetaWeight * semanticMetaWeight
            + semanticBodyWeight * semanticBodyWeight
        )

    case combineWeightedUnits
      [ { weight: semanticTitleWeight, vec: e0 }
      , { weight: semanticMetaWeight, vec: e1 }
      , { weight: semanticBodyWeight, vec: e2 }
      ] of
      Nothing -> fail "Expected valid 3-tier weighted combination"
      Just combined -> do
        Number.abs (vectorNorm combined - 1.0) <=? floatTolerance
        case Array.index combined 0, Array.index combined 1, Array.index combined 2 of
          Just c0, Just c1, Just c2 -> do
            Number.abs (c0 - semanticTitleWeight / expectedNorm) <=? floatTolerance
            Number.abs (c1 - semanticMetaWeight / expectedNorm) <=? floatTolerance
            Number.abs (c2 - semanticBodyWeight / expectedNorm) <=? floatTolerance
          _, _, _ -> fail "Missing vector coordinates"

    -- Single-tier fallback automatically re-normalizes to unit length.
    case combineWeightedUnits [ { weight: semanticTitleWeight, vec: e0 } ] of
      Nothing -> fail "Expected valid single-tier vector"
      Just single -> do
        Number.abs (vectorNorm single - 1.0) <=? floatTolerance
        Array.index single 0 =? Just 1.0

    -- Equal-weight mean pooling of two orthogonal body chunks yields 1/sqrt(2) on each axis.
    case meanUnitVector [ e0, e1 ] of
      Nothing -> fail "Expected valid mean-pooled vector"
      Just pooled -> do
        let expectedComponent = 1.0 / Number.sqrt 2.0
        Number.abs (vectorNorm pooled - 1.0) <=? floatTolerance
        case Array.index pooled 0, Array.index pooled 1 of
          Just p0, Just p1 -> do
            Number.abs (p0 - expectedComponent) <=? floatTolerance
            Number.abs (p1 - expectedComponent) <=? floatTolerance
          _, _ -> fail "Missing pooled coordinates"

    -- Invalid inputs return Nothing safely.
    combineWeightedUnits [] =? Nothing
    meanUnitVector [] =? Nothing
    combineWeightedUnits [ { weight: semanticTitleWeight, vec: [ 1.0, 0.0 ] } ] =? Nothing

  it "caches S6 passage embeddings in search.embedding_cache and recalls late-body themes in Postgres" do
    withIsolatedEdgeClient \client -> do
      let
        neutralIntro = String.joinWith " "
          ( Array.replicate (lateBodyPrefixWords / 10)
              "Cet essai historique retrace une longue trajectoire intellectuelle dans l'Europe moderne."
          )
        docMer1 = writeImpl
          { id: "mer-1"
          , slug: "mer-v1"
          , title: "L'odyssée immobile"
          , lead: "<p>Un récit contemplatif sur l'isolement d'un gardien de phare face à l'océan Atlantique.</p>"
          , author: { name: "Claire Delacroix" }
          , books: { names: [ "L'Archipel des brumes" ] }
          , content: "<p>Le silence et les marées sculptent la mémoire loin des côtes.</p>"
          }
        docMerNonSemEdit = writeImpl
          { id: "mer-1"
          , slug: "mer-v2-different-slug"
          , title: "L'odyssée immobile"
          , lead: "<p>Un récit contemplatif sur l'isolement d'un gardien de phare face à l'océan Atlantique.</p>"
          , author: { name: "Claire Delacroix" }
          , books: { names: [ "L'Archipel des brumes" ] }
          , content: "<p>Le silence et les marées sculptent la mémoire loin des côtes.</p>"
          }
        docMerSemEdit = writeImpl
          { id: "mer-1"
          , slug: "mer-v3"
          , title: "Solitude et tempêtes en haute mer"
          , lead: "<p>Un récit contemplatif sur l'isolement d'un gardien de phare face à l'océan Atlantique.</p>"
          , author: { name: "Claire Delacroix" }
          , books: { names: [ "L'Archipel des brumes" ] }
          , content: "<p>Le silence et les marées sculptent la mémoire loin des côtes.</p>"
          }
        docLongLateTheme = writeImpl
          { id: "long-late-1"
          , slug: "long-late-v1"
          , title: "Portrait d'un critique allemand"
          , lead: "<p>Retour sur un parcours éditorial marquant du XXe siècle.</p>"
          , author: { name: "Jean Martin" }
          , books: { names: [ "Chroniques d'après-guerre" ] }
          , content: "<p>" <> neutralIntro <> "</p><p>Dans la seconde moitié de sa vie, il affronte la censure éditoriale, les procès littéraires contre la liberté de la presse et la défense de la critique indépendante à Francfort et Berlin.</p>"
          }

        pMer1 = extractSemanticParts samplePaths docMer1
        pMer2 = extractSemanticParts samplePaths docMerNonSemEdit
        pMer3 = extractSemanticParts samplePaths docMerSemEdit
        pLong = extractSemanticParts samplePaths docLongLateTheme

        hMer1 = semanticPartsHash pMer1 ??⇒ ""
        hMer2 = semanticPartsHash pMer2 ??⇒ ""
        hMer3 = semanticPartsHash pMer3 ??⇒ ""
        hLong = semanticPartsHash pLong ??⇒ ""

      -- Confirm the long document actually spans multiple body chunks (> 500 words).
      Array.length pLong.bodyChunks >? 1

      runEdge client do
        ø $ Postgres.queryCountEdge (tableCreationSql schemaName tableName samplePaths) []

      -- Pass 1: cold cache computes both embeddings in one batch.
      r1 <- runEdge client $ resolvePassageEmbeddings [ { hash: hMer1, parts: pMer1 }, { hash: hLong, parts: pLong } ]
      r1.computed =? 2
      r1.cacheHits =? 0

      runEdge client do
        let upsertSql = "INSERT INTO " <> schemaName <> "." <> tableName <> " (key, key_aliases, value, value_embedding) VALUES ($1, $2, $3, $4::halfvec) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, value_embedding = EXCLUDED.value_embedding"
        ø $ Postgres.queryCountEdge upsertSql [ writeImpl "mer-1", writeImpl ([] :: Array String), docMer1, writeImpl (Map.lookup hMer1 r1.embeddings) ]
        ø $ Postgres.queryCountEdge upsertSql [ writeImpl "long-late-1", writeImpl ([] :: Array String), docLongLateTheme, writeImpl (Map.lookup hLong r1.embeddings) ]

      -- Pass 2: non-semantic edit hits cache with zero @Python calls.
      hMer1 =? hMer2
      r2 <- runEdge client $ resolvePassageEmbeddings [ { hash: hMer2, parts: pMer2 }, { hash: hLong, parts: pLong } ]
      r2.computed =? 0
      r2.cacheHits =? 2

      -- Pass 3: one semantic edit + one unchanged document computes only the changed item.
      r3 <- runEdge client $ resolvePassageEmbeddings [ { hash: hMer3, parts: pMer3 }, { hash: hLong, parts: pLong } ]
      r3.computed =? 1
      r3.cacheHits =? 1

      -- Query matching a theme appearing only AFTER word 500 ranks the long article #1.
      qVec <- embedOne EmbedQuery "censure éditoriale et liberté de la presse en Allemagne"
      case formatVectorLiteral qVec of
        Nothing -> fail "Query embedding returned an invalid vector"
        Just qLit -> do
          ranked <- runEdge client $ Postgres.queryEdge
            ("SELECT key, (1.0 - (value_embedding <=> $1::halfvec))::float8 AS sim FROM " <> schemaName <> "." <> tableName <> " ORDER BY value_embedding <=> $1::halfvec ASC")
            [ writeImpl qLit ]
          case ranked of
            [ first, second ] ->
              case Tuple
                (runExcept (Tuple <$> (readProp "key" first >>= readImpl) <*> (readProp "sim" first >>= readImpl)))
                (runExcept (Tuple <$> (readProp "key" second >>= readImpl) <*> (readProp "sim" second >>= readImpl))) of
                Tuple (Right (Tuple k1 (s1 :: Number))) (Right (Tuple k2 (s2 :: Number))) -> do
                  k1 =? "long-late-1"
                  k2 =? "mer-1"
                  s1 >? s2
                _ -> fail "Failed decoding ranked rows"
            _ -> fail ("Expected 2 ranked rows, got " <> show (Array.length ranked))

  it "purges only retired embedding cache models older than the grace window" do
    withIsolatedEdgeClient \client -> do
      -- Safe no-op before table exists.
      beforeTable <- runEdge client $ purgeStaleEmbeddingCacheOlderThanDays staleEmbeddingCacheRetentionDays
      beforeTable =? 0

      case formatVectorLiteral (basisVector 0) of
        Nothing -> fail "Failed formatting unit basis vector"
        Just vecLit -> do
          let
            insertSql =
              """
              INSERT INTO search.embedding_cache (text_hash, model, embedding, created_at)
              VALUES
                ($1, $2, $3::halfvec, (NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days'),
                ($4, $5, $3::halfvec, (NOW() AT TIME ZONE 'UTC') - INTERVAL '1 day'),
                ($6, $5, $3::halfvec, (NOW() AT TIME ZONE 'UTC') - INTERVAL '10 days')
              """
          runEdge client do
            ensureSemanticCacheTable
            ø $ Postgres.queryCountEdge insertSql
              [ writeImpl "hash-active-old"
              , writeImpl semanticCacheModelId
              , writeImpl vecLit
              , writeImpl "hash-retired-recent"
              , writeImpl "retired/model:s5-55-45"
              , writeImpl "hash-retired-expired"
              ]

          deleted <- runEdge client $ purgeStaleEmbeddingCacheOlderThanDays staleEmbeddingCacheRetentionDays
          deleted =? 1

          remaining <- runEdge client $ Postgres.queryEdge
            "SELECT text_hash FROM search.embedding_cache ORDER BY text_hash ASC"
            []
          let
            remainingHashes = Array.mapMaybe
              (\row -> case runExcept (readProp "text_hash" row >>= readImpl) of
                Right (h :: String) -> Just h
                Left _ -> Nothing
              )
              remaining
          remainingHashes =? [ "hash-active-old", "hash-retired-recent" ]
