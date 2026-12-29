module Infra.Projection.Postgres.Finder.Test.Integration.SearchArticlesQualitative where

import Proem

import Config.InternalConfig (internalConfig)
import Control.Monad.Error.Class (catchError, throwError)
import Control.Monad.Except (runExcept)
import Core.Feat.Review.Message.Query.SearchArticles.Projection.Projection (Article, ArticleFilter(..), SearchArticlesProjection)
import Core.Mod.Projection.Finder.Expectation.Expectation (Expectation(..))
import Core.Mod.Projection.Finder.Filter (Filter, Limit(..), compile)
import Core.Mod.Projection.Projection (indexPaths)
import Data.Array as Array
import Data.Either (Either(..))
import Data.Foldable (traverse_)
import Data.Map as Map
import Data.Maybe (Maybe(..))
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
import Test.Util.Assert ((=?))
import Type.Row (type (+))
import Yoga.JSON (readImpl, writeImpl)

fullModuleName :: String
fullModuleName = "Infra.Projection.Postgres.Finder.Test.Integration.SearchArticlesQualitative"

schemaName :: String
schemaName = "proj_test_search_articles_qualitative"

tableName :: String
tableName = "articles"

topResultLimit :: Int
topResultLimit = 5

filterWeight :: Number
filterWeight = 1.0

type MockArticle =
  { id :: String
  , title :: String
  , lead :: String
  , notes :: String
  , sources :: String
  , content :: String
  , author :: { id :: String, name :: String }
  , books :: { ids :: Array String, names :: Array String, authors :: { ids :: Array String, names :: Array String }, hasAtLeastOneCover :: Boolean }
  }

type QualitativeCase =
  { label :: String
  , q :: String
  , exp :: Expectation
  , expected :: Maybe String
  , checkSemEmpty :: Boolean
  }

type QualitativeContext =
  { dbName :: String
  , client :: Postgres.Client
  }

