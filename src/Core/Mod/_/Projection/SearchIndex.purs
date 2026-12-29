module Core.Mod.Projection.SearchIndex where

import Proem

import Data.Array as Array
import Data.Maybe (Maybe(..))
import Data.Symbol (class IsSymbol)
import Prim.Row as Row
import Prim.RowList (class RowToList, Cons, Nil, RowList)
import Record as Record
import Type.Proxy (Proxy(..))
import Util.Type.Record (class UnwrapRecord)
import Util.Type.Row.Row (class RecordKeysMatch, class RecordKeysOverlap)
import Util.Type.Row.HasNestedKey (class HasNestedKeys)

type Path = Array String

type IndexPaths =
  { raw :: Array Path
  , normalized :: Array Path
  , fullTextA :: Array Path
  , fullTextB :: Array Path
  , fullTextC :: Array Path
  , fullTextD :: Array Path
  , inverted :: Array Path
  , semanticA :: Array Path
  , semanticB :: Array Path
  , semanticC :: Array Path
  , semanticD :: Array Path
  }

data Yes
data No

data YesWithWeightA
data YesWithWeightB
data YesWithWeightC
data YesWithWeightD

type SemanticA = YesWithWeightA
type SemanticB = YesWithWeightB
type SemanticC = YesWithWeightC
type SemanticD = YesWithWeightD

data FtsWeight = A | B | C | D

derive instance Eq FtsWeight

type RawIndexOnly a = IndexNeeds Yes No No No No a
type InvertedIndexOnly a = IndexNeeds No No No Yes No a

type EveryTextIndexesWithWeightA a = IndexNeeds Yes Yes YesWithWeightA No No a
type EveryTextIndexesWithWeightB a = IndexNeeds Yes Yes YesWithWeightB No No a
type EveryTextIndexesWithWeightC a = IndexNeeds Yes Yes YesWithWeightC No No a
type EveryTextIndexesWithWeightD a = IndexNeeds Yes Yes YesWithWeightD No No a

type FullTextIndexOnlyA a = IndexNeeds No No YesWithWeightA No No a
type FullTextIndexOnlyB a = IndexNeeds No No YesWithWeightB No No a
type FullTextIndexOnlyC a = IndexNeeds No No YesWithWeightC No No a
type FullTextIndexOnlyD a = IndexNeeds No No YesWithWeightD No No a

type EveryTextWithA s a = IndexNeeds Yes Yes YesWithWeightA No s a
type EveryTextWithB s a = IndexNeeds Yes Yes YesWithWeightB No s a
type EveryTextWithC s a = IndexNeeds Yes Yes YesWithWeightC No s a
type EveryTextWithD s a = IndexNeeds Yes Yes YesWithWeightD No s a

type FullTextOnlyA s a = IndexNeeds No No YesWithWeightA No s a
type FullTextOnlyB s a = IndexNeeds No No YesWithWeightB No s a
type FullTextOnlyC s a = IndexNeeds No No YesWithWeightC No s a
type FullTextOnlyD s a = IndexNeeds No No YesWithWeightD No s a

type SemanticIndexOnlyA a = IndexNeeds No No No No YesWithWeightA a
type SemanticIndexOnlyB a = IndexNeeds No No No No YesWithWeightB a
type SemanticIndexOnlyC a = IndexNeeds No No No No YesWithWeightC a
type SemanticIndexOnlyD a = IndexNeeds No No No No YesWithWeightD a

newtype IndexNeeds
  (r :: Type) -- raw
  (n :: Type) -- normalized
  (f :: Type) -- full text search
  (i :: Type) -- inverted
  (s :: Type) -- semantic (vector embedding)
  (a :: Type) =
  IndexNeeds
    { raw :: Boolean
    , normalized :: Boolean
    , fullText :: Maybe FtsWeight
    , inverted :: Boolean
    , semantic :: Maybe FtsWeight
    }

class IsScalar (a :: Type)

instance IsScalar String
instance IsScalar Boolean
instance IsScalar Int
instance IsScalar a => IsScalar (Maybe a)
instance IsScalar (Array a)

