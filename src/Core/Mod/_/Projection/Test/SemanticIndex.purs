module Core.Mod.Projection.Test.SemanticIndex where

import Proem

import Core.Mod.Projection.Finder.Expectation.Expectation (Expectation(..))
import Core.Mod.Projection.Finder.Filter
  ( Filter(..)
  , defaultInnerWeightA
  , defaultInnerWeightB
  , defaultInnerWeightC
  , defaultInnerWeightD
  , fold
  )
import Core.Mod.Projection.SearchIndex
  ( class HasSemanticField
  , class HasSemanticIndex
  , EveryTextIndexesWithWeightA
  , EveryTextWithA
  , EveryTextWithB
  , FullTextOnlyB
  , No
  , RawIndexOnly
  , SemanticA
  , SemanticB
  , SemanticD
  , SemanticIndexOnlyB
  , SemanticIndexOnlyC
  , everyTextIndexesWithWeightA
  , everyTextIndexesWithWeightB
  , extractIndexPaths
  , fullTextIndexOnlyWithWeightB
  , rawIndexOnly
  , semanticIndexOnlyWithWeightB
  , semanticIndexOnlyWithWeightC
  , withSemanticA
  , withSemanticB
  , withSemanticD
  )
import Effect.Aff (Aff)
import Test.Spec (SpecT, describe, it)
import Test.Util.Assert ((=?))
import Type.Proxy (Proxy(..))

fullModuleName :: String
fullModuleName = "Core.Mod.Projection.Test.SemanticIndex"

-- Type-level proof: a deeply nested semantic field resolves HasSemanticIndex.
type NestedSemanticIndexes =
  { id :: RawIndexOnly Int
  , meta ::
      { slug :: RawIndexOnly String
      , summary :: SemanticIndexOnlyB String
      }
  }

proveNestedHasSemantic :: ∀ a. HasSemanticIndex a => Proxy a -> Boolean
proveNestedHasSemantic _ = true

-- Type-level proof: a projection with zero semantic fields resolves HasSemanticField _ No.
type LexicalOnlyIndexes =
  { id :: RawIndexOnly Int
  , title :: EveryTextIndexesWithWeightA String
  , meta :: { author :: EveryTextIndexesWithWeightA String }
  }

proveNoSemantic :: ∀ a. HasSemanticField a No => Proxy a -> Boolean
proveNoSemantic _ = true

-- Mixed FTS and orthogonal Semantic priorities (e.g. FullText B + Semantic D).
type ArticleSampleIndexes =
  { id :: RawIndexOnly Int
  , title :: EveryTextWithA SemanticA String
  , content :: FullTextOnlyB SemanticD String
  , summary :: SemanticIndexOnlyC String
  , books ::
      { names :: EveryTextWithB SemanticB (Array String)
      }
  }

sampleNeeds :: ArticleSampleIndexes
sampleNeeds =
  { id: rawIndexOnly
  , title: withSemanticA everyTextIndexesWithWeightA
  , content: withSemanticD fullTextIndexOnlyWithWeightB
  , summary: semanticIndexOnlyWithWeightC
  , books:
      { names: withSemanticB everyTextIndexesWithWeightB
      }
  }

lexicalWeight :: Number
lexicalWeight = 1.0

semanticWeight :: Number
semanticWeight = 0.8

spec :: SpecT Aff Ɩ Aff Ɩ
spec = describe fullModuleName do
  it "resolves HasSemanticIndex for nested and mixed semantic index declarations" do
    proveNestedHasSemantic (Proxy @NestedSemanticIndexes) =? true
    proveNestedHasSemantic (Proxy @ArticleSampleIndexes) =? true
    proveNoSemantic (Proxy @LexicalOnlyIndexes) =? true
    -- Ensure standalone semanticIndexOnlyWithWeightB type-checks as well.
    let _standalone = semanticIndexOnlyWithWeightB :: SemanticIndexOnlyB String
    η ι

  it "extracts raw, normalized, full-text and semantic priority paths accurately" do
    let { raw, normalized, fullTextA, fullTextB, semanticA, semanticB, semanticC, semanticD } = extractIndexPaths [] sampleNeeds
    raw =? [ [ "books", "names" ], [ "id" ], [ "title" ] ]
    normalized =? [ [ "books", "names" ], [ "title" ] ]
    fullTextA =? [ [ "title" ] ]
    fullTextB =? [ [ "books", "names" ], [ "content" ] ]
    semanticA =? [ [ "title" ] ]
    semanticB =? [ [ "books", "names" ] ]
    semanticC =? [ [ "summary" ] ]
    semanticD =? [ [ "content" ] ]

  it "folds hybrid lexical and semantic filter expressions" do
    let
      lexNode :: Filter String
      lexNode = ByValueLexicalMatches lexicalWeight
        { a: defaultInnerWeightA
        , b: defaultInnerWeightB
        , c: defaultInnerWeightC
        , d: defaultInnerWeightD
        , e: QuickNothingBetterThanSlowerSomething
        , val: "solitude mer"
        }

      semNode :: Filter String
      semNode = ByValueSemanticMatches semanticWeight
        { e: SlowerSomethingBetterThanQuickNothing
        , val: "roman sur la solitude en mer"
        }

      rendered :: String
      rendered = renderFilter (Or lexNode semNode)

    rendered =? "(lex(1.0,solitude mer) OR sem(0.8,SlowerSomethingBetterThanQuickNothing,roman sur la solitude en mer))"
  where
  renderFilter :: Filter String -> String
  renderFilter = fold
    (κ "key")
    (\t -> "type:" <> t)
    (\_ _ _ -> "pair")
    (\w _ _ _ _ _ q -> "lex(" <> show w <> "," <> q <> ")")
    (\w e q -> "sem(" <> show w <> "," <> show e <> "," <> q <> ")")
    (\w _ _ -> "sim(" <> show w <> ")")
    (κ "true")
    (κ "false")
    (\a b -> "(" <> a <> " AND " <> b <> ")")
    (\a b -> "(" <> a <> " OR " <> b <> ")")
    (\a -> "NOT " <> a)