corpus :: Array MockArticle
corpus =
  [ { id: "mer_phare"
    , title: "L'odyssée immobile"
    , lead: "Un récit contemplatif sur l'isolement d'un gardien de phare face à l'océan Atlantique."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_1", name: "Camille Moreau" }
    , books: { ids: [ "b1" ], names: [ "L'Archipel des brumes" ], authors: { ids: [ "ba1" ], names: [ "Claire Delacroix" ] }, hasAtLeastOneCover: true }
    , content: "Publié pour la rentrée littéraire chez un éditeur indépendant, le personnage consigne ses lectures de philosophie antique, ses réparations sur la lentille de Fresnel et ses souvenirs d'enfance dans une ferme du Limousin, tandis que les rares visites du ravitailleur rappellent la dureté des villages côtiers bretons."
    }
  , { id: "deuil_pere"
    , title: "Ce qui reste après l'absence"
    , lead: "L'auteur explore avec pudeur la perte d'un père et le lent travail de reconstruction familiale."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_2", name: "Thomas Renard" }
    , books: { ids: [ "b2" ], names: [ "Les Chambres vides" ], authors: { ids: [ "ba2" ], names: [ "Mathieu Laurent" ] }, hasAtLeastOneCover: true }
    , content: "Le livre s'ouvre sur le tri d'une bibliothèque poussiéreuse au milieu des cartons de vinyles de jazz, des factures jaunies et des outils de bricolage. Les frères et soeurs négocient la vente de la maison et l'héritage. Un long passage évoque l'apprentissage du piano au conservatoire municipal des années 1980."
    }
  , { id: "algo_travail"
    , title: "L'empire des algorithmes"
    , lead: "Un essai critique sur l'économie de l'attention, la marchandisation des données et l'automatisation du travail."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_1", name: "Camille Moreau" }
    , books: { ids: [ "b3" ], names: [ "La Servitude connectée" ], authors: { ids: [ "ba3" ], names: [ "Éric Sadin" ] }, hasAtLeastOneCover: true }
    , content: "L'essayiste s'appuie sur des entretiens auprès de livreurs à vélo et de modérateurs de contenus. Du taylorisme aux plateformes contemporaines, le pilotage algorithmique réduit l'autonomie professionnelle et appelle une réponse démocratique devant les tribunaux européens."
    }
  , { id: "polar_kyoto"
    , title: "Brume sur Kyoto"
    , lead: "Un inspecteur méthodique enquête sur une série de disparitions mystérieuses dans les quartiers anciens de l'ancienne capitale impériale."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_3", name: "Sophie Girard" }
    , books: { ids: [ "b4" ], names: [ "Les Ombres du sanctuaire" ], authors: { ids: [ "ba4" ], names: [ "Keigo Higashino" ] }, hasAtLeastOneCover: true }
    , content: "Traduit pour la première fois en français, l'action se déploie au coeur de l'hiver entre ateliers de céramique traditionnelle et maisons de thé, autour de procédures de la police préfectorale et d'un indice dissimulé dans une recette de pâtisserie saisonnière."
    }
  , { id: "ia_traduction"
    , title: "Traduire à l'heure des machines"
    , lead: "Débat entre maisons d'édition, juristes du droit d'auteur et traducteurs littéraires face aux intelligences artificielles."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_1", name: "Camille Moreau" }
    , books: { ids: [ "b5" ], names: [ "La Voix et le Code" ], authors: { ids: [ "ba5" ], names: [ "Sonia Vasseur" ] }, hasAtLeastOneCover: true }
    , content: "Enquête collective donnant la parole aux professionnels du livre confrontés à la traduction neuronale. Une partie juridique examine les contrats types, la rémunération des droits dérivés et les recours européens sur l'entraînement de modèles."
    }
  , { id: "ernaux_memoire"
    , title: "Écrire la mémoire collective"
    , lead: "Relecture de l'oeuvre autobiographique et sociologique d'une prix Nobel de littérature qui traverse soixante ans de société française."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_2", name: "Thomas Renard" }
    , books: { ids: [ "b6" ], names: [ "Les Années" ], authors: { ids: [ "ba6" ], names: [ "Annie Ernaux" ] }, hasAtLeastOneCover: true }
    , content: "À partir de photographies jaunies, de refrains populaires et de dîners de famille en Normandie, l'autrice tisse une autobiographie impersonnelle où la condition féminine, le transfuge de classe et la consommation de masse s'entrelacent."
    }
  , { id: "zola_germinal"
    , title: "La révolte des corons"
    , lead: "Nouvelle édition critique du grand roman naturaliste consacré aux mineurs du Nord au XIXe siècle."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_3", name: "Sophie Girard" }
    , books: { ids: [ "b7" ], names: [ "Germinal" ], authors: { ids: [ "ba7" ], names: [ "Émile Zola" ] }, hasAtLeastOneCover: true }
    , content: "Étienne Lantier descend au fond de la fosse Le Voreux et découvre la misère ouvrière, les baisses de salaires et la grève qui embrase le bassin houiller."
    }
  , { id: "greve_usine"
    , title: "Chronique d'une grève ouvrière"
    , lead: "Reportage au coeur des luttes sociales dans les bassins industriels et miniers en reconversion."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_2", name: "Thomas Renard" }
    , books: { ids: [ "b8" ], names: [ "Les Hauts-Fourneaux éteints" ], authors: { ids: [ "ba8" ], names: [ "Lucie Fabre" ] }, hasAtLeastOneCover: true }
    , content: "Un sociologue suit pendant dix-huit mois des syndicalistes et anciens ouvriers qui organisent le blocage de leur site face à la fermeture programmée."
    }
  , { id: "cuisine_levant"
    , title: "Saveurs du bassin méditerranéen"
    , lead: "Recettes ensoleillées autour des légumes rôtis, des épices levantines et des grandes tables partagées."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_3", name: "Sophie Girard" }
    , books: { ids: [ "b9" ], names: [ "Huile d'olive et romarin" ], authors: { ids: [ "ba9" ], names: [ "Yotam Ottolenghi" ] }, hasAtLeastOneCover: true }
    , content: "Cent vingt préparations de Jérusalem, d'Athènes et de Palerme : mélasse de grenade, zaatar, citrons confits, tahini artisanal, pains plats cuits à la poêle et figues rôties à la fleur d'oranger."
    }
  , { id: "montagne_alpes"
    , title: "Vers les hauts sommets"
    , lead: "Carnet d'expédition dans les Alpes hivernales, méditation sur l'effort physique, le vertige et la liberté en altitude."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_1", name: "Camille Moreau" }
    , books: { ids: [ "b10" ], names: [ "La Face nord" ], authors: { ids: [ "ba10" ], names: [ "Sylvain Tesson" ] }, hasAtLeastOneCover: true }
    , content: "Écrit entre Chamonix et la vallée d'Aoste, le journal évoque le cramponnage sur glace vive et les conséquences du réchauffement climatique : fonte du permafrost, recul de la Mer de Glace et adaptation des guides."
    }
  , { id: "bd_station"
    , title: "Chroniques orbitales"
    , lead: "Bande dessinée de science-fiction se déroulant dans une colonie spatiale en déclin, mêlant dessin expressionniste et fable écologique."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_2", name: "Thomas Renard" }
    , books: { ids: [ "b11" ], names: [ "Station Zéro" ], authors: { ids: [ "ba11" ], names: [ "Enki Bilal" ] }, hasAtLeastOneCover: true }
    , content: "L'intrigue suit une botaniste entretenant la dernière serre hydroponique d'un vaisseau-cité privé de contact avec la Terre depuis trois générations, entre rationnement d'eau et mémoire d'une planète bleue."
    }
  , { id: "librairies_indep"
    , title: "Résister au clic unique"
    , lead: "Enquête sur l'économie du livre en France, le prix unique et la vitalité des librairies indépendantes face au e-commerce."
    , notes: ""
    , sources: ""
    , author: { id: "auth_redac_1", name: "Camille Moreau" }
    , books: { ids: [ "b12" ], names: [ "Le Comptoir des livres" ], authors: { ids: [ "ba12" ], names: [ "Julien Mercier" ] }, hasAtLeastOneCover: true }
    , content: "Le journaliste observe le quotidien des libraires et revient sur la genèse de la loi Lang de 1981, les batailles parlementaires, les frais de port minimaux et le rôle social des clubs de lecture."
    }
  ]