class (IsScalar a) <= IsText (a :: Type)

class IsInverted (a :: Type)

instance IsText String
instance IsText a => IsText (Maybe a)
instance IsText a => IsText (Array a)

instance IsInverted (Array a)

rawIndexOnly :: ∀ a. IsScalar a => RawIndexOnly a
rawIndexOnly = IndexNeeds
  { raw: true
  , normalized: false
  , fullText: Nothing
  , inverted: false
  , semantic: Nothing
  }

invertedIndexOnly :: ∀ a. IsInverted a => InvertedIndexOnly a
invertedIndexOnly = IndexNeeds
  { raw: false
  , normalized: false
  , fullText: Nothing
  , inverted: true
  , semantic: Nothing
  }

everyTextIndexesWithWeightA :: ∀ a. IsText a => EveryTextIndexesWithWeightA a
everyTextIndexesWithWeightA = IndexNeeds
  { raw: true
  , normalized: true
  , fullText: Just A
  , inverted: false
  , semantic: Nothing
  }

everyTextIndexesWithWeightB :: ∀ a. IsText a => EveryTextIndexesWithWeightB a
everyTextIndexesWithWeightB = IndexNeeds
  { raw: true
  , normalized: true
  , fullText: Just B
  , inverted: false
  , semantic: Nothing
  }

everyTextIndexesWithWeightC :: ∀ a. IsText a => EveryTextIndexesWithWeightC a
everyTextIndexesWithWeightC = IndexNeeds
  { raw: true
  , normalized: true
  , fullText: Just C
  , inverted: false
  , semantic: Nothing
  }

everyTextIndexesWithWeightD :: ∀ a. IsText a => EveryTextIndexesWithWeightD a
everyTextIndexesWithWeightD = IndexNeeds
  { raw: true
  , normalized: true
  , fullText: Just D
  , inverted: false
  , semantic: Nothing
  }

fullTextIndexOnlyWithWeightA :: ∀ a. IsText a => FullTextIndexOnlyA a
fullTextIndexOnlyWithWeightA = IndexNeeds
  { raw: false
  , normalized: false
  , fullText: Just A
  , inverted: false
  , semantic: Nothing
  }

fullTextIndexOnlyWithWeightB :: ∀ a. IsText a => FullTextIndexOnlyB a
fullTextIndexOnlyWithWeightB = IndexNeeds
  { raw: false
  , normalized: false
  , fullText: Just B
  , inverted: false
  , semantic: Nothing
  }

fullTextIndexOnlyWithWeightC :: ∀ a. IsText a => FullTextIndexOnlyC a
fullTextIndexOnlyWithWeightC = IndexNeeds
  { raw: false
  , normalized: false
  , fullText: Just C
  , inverted: false
  , semantic: Nothing
  }

fullTextIndexOnlyWithWeightD :: ∀ a. IsText a => FullTextIndexOnlyD a
fullTextIndexOnlyWithWeightD = IndexNeeds
  { raw: false
  , normalized: false
  , fullText: Just D
  , inverted: false
  , semantic: Nothing
  }

semanticIndexOnlyWithWeightA :: ∀ a. IsText a => SemanticIndexOnlyA a
semanticIndexOnlyWithWeightA = IndexNeeds
  { raw: false
  , normalized: false
  , fullText: Nothing
  , inverted: false
  , semantic: Just A
  }

semanticIndexOnlyWithWeightB :: ∀ a. IsText a => SemanticIndexOnlyB a
semanticIndexOnlyWithWeightB = IndexNeeds
  { raw: false
  , normalized: false
  , fullText: Nothing
  , inverted: false
  , semantic: Just B
  }

semanticIndexOnlyWithWeightC :: ∀ a. IsText a => SemanticIndexOnlyC a
semanticIndexOnlyWithWeightC = IndexNeeds
  { raw: false
  , normalized: false
  , fullText: Nothing
  , inverted: false
  , semantic: Just C
  }

semanticIndexOnlyWithWeightD :: ∀ a. IsText a => SemanticIndexOnlyD a
semanticIndexOnlyWithWeightD = IndexNeeds
  { raw: false
  , normalized: false
  , fullText: Nothing
  , inverted: false
  , semantic: Just D
  }

