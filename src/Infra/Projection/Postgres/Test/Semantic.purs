module Infra.Projection.Postgres.Test.Semantic where

import Proem

import Config.InternalConfig (internalConfig)
import Control.Monad.Except (runExcept)
import Core.Mod.Projection.SearchIndex (IndexPaths)
import Data.Array as Array
import Data.Either (Either(..))
import Data.Map as Map
import Data.Maybe (Maybe(..))
import Data.String as String
import Data.Tuple (Tuple(..))
import Effect.Aff (Aff, bracket)
import Foreign.Index (readProp)
import Infra.Client.Postgres.Postgres as Postgres
import Infra.Client.Postgres.Test.Helper (createTestEdgeDb, dropTestEdgeDb, generateTestEdgeDbName)
import Infra.Embed.Embed (EmbedKind(..), embedOne)
import Infra.Projection.Postgres.Projection (tableCreationSql)
import Infra.Projection.Postgres.Semantic
  ( extractSemanticParts
  , formatVectorLiteral
  , hasSemanticPaths
  , maxSemanticBodyWords
  , resolvePassageEmbeddings
  , semanticPartsHash
  )
import Run (AFF, EFFECT, Run, runBaseAff')
import Test.Spec (SpecT, describe, it)
import Test.Spec.Assertions (fail)
import Test.Util.Assert ((=?), (>?))
import Type.Row (type (+))
import Yoga.JSON (readImpl, writeImpl)

fullModuleName :: String
fullModuleName = "Infra.Projection.Postgres.Test.Semantic"

schemaName :: String
schemaName = "proj_test_semantic_storage"

tableName :: String
tableName = "articles"

longTailWordCount :: Int
longTailWordCount = 450

expectedTitlePrefixLength :: Int
expectedTitlePrefixLength = 18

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
  it "splits semantic head and capped body cleanly and keeps hash invariant across non-semantic edits" do
    hasSemanticPaths samplePaths =? true
    let
      longTail = String.joinWith " " (Array.replicate longTailWordCount "mot")
      sampleJson = writeImpl
        { id: "art-1"
        , slug: "odyssee-v1"
        , title: "L&#39;odyss&eacute;e immobile"
        , lead: "<p>R&eacute;cit sur <strong>l'isolement</strong> d'un gardien de phare.</p><!-- cmt -->"
        , author: { name: "Claire Delacroix" }
        , books: { names: [ "L'Archipel des brumes" ] }
        , content: "<p>Face &agrave; l'oc&eacute;an Atlantique.</p> " <> longTail <> " FIN_V1"
        }
      sampleJsonNonSemEdit = writeImpl
        { id: "art-1"
        , slug: "odyssee-v2-changed-slug"
        , title: "L&#39;odyss&eacute;e immobile"
        , lead: "<p>R&eacute;cit sur <strong>l'isolement</strong> d'un gardien de phare.</p><!-- cmt -->"
        , author: { name: "Claire Delacroix" }
        , books: { names: [ "L'Archipel des brumes" ] }
        , content: "<p>Face &agrave; l'oc&eacute;an Atlantique.</p> " <> longTail <> " FIN_V2_DEEP_EDIT"
        }
      parts1@{ head, body } = extractSemanticParts samplePaths sampleJson
      parts2 = extractSemanticParts samplePaths sampleJsonNonSemEdit
      bodyWords = Array.length (Array.filter (_ /= "") (String.split (String.Pattern " ") body))

    bodyWords =? maxSemanticBodyWords
    String.take expectedTitlePrefixLength head =? "L'odyssée immobile"
    semanticPartsHash parts1 =? semanticPartsHash parts2

  it "caches S5 passage embeddings in search.embedding_cache and ranks halfvec vectors in Postgres" do
    withIsolatedEdgeClient \client -> do
      let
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
        docCuisine = writeImpl
          { id: "cuisine-1"
          , slug: "cuisine-v1"
          , title: "Saveurs du bassin méditerranéen"
          , lead: "<p>Recettes ensoleillées autour des légumes rôtis et des épices levantines.</p>"
          , author: { name: "Yotam Ottolenghi" }
          , books: { names: [ "Huile d'olive et romarin" ] }
          , content: "<p>Des tables partagées aux parfums d'herbes fraîches.</p>"
          }

        pMer1 = extractSemanticParts samplePaths docMer1
        pMer2 = extractSemanticParts samplePaths docMerNonSemEdit
        pMer3 = extractSemanticParts samplePaths docMerSemEdit
        pCuisine = extractSemanticParts samplePaths docCuisine

        hMer1 = semanticPartsHash pMer1 ??⇒ ""
        hMer2 = semanticPartsHash pMer2 ??⇒ ""
        hMer3 = semanticPartsHash pMer3 ??⇒ ""
        hCuisine = semanticPartsHash pCuisine ??⇒ ""

      runEdge client do
        ø $ Postgres.queryCountEdge (tableCreationSql schemaName tableName samplePaths) []

      -- Pass 1: cold cache computes both embeddings in one batch.
      r1 <- runEdge client $ resolvePassageEmbeddings [ { hash: hMer1, parts: pMer1 }, { hash: hCuisine, parts: pCuisine } ]
      r1.computed =? 2
      r1.cacheHits =? 0

      runEdge client do
        let upsertSql = "INSERT INTO " <> schemaName <> "." <> tableName <> " (key, key_aliases, value, value_embedding) VALUES ($1, $2, $3, $4::halfvec) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, value_embedding = EXCLUDED.value_embedding"
        ø $ Postgres.queryCountEdge upsertSql [ writeImpl "mer-1", writeImpl ([] :: Array String), docMer1, writeImpl (Map.lookup hMer1 r1.embeddings) ]
        ø $ Postgres.queryCountEdge upsertSql [ writeImpl "cuisine-1", writeImpl ([] :: Array String), docCuisine, writeImpl (Map.lookup hCuisine r1.embeddings) ]

      -- Pass 2: non-semantic edit hits cache with zero @Python calls.
      hMer1 =? hMer2
      r2 <- runEdge client $ resolvePassageEmbeddings [ { hash: hMer2, parts: pMer2 }, { hash: hCuisine, parts: pCuisine } ]
      r2.computed =? 0
      r2.cacheHits =? 2

      -- Pass 3: one semantic edit + one unchanged document computes only the changed item.
      r3 <- runEdge client $ resolvePassageEmbeddings [ { hash: hMer3, parts: pMer3 }, { hash: hCuisine, parts: pCuisine } ]
      r3.computed =? 1
      r3.cacheHits =? 1

      qVec <- embedOne EmbedQuery "roman sur la solitude en mer"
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
                  k1 =? "mer-1"
                  k2 =? "cuisine-1"
                  s1 >? s2
                _ -> fail "Failed decoding ranked rows"
            _ -> fail ("Expected 2 ranked rows, got " <> show (Array.length ranked))