qualitativeCases :: Array QualitativeCase
qualitativeCases =
  [ { label: "exact_title", q: "L'odyssée immobile", exp: QuickNothingBetterThanSlowerSomething, expected: Just "mer_phare", checkSemEmpty: false }
  , { label: "exact_book", q: "Germinal", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "zola_germinal", checkSemEmpty: false }
  , { label: "exact_author", q: "Keigo Higashino", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "polar_kyoto", checkSemEmpty: false }
  , { label: "exact_detail", q: "loi Lang", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "librairies_indep", checkSemEmpty: false }
  , { label: "exact_rare", q: "Fresnel", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "mer_phare", checkSemEmpty: false }
  , { label: "typo_author_1", q: "Higashno", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "polar_kyoto", checkSemEmpty: false }
  , { label: "typo_author_2", q: "Anie Erno", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "ernaux_memoire", checkSemEmpty: false }
  , { label: "concept_mer", q: "roman sur la solitude en mer", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "mer_phare", checkSemEmpty: false }
  , { label: "concept_deuil", q: "livre sur la perte d'un proche et le deuil", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "deuil_pere", checkSemEmpty: false }
  , { label: "concept_polar", q: "roman policier au Japon", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "polar_kyoto", checkSemEmpty: false }
  , { label: "concept_ia", q: "droits d'auteur et intelligence artificielle dans l'édition", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "ia_traduction", checkSemEmpty: false }
  , { label: "concept_cuisine", q: "cuisine végétarienne du Moyen-Orient", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "cuisine_levant", checkSemEmpty: false }
  , { label: "body_detail", q: "fonte du permafrost", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "montagne_alpes", checkSemEmpty: false }
  , { label: "concept_bd_sf", q: "BD écologie vaisseau spatial", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "bd_station", checkSemEmpty: false }
  , { label: "noise_tractor_strict", q: "réparation boîte de vitesse tracteur agricole diesel", exp: QuickNothingBetterThanSlowerSomething, expected: Nothing, checkSemEmpty: true }
  , { label: "noise_tractor_wide", q: "réparation boîte de vitesse tracteur agricole diesel", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "mer_phare", checkSemEmpty: true }
  , { label: "noise_clutch_strict", q: "vidange courroie distribution embrayage camionnette", exp: QuickNothingBetterThanSlowerSomething, expected: Nothing, checkSemEmpty: true }
  , { label: "noise_clutch_wide", q: "vidange courroie distribution embrayage camionnette", exp: SlowerSomethingBetterThanQuickNothing, expected: Just "zola_germinal", checkSemEmpty: true }
  ]

