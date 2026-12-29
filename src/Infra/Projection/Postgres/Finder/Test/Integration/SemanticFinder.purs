module Infra.Projection.Postgres.Finder.Test.Integration.SemanticFinder where

import Proem

import Config.InternalConfig (internalConfig)
import Control.Monad.Error.Class (catchError, throwError)
import Control.Monad.Except (runExcept)
import Core.Mod.Projection.Finder.Expectation.Expectation (Expectation(..))
import Core.Mod.Projection.Finder.Filter
  ( Filter(..)
  , Limit(..)
  , Op(..)
  , defaultInnerWeightA
  , defaultInnerWeightB
  , defaultInnerWeightC
  , defaultInnerWeightD
  )
import Core.Mod.Projection.Pair (Key(..), KeyIdentifier(..))
import Core.Mod.Projection.SearchIndex (IndexPaths)
import Data.Array as Array
import Data.Either (Either(..))
import Data.Foldable (traverse_)
import Data.Map as Map
import Data.Maybe (Maybe(..))
import Data.String as String
import Data.Tuple (Tuple(..))
import Effect.Aff (Aff)
import Foreign (Foreign)
import Foreign.Index (readProp)
import Infra.Client.Postgres.Postgres as Postgres
import Infra.Client.Postgres.Test.Helper (createTestEdgeDb, dropTestEdgeDb, generateTestEdgeDbName)
import Infra.Projection.Postgres.Finder.Finder (collectSemanticQueries, compileFindQuery)
import Infra.Projection.Postgres.Projection (injectSearchOptimizedFields, tableCreationSql)
import Infra.Projection.Postgres.Semantic (extractSemanticParts, resolvePassageEmbeddings, resolveQueryEmbeddings, semanticPartsHash)
import Run (AFF, EFFECT, Run, runBaseAff')
import Test.Spec (SpecT, afterAll, beforeAll, describe, it)
import Test.Spec.Assertions (fail)
import Test.Util.Assert ((<=?), (=?), (>=?))
import Type.Row (type (+))
import Yoga.JSON (readImpl, writeImpl)

fullModuleName :: String
fullModuleName = "Infra.Projection.Postgres.Finder.Test.Integration.SemanticFinder"

schemaName :: String
schemaName = "proj_test_semantic_finder"

tableName :: String
tableName = "articles"

defaultTopLimit :: Int
defaultTopLimit = 5

wideLimit :: Int
wideLimit = 10

pageSize :: Int
pageSize = 2

minPaginationHits :: Int
minPaginationHits = 4

lexicalWeight :: Number
lexicalWeight = 1.0

hybridSemanticWeight :: Number
hybridSemanticWeight = 0.85

type SampleArticle =
  { id :: String
  , title :: String
  , lead :: String
  , author :: { id :: String, name :: String }
  , books :: { names :: Array String }
  , content :: String
  }

type FinderContext =
  { dbName :: String
  , client :: Postgres.Client
  }

samplePaths :: IndexPaths
samplePaths =
  { raw: [ [ "id" ], [ "author", "id" ] ]
  , normalized: [ [ "title" ], [ "author", "name" ] ]
  , fullTextA: [ [ "title" ] ]
  , fullTextB: [ [ "books", "names" ], [ "lead" ] ]
  , fullTextC: [ [ "author", "name" ] ]
  , fullTextD: [ [ "content" ] ]
  , inverted: []
  , semanticA: [ [ "title" ] ]
  , semanticB: [ [ "books", "names" ], [ "lead" ] ]
  , semanticC: [ [ "author", "name" ] ]
  , semanticD: [ [ "content" ] ]
  }

corpus :: Array SampleArticle
corpus =
  [ { id: "mer_phare"
    , title: "L'odyssée immobile"
    , lead: "Un récit contemplatif sur l'isolement d'un gardien de phare face à l'océan Atlantique."
    , author: { id: "auth_delacroix", name: "Claire Delacroix" }
    , books: { names: [ "L'Archipel des brumes" ] }
    , content: "Publié pour la rentrée littéraire chez un éditeur indépendant, le personnage consigne ses lectures de philosophie antique, ses réparations sur la lentille de Fresnel et ses souvenirs d'enfance dans une ferme du Limousin, tandis que les rares visites du ravitailleur rappellent la dureté des villages côtiers bretons."
    }
  , { id: "deuil_pere"
    , title: "Ce qui reste après l'absence"
    , lead: "L'auteur explore avec pudeur la perte d'un père et le lent travail de reconstruction familiale."
    , author: { id: "auth_laurent", name: "Mathieu Laurent" }
    , books: { names: [ "Les Chambres vides" ] }
    , content: "Le livre s'ouvre sur le tri d'une bibliothèque poussiéreuse au milieu des cartons de vinyles de jazz, des factures jaunies et des outils de bricolage. Les frères et soeurs négocient la vente de la maison et l'héritage. Un long passage évoque l'apprentissage du piano au conservatoire municipal des années 1980."
    }
  , { id: "algo_travail"
    , title: "L'empire des algorithmes"
    , lead: "Un essai critique sur l'économie de l'attention, la marchandisation des données et l'automatisation du travail."
    , author: { id: "auth_sadin", name: "Éric Sadin" }
    , books: { names: [ "La Servitude connectée" ] }
    , content: "L'essayiste s'appuie sur des entretiens auprès de livreurs à vélo et de modérateurs de contenus. Du taylorisme aux plateformes contemporaines, le pilotage algorithmique réduit l'autonomie professionnelle et appelle une réponse démocratique devant les tribunaux européens."
    }
  , { id: "polar_kyoto"
    , title: "Brume sur Kyoto"
    , lead: "Un inspecteur méthodique enquête sur une série de disparitions mystérieuses dans les quartiers anciens de l'ancienne capitale impériale."
    , author: { id: "auth_higashino", name: "Keigo Higashino" }
    , books: { names: [ "Les Ombres du sanctuaire" ] }
    , content: "Traduit pour la première fois en français, l'action se déploie au coeur de l'hiver entre ateliers de céramique traditionnelle et maisons de thé, autour de procédures de la police préfectorale et d'un indice dissimulé dans une recette de pâtisserie saisonnière."
    }
  , { id: "ia_traduction"
    , title: "Traduire à l'heure des machines"
    , lead: "Débat entre maisons d'édition, juristes du droit d'auteur et traducteurs littéraires face aux intelligences artificielles."
    , author: { id: "auth_vasseur", name: "Sonia Vasseur" }
    , books: { names: [ "La Voix et le Code" ] }
    , content: "Enquête collective donnant la parole aux professionnels du livre confrontés à la traduction neuronale. Une partie juridique examine les contrats types, la rémunération des droits dérivés et les recours européens sur l'entraînement de modèles."
    }
  , { id: "librairies_indep"
    , title: "Résister au clic unique"
    , lead: "Enquête sur l'économie du livre en France, le prix unique et la vitalité des librairies indépendantes face au e-commerce."
    , author: { id: "auth_mercier", name: "Julien Mercier" }
    , books: { names: [ "Le Comptoir des livres" ] }
    , content: "Le journaliste observe le quotidien des libraires et revient sur la genèse de la loi Lang de 1981, les batailles parlementaires, les frais de port minimaux et le rôle social des clubs de lecture."
    }
  , { id: "rome_empire"
    , title: "Le crépuscule de la République"
    , lead: "Une fresque historique sur les guerres civiles romaines, les alliances politiques et la naissance de l'Empire."
    , author: { id: "auth_beard", name: "Mary Beard" }
    , books: { names: [ "César et le Sénat" ] }
    , content: "S'appuyant sur les correspondances de Cicéron et les inscriptions monétaires, l'historienne décrit la vie des plébéiens de Rome, la corruption électorale et le rôle des légions vétéranes."
    }
  , { id: "cuisine_levant"
    , title: "Saveurs du bassin méditerranéen"
    , lead: "Recettes ensoleillées autour des légumes rôtis, des épices levantines et des grandes tables partagées."
    , author: { id: "auth_ottolenghi", name: "Yotam Ottolenghi" }
    , books: { names: [ "Huile d'olive et romarin" ] }
    , content: "Cent vingt préparations de Jérusalem, d'Athènes et de Palerme : mélasse de grenade, zaatar, citrons confits, tahini artisanal, pains plats cuits à la poêle et figues rôties à la fleur d'oranger."
    }
  , { id: "montagne_alpes"
    , title: "Vers les hauts sommets"
    , lead: "Carnet d'expédition dans les Alpes hivernales, méditation sur l'effort physique, le vertige et la liberté en altitude."
    , author: { id: "auth_tesson", name: "Sylvain Tesson" }
    , books: { names: [ "La Face nord" ] }
    , content: "Écrit entre Chamonix et la vallée d'Aoste, le journal évoque le cramponnage sur glace vive et les conséquences du réchauffement climatique : fonte du permafrost, recul de la Mer de Glace et adaptation des guides."
    }
  , { id: "bd_station"
    , title: "Chroniques orbitales"
    , lead: "Bande dessinée de science-fiction se déroulant dans une colonie spatiale en déclin, mêlant dessin expressionniste et fable écologique."
    , author: { id: "auth_bilal", name: "Enki Bilal" }
    , books: { names: [ "Station Zéro" ] }
    , content: "L'intrigue suit une botaniste entretenant la dernière serre hydroponique d'un vaisseau-cité privé de contact avec la Terre depuis trois générations, entre rationnement d'eau et mémoire d'une planète bleue."
    }
  ]

decodeIdScore :: Foreign -> Maybe (Tuple String Number)
decodeIdScore row =
  case runExcept (Tuple <$> (readProp "value" row >>= readProp "id" >>= readImpl) <*> (readProp "score" row >>= readImpl)) of
    Right t -> Just t
    Left _ -> Nothing

mkKey :: String -> Key
mkKey id = Key { singularType: "article", pluralType: tableName, identifier: Just (OnlyPrimary id) }

mkLex :: Number -> Expectation -> String -> Filter SampleArticle
mkLex w e q = ByValueLexicalMatches w
  { a: defaultInnerWeightA
  , b: defaultInnerWeightB
  , c: defaultInnerWeightC
  , d: defaultInnerWeightD
  , e
  , val: q
  }

mkSem :: Number -> Expectation -> String -> Filter SampleArticle
mkSem w e q = ByValueSemanticMatches w { e, val: q }

mkHybrid :: Expectation -> String -> Filter SampleArticle
mkHybrid e q = Or (mkLex lexicalWeight e q) (mkSem hybridSemanticWeight e q)

runEdge :: ∀ a. Postgres.Client -> Run (Postgres.READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + ()) a -> Aff a
runEdge client ma = runBaseAff' (Postgres.runPostgresEdgeClientReader client ma)

setupContext :: Aff FinderContext
setupContext = do
  dbName <- generateTestEdgeDbName
  let
    edgeConfig = internalConfig.db.edge
    testEdgeConfig = edgeConfig { database = dbName, host = edgeConfig.directHost }
  createTestEdgeDb edgeConfig dbName
  client <- Postgres.createClient testEdgeConfig `catchError` \err -> do
    dropTestEdgeDb edgeConfig dbName
    throwError err
  seedCorpus client `catchError` \err -> do
    Postgres.closeClient client
    dropTestEdgeDb edgeConfig dbName
    throwError err
  η { dbName, client }
  where
  seedCorpus :: Postgres.Client -> Aff Ɩ
  seedCorpus client = do
    let
      prepared = corpus <#> \art ->
        let
          rawJson = writeImpl art
          normJson = injectSearchOptimizedFields samplePaths rawJson
          parts = extractSemanticParts samplePaths rawJson
          hash = semanticPartsHash parts ??⇒ ""
        in
          { art, normJson, parts, hash }

    runEdge client do
      ø $ Postgres.queryCountEdge (tableCreationSql schemaName tableName samplePaths) []

    resolved <- runEdge client $ resolvePassageEmbeddings (prepared <#> \{ hash, parts } -> { hash, parts })
    Map.size resolved.embeddings =? Array.length corpus

    runEdge client do
      let upsertSql = "INSERT INTO " <> schemaName <> "." <> tableName <> " (key, key_aliases, value, value_embedding) VALUES ($1, $2, $3, $4::halfvec)"
      prepared # traverse_ \{ art, normJson, hash } ->
        ø $ Postgres.queryCountEdge upsertSql
          [ writeImpl art.id, writeImpl ([] :: Array String), normJson, writeImpl (Map.lookup hash resolved.embeddings) ]

teardownContext :: FinderContext -> Aff Ɩ
teardownContext { dbName, client } = do
  Postgres.closeClient client
  dropTestEdgeDb internalConfig.db.edge dbName

execFind :: Postgres.Client -> Maybe (Filter SampleArticle) -> Limit Int -> Maybe Key -> Aff (Array (Tuple String Number))
execFind client mFilter limit mAfter = do
  let
    queries = case mFilter of
      Just f -> collectSemanticQueries f
      Nothing -> []
  embMap <- runEdge client (resolveQueryEmbeddings queries)
  let compiled = compileFindQuery schemaName tableName embMap { limit, after: mAfter, sort: [], filter: mFilter }
  rows <- runEdge client (Postgres.queryEdge compiled.sql compiled.params)
  η (Array.mapMaybe decodeIdScore rows)

explainPlan :: Postgres.Client -> Filter SampleArticle -> Aff String
explainPlan client flt = do
  embMap <- runEdge client (resolveQueryEmbeddings (collectSemanticQueries flt))
  let compiled = compileFindQuery schemaName tableName embMap { limit: Finite wideLimit, after: Nothing, sort: [], filter: Just flt }
  rows <- runEdge client do
    conn <- Postgres.askEdgeNoTxConnectionHandle
    -- Force index scan visibility on the dedicated session even on a small test table.
    ø $ Postgres.query conn "SET enable_seqscan = off" []
    res <- Postgres.query conn ("EXPLAIN (COSTS OFF) " <> compiled.sql) compiled.params
    ø $ Postgres.query conn "SET enable_seqscan = on" []
    Postgres.release conn
    η res
  let
    lines = rows # Array.mapMaybe \row -> case runExcept (readProp "QUERY PLAN" row >>= readImpl) of
      Right (line :: String) -> Just line
      Left _ -> Nothing
  η (String.joinWith "\n" lines)

topId :: Array (Tuple String Number) -> Maybe String
topId rows = map (\(Tuple id _) -> id) (Array.head rows)

rowIds :: Array (Tuple String Number) -> Array String
rowIds rows = map (\(Tuple id _) -> id) rows

spec :: SpecT Aff Ɩ Aff Ɩ
spec = beforeAll setupContext $ afterAll teardownContext $ describe fullModuleName do
  it "ranks pure semantic queries with S5 weighting and cuts off noise under both expectations" \{ client } -> do
    semMer <- execFind client (Just (mkSem lexicalWeight SlowerSomethingBetterThanQuickNothing "roman sur la solitude en mer")) (Finite defaultTopLimit) Nothing
    topId semMer =? Just "mer_phare"

    semDeuil <- execFind client (Just (mkSem lexicalWeight SlowerSomethingBetterThanQuickNothing "livre sur la perte d'un proche et le deuil")) (Finite defaultTopLimit) Nothing
    topId semDeuil =? Just "deuil_pere"

    semBody <- execFind client (Just (mkSem lexicalWeight SlowerSomethingBetterThanQuickNothing "fonte du permafrost et réchauffement climatique")) (Finite defaultTopLimit) Nothing
    topId semBody =? Just "montagne_alpes"

    semNoiseStrict <- execFind client (Just (mkSem lexicalWeight QuickNothingBetterThanSlowerSomething "réparation boîte de vitesse tracteur agricole diesel")) (Finite defaultTopLimit) Nothing
    semNoiseWide <- execFind client (Just (mkSem lexicalWeight SlowerSomethingBetterThanQuickNothing "réparation boîte de vitesse tracteur agricole diesel")) (Finite defaultTopLimit) Nothing
    Array.length semNoiseStrict =? 0
    Array.length semNoiseWide =? 0

    semStrict <- execFind client (Just (mkSem lexicalWeight QuickNothingBetterThanSlowerSomething "roman policier au Japon")) (Finite wideLimit) Nothing
    semWide <- execFind client (Just (mkSem lexicalWeight SlowerSomethingBetterThanQuickNothing "roman policier au Japon")) (Finite wideLimit) Nothing
    topId semStrict =? Just "polar_kyoto"
    Array.length semStrict <=? Array.length semWide

  it "combines lexical RUM and semantic HNSW with metadata filter pushdown and cursor pagination" \{ client } -> do
    hybConcept <- execFind client (Just (mkHybrid SlowerSomethingBetterThanQuickNothing "roman policier au Japon")) (Finite defaultTopLimit) Nothing
    topId hybConcept =? Just "polar_kyoto"

    hybTypo <- execFind client (Just (mkHybrid SlowerSomethingBetterThanQuickNothing "Higashno")) (Finite defaultTopLimit) Nothing
    topId hybTypo =? Just "polar_kyoto"

    let authorFilter = ByValuePair [ "author", "id" ] StrictlyEquals_ (writeImpl "auth_laurent")
    hybFiltered <- execFind client (Just (And authorFilter (mkHybrid SlowerSomethingBetterThanQuickNothing "souvenirs de famille et maison"))) (Finite defaultTopLimit) Nothing
    rowIds hybFiltered =? [ "deuil_pere" ]

    let pageFilter = mkHybrid SlowerSomethingBetterThanQuickNothing "livre littérature histoire société"
    allPage <- execFind client (Just pageFilter) (Finite wideLimit) Nothing
    Array.length allPage >=? minPaginationHits

    p1Raw <- execFind client (Just pageFilter) (Finite pageSize) Nothing
    let p1 = Array.take pageSize p1Raw
    Array.length p1Raw =? (pageSize + 1)
    case Array.last p1 of
      Nothing -> fail "Expected non-empty first page"
      Just (Tuple lastId1 _) -> do
        p2Raw <- execFind client (Just pageFilter) (Finite pageSize) (Just (mkKey lastId1))
        let p2 = Array.take pageSize p2Raw
        rowIds (p1 <> p2) =? Array.take (pageSize * 2) (rowIds allPage)

  it "uses HNSW, RUM, One-Time Filter InitPlan and materialized fts CTE in EXPLAIN plans" \{ client } -> do
    planSem <- explainPlan client (mkSem lexicalWeight SlowerSomethingBetterThanQuickNothing "roman sur la solitude en mer")
    String.contains (String.Pattern "value_embedding_hnsw") planSem =? true
    String.contains (String.Pattern "One-Time Filter") planSem =? true

    planHyb <- explainPlan client (mkHybrid SlowerSomethingBetterThanQuickNothing "roman sur la solitude en mer")
    String.contains (String.Pattern "value_embedding_hnsw") planHyb =? true
    String.contains (String.Pattern "value_tsvector") planHyb =? true
    String.contains (String.Pattern "CTE fts_1") planHyb =? true
    String.contains (String.Pattern "search.expand_query") planHyb =? false

    let authorFilter = ByValuePair [ "author", "id" ] StrictlyEquals_ (writeImpl "auth_laurent")
    planFilt <- explainPlan client (And authorFilter (mkHybrid SlowerSomethingBetterThanQuickNothing "souvenirs de famille et maison"))
    String.contains (String.Pattern "value_author_id") planFilt =? true
    String.contains (String.Pattern "One-Time Filter") planFilt =? true
    String.contains (String.Pattern "CTE fts_2") planFilt =? true

  it "serves ByValueSimilarToKey via pure HNSW vector lookup without @Python calls on read" \{ client } -> do
    let
      simFilter = And
        (ByValueSimilarToKey lexicalWeight { e: SlowerSomethingBetterThanQuickNothing, key: mkKey "algo_travail" })
        (ByValuePair [ "id" ] StrictlyNotEquals_ (writeImpl "algo_travail"))

    Array.length (collectSemanticQueries simFilter) =? 0

    simRes <- execFind client (Just simFilter) (Finite defaultTopLimit) Nothing
    topId simRes =? Just "ia_traduction"
    Array.elem "algo_travail" (rowIds simRes) =? false

    simMissing <- execFind client (Just (ByValueSimilarToKey lexicalWeight { e: SlowerSomethingBetterThanQuickNothing, key: mkKey "non_existent_id" })) (Finite defaultTopLimit) Nothing
    Array.length simMissing =? 0

    planSim <- explainPlan client simFilter
    String.contains (String.Pattern "value_embedding_hnsw") planSim =? true
    String.contains (String.Pattern "CTE _octo_ref_1") planSim =? true
    String.contains (String.Pattern "One-Time Filter") planSim =? true