withSemanticA :: ∀ r n f i a. IsText a => IndexNeeds r n f i No a -> IndexNeeds r n f i YesWithWeightA a
withSemanticA (IndexNeeds cfg) = IndexNeeds (cfg { semantic = Just A })

withSemanticB :: ∀ r n f i a. IsText a => IndexNeeds r n f i No a -> IndexNeeds r n f i YesWithWeightB a
withSemanticB (IndexNeeds cfg) = IndexNeeds (cfg { semantic = Just B })

withSemanticC :: ∀ r n f i a. IsText a => IndexNeeds r n f i No a -> IndexNeeds r n f i YesWithWeightC a
withSemanticC (IndexNeeds cfg) = IndexNeeds (cfg { semantic = Just C })

withSemanticD :: ∀ r n f i a. IsText a => IndexNeeds r n f i No a -> IndexNeeds r n f i YesWithWeightD a
withSemanticD (IndexNeeds cfg) = IndexNeeds (cfg { semantic = Just D })

class OrFlag (a :: Type) (b :: Type) (out :: Type) | a b -> out

instance OrFlag Yes b Yes
else instance OrFlag No b b

class HasSemanticField (ty :: Type) (out :: Type) | ty -> out

instance HasSemanticField (IndexNeeds r n f i No a) No
else instance HasSemanticField (IndexNeeds r n f i s a) Yes
else instance (RowToList row rl, HasSemanticFieldRL rl out) => HasSemanticField (Record row) out

class HasSemanticFieldRL (rl :: RowList Type) (out :: Type) | rl -> out

instance HasSemanticFieldRL Nil No
instance
  ( HasSemanticField ty headOut
  , HasSemanticFieldRL tail tailOut
  , OrFlag headOut tailOut out
  ) =>
  HasSemanticFieldRL (Cons sym ty tail) out

class HasSemanticIndex (indexes :: Type)

instance HasSemanticField indexes Yes => HasSemanticIndex indexes

class ExtractIndexPaths a where
  extractIndexPaths :: Path -> a -> IndexPaths

instance ExtractIndexPaths (IndexNeeds r n fts i s a) where
  extractIndexPaths prefix (IndexNeeds needs) =
    { raw: needs.raw ? [ prefix ] ↔ []
    , normalized: needs.normalized ? [ prefix ] ↔ []
    , fullTextA: needs.fullText == Just A ? [ prefix ] ↔ []
    , fullTextB: needs.fullText == Just B ? [ prefix ] ↔ []
    , fullTextC: needs.fullText == Just C ? [ prefix ] ↔ []
    , fullTextD: needs.fullText == Just D ? [ prefix ] ↔ []
    , inverted: needs.inverted ? [ prefix ] ↔ []
    , semanticA: needs.semantic == Just A ? [ prefix ] ↔ []
    , semanticB: needs.semantic == Just B ? [ prefix ] ↔ []
    , semanticC: needs.semantic == Just C ? [ prefix ] ↔ []
    , semanticD: needs.semantic == Just D ? [ prefix ] ↔ []
    }

instance
  (RowToList row rl
  , ExtractIndexPathsInRowList rl row
  ) =>
  ExtractIndexPaths (Record row) where
  extractIndexPaths prefix rec =
    extractIndexPathsInRowList @rl prefix rec

class ExtractIndexPathsInRowList (rl :: RowList Type) (row :: Row Type) | rl -> row where
  extractIndexPathsInRowList :: Path -> Record row -> IndexPaths

instance ExtractIndexPathsInRowList Nil row where
  extractIndexPathsInRowList _ _ =
    { raw: []
    , normalized: []
    , fullTextA: []
    , fullTextB: []
    , fullTextC: []
    , fullTextD: []
    , inverted: []
    , semanticA: []
    , semanticB: []
    , semanticC: []
    , semanticD: []
    }