decodeIdScore :: Foreign -> Maybe (Tuple String Number)
decodeIdScore row =
  case runExcept (Tuple <$> (readProp "value" row >>= readProp "id" >>= readImpl) <*> (readProp "score" row >>= readImpl)) of
    Right t -> Just t
    Left _ -> Nothing

runEdge :: ∀ a. Postgres.Client -> Run (Postgres.READER_POSTGRES_EDGE_CLIENT + EFFECT + AFF + ()) a -> Aff a
runEdge client ma = runBaseAff' (Postgres.runPostgresEdgeClientReader client ma)

setupContext :: Aff QualitativeContext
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
      realPaths = indexPaths @SearchArticlesProjection "article"
      prepared = corpus <#> \art ->
        let
          rawJson = writeImpl art
          normJson = injectSearchOptimizedFields realPaths rawJson
          parts = extractSemanticParts realPaths rawJson
          hash = semanticPartsHash parts ??⇒ ""
        in
          { art, normJson, parts, hash }

    runEdge client do
      ø $ Postgres.queryCountEdge (tableCreationSql schemaName tableName realPaths) []

    resolved <- runEdge client $ resolvePassageEmbeddings (prepared <#> \{ hash, parts } -> { hash, parts })
    Map.size resolved.embeddings =? Array.length corpus

    runEdge client do
      let upsertSql = "INSERT INTO " <> schemaName <> "." <> tableName <> " (key, key_aliases, value, value_embedding) VALUES ($1, $2, $3, $4::halfvec)"
      prepared # traverse_ \{ art, normJson, hash } ->
        ø $ Postgres.queryCountEdge upsertSql
          [ writeImpl art.id, writeImpl ([] :: Array String), normJson, writeImpl (Map.lookup hash resolved.embeddings) ]

teardownContext :: QualitativeContext -> Aff Ɩ
teardownContext { dbName, client } = do
  Postgres.closeClient client
  dropTestEdgeDb internalConfig.db.edge dbName

execArticleFilter :: Postgres.Client -> Expectation -> ArticleFilter -> Aff (Array (Tuple String Number))
execArticleFilter client exp articleFilter = do
  let compiledFilter :: Filter Article
      compiledFilter = compile exp articleFilter
  embMap <- runEdge client (resolveQueryEmbeddings (collectSemanticQueries compiledFilter))
  let compiled = compileFindQuery schemaName tableName embMap { limit: Finite topResultLimit, after: Nothing, sort: [], filter: Just compiledFilter }
  rows <- runEdge client (Postgres.queryEdge compiled.sql compiled.params)
  η (Array.mapMaybe decodeIdScore rows)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = beforeAll setupContext $ afterAll teardownContext $ describe fullModuleName do
  it "exposes expected semantic buckets on SearchArticlesProjection and round-trips ArticleFilter JSON" \_ -> do
    let { semanticA, semanticB, semanticC, semanticD } = indexPaths @SearchArticlesProjection "article"
    semanticA =? [ [ "title" ] ]
    Array.elem [ "books", "names" ] semanticB =? true
    Array.elem [ "lead" ] semanticB =? true
    Array.elem [ "author", "name" ] semanticC =? true
    Array.elem [ "books", "authors", "names" ] semanticC =? true
    semanticD =? [ [ "content" ] ]

    let
      semFilter = ArticleSemanticMatches { query: "solitude en mer", weight: filterWeight }
      hybFilter = ArticleHybridMatches { query: "roman policier", weight: filterWeight }
    runExcept (readImpl (writeImpl semFilter)) =? Right semFilter
    runExcept (readImpl (writeImpl hybFilter)) =? Right hybFilter

  it "ranks all exact, typo, conceptual and body-detail queries #1 with zero semantic false positives on noise" \{ client } -> do
    qualitativeCases # traverse_ \{ q, exp, expected, checkSemEmpty } -> do
      lex <- execArticleFilter client exp (ArticleMatches { query: q, weight: filterWeight })
      sem <- execArticleFilter client exp (ArticleSemanticMatches { query: q, weight: filterWeight })
      hyb <- execArticleFilter client exp (ArticleHybridMatches { query: q, weight: filterWeight })

      when checkSemEmpty do
        Array.length sem =? 0
        map (\(Tuple id _) -> id) hyb =? map (\(Tuple id _) -> id) lex

      case expected of
        Just expId -> map (\(Tuple id _) -> id) (Array.head hyb) =? Just expId
        Nothing -> Array.length hyb =? 0
