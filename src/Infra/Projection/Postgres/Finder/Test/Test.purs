module Infra.Projection.Postgres.Finder.Test.Test where

import Proem

import Effect.Aff (Aff)
import Infra.Projection.Postgres.Finder.Test.Integration.SearchArticlesQualitative as SearchArticlesQualitative
import Infra.Projection.Postgres.Finder.Test.Integration.SemanticFinder as SemanticFinder
import Infra.Projection.Postgres.Finder.Test.Integration.Test as Integration
import Test.Spec (SpecT)

spec :: SpecT Aff Ɩ Aff Ɩ
spec = do
  Integration.spec
  SemanticFinder.spec
  SearchArticlesQualitative.spec