instance
  (IsSymbol sym
  , Row.Cons sym ty tailRow row
  , ExtractIndexPaths ty
  , ExtractIndexPathsInRowList tail row
  ) =>
  ExtractIndexPathsInRowList (Cons sym ty tail) row where
  extractIndexPathsInRowList prefix rec =
    let
      sym = ᴠ @sym
      newPrefix = Array.snoc prefix sym
      val = Record.get (Proxy @sym) rec
      headRes = extractIndexPaths newPrefix val
      tailRes = extractIndexPathsInRowList @tail prefix rec
    in
      { raw: headRes.raw <> tailRes.raw
      , normalized: headRes.normalized <> tailRes.normalized
      , fullTextA: headRes.fullTextA <> tailRes.fullTextA
      , fullTextB: headRes.fullTextB <> tailRes.fullTextB
      , fullTextC: headRes.fullTextC <> tailRes.fullTextC
      , fullTextD: headRes.fullTextD <> tailRes.fullTextD
      , inverted: headRes.inverted <> tailRes.inverted
      , semanticA: headRes.semanticA <> tailRes.semanticA
      , semanticB: headRes.semanticB <> tailRes.semanticB
      , semanticC: headRes.semanticC <> tailRes.semanticC
      , semanticD: headRes.semanticD <> tailRes.semanticD
      }

class ValidateIndexNeeds (needs :: Type) (centralValues :: Type)

instance
  (RecordKeysMatch (Record needsRow) (Record centralValuesRow)
  , RowToList needsRow needsRowList
  , ValidateIndexNeedsRL needsRowList centralValuesRow
  ) =>
  ValidateIndexNeeds (Record needsRow) (Record centralValuesRow)

class ValidateIndexNeedsRL (needsRowList :: RowList Type) (centralValues :: Row Type)

instance ValidateIndexNeedsRL Nil centralValues

instance
  (Row.Cons key centralValue whatever centralValues
  , UnwrapRecord centralValue centralValueRow
  , ValidateIndexNeeds_ needRow centralValueRow
  , ValidateIndexNeedsRL tail centralValues
  ) =>
  ValidateIndexNeedsRL (Cons key (Record needRow) tail) centralValues

class ValidateIndexNeeds_ (needs :: Row Type) (centralValueTypes :: Row Type)

instance
  (RecordKeysOverlap (Record needs) (Record centralValueTypes)
  , RowToList needs needsRowList
  , ValidateIndexNeedsRL_ needsRowList centralValueTypes
  ) =>
  ValidateIndexNeeds_ needs centralValueTypes

class ValidateIndexNeedsRL_ (needsRowList :: RowList Type) (centralValueTypes :: Row Type)

instance ValidateIndexNeedsRL_ Nil centralValueTypes

instance
  (Row.Cons key centralValueType whatever centralValueTypes
  , ValidateIndexNeedsRL_ tail centralValueTypes
  ) =>
  ValidateIndexNeedsRL_ (Cons key (IndexNeeds r n f i s centralValueType) tail) centralValueTypes

instance
  (Row.Cons key centralValueType whatever centralValueTypes
  , UnwrapRecord centralValueType centralValueRow
  , ValidateIndexNeeds_ needRow centralValueRow
  , ValidateIndexNeedsRL_ tail centralValueTypes
  ) =>
  ValidateIndexNeedsRL_ (Cons key (Record needRow) tail) centralValueTypes

class ValidateSortRows (sortRows :: Type) (indexNeeds :: Type)

instance
  (RecordKeysMatch (Record sortRowsR) (Record indexNeedsR)
  , RowToList sortRowsR sortRowsList
  , ValidateSortRowsRL sortRowsList indexNeedsR
  ) =>
  ValidateSortRows (Record sortRowsR) (Record indexNeedsR)

class ValidateSortRowsRL (sortRowsList :: RowList Type) (indexNeeds :: Row Type)

instance ValidateSortRowsRL Nil indexNeeds

instance
  (Row.Cons key sortRowIndexNeeds whatever indexNeeds
  , HasNestedKeys sortRow sortRowIndexNeeds
  , ValidateSortRowsRL tail indexNeeds
  ) =>
  ValidateSortRowsRL (Cons key (Record sortRow) tail) indexNeeds
