module Infra.Projection.Postgres.Finder.Test.Integration.HandleProjectionReadFind where

import Proem
import Core.Event.Event (Event(..))
import Core.Event.EventStore (appendEvents)
import Core.Feat.Effect.Generate as Generate
import Core.Feat.Membership.Message.Command.RegisterUser.Command (RegisterUser(..))
import Core.Feat.Membership.Message.Command.TrackUserDonated.Command (TrackUserDonated(..))
import Core.Feat.Membership.Service.CheckSupporterStatus (minSupportAmountCents)
import Core.Feat.Reference.Message.Command.ReferenceAuthor.Command (ReferenceAuthor(..))
import Core.Feat.Reference.Message.Command.ReferenceBook.Command (ReferenceBook(..))
import Core.Feat.Reference.Message.Command.ReferenceEditor.Command (ReferenceEditor(..))
import Core.Feat.Reference.Message.Query.SearchBooks.Projection.Projection (Book(..), BookFilter(..), findBooks)
import Core.Feat.Review.Message.Command.WriteArticle.Command (WriteArticle(..))
import Core.Feat.Review.Message.Command.AddNewsTopic.Command (AddNewsTopic(..))
import Core.Feat.Review.Message.Command.RemoveNewsTopic.Command (RemoveNewsTopic(..))
import Core.Feat.Review.Message.Query.GetArticle.Field.Needs as GetArticleNeeds
import Core.Feat.Review.Message.Query.GetArticle.GetArticle (getArticle)
import Core.Feat.Review.Message.Query.SearchArticles.Field.Needs as SearchArticlesNeeds
import Core.Feat.Review.Message.Query.SearchArticles.Projection.Projection (ArticleFilter(..), findArticles)
import Core.Feat.Review.Message.Query.SearchArticles.SearchArticles (searchArticles)
import Core.Feat.Review.Message.Query.SearchNewsTopics.Field.Needs (defaultNeeds)
import Core.Feat.Review.Message.Query.SearchNewsTopics.Projection.Projection (NewsTopic(..), NewsTopicFilter(..), findNewsTopics)
import Core.Feat.Review.Message.Query.SearchNewsTopics.SearchNewsTopics (searchNewsTopics)
import Core.Message.Command.Handle.Handle (handleCommand_)
import Core.Message.Query.Payload (Need(..))
import Core.Message.Query.Result (Return(..))
import Core.Mod.Article.Content.Message.Query.Opt (ExcerptOpt(..), defaultContentOpt)
import Core.Mod.Article.Id.Id (ArticleId)
import Core.Mod.Article.Identifier.ArticleIdentifier (ArticleIdentifier(..))
import Core.Mod.Article.Slug.Slug as ArticleSlug
import Core.Mod.Author.Id.Id (AuthorId)
import Core.Mod.Email.Email as Email
import Core.Mod.Time.Instant (Instant(..))
import Core.Mod.Trace.Cause (CauseNode(..))
import Core.Mod.Trace.Subject (Subject(..))
import Core.Mod.Trace.Trace (askTrace, readerTrace')
import Core.Mod.Url.Url as Url
import Core.Mod.Book.Id.Id (BookId)
import Core.Mod.Book.Year.Year (Year(..))
import Core.Mod.Editor.Id.Id (EditorId)
import Core.Mod.Html.Html (unsafeFromString)
import Core.Mod.NonEmptyString.NonEmptyString as NonEmptyString
import Core.Mod.Projection.Finder.BoundedLimit.BoundedLimit (BoundedLimit(..))
import Core.Mod.Projection.Finder.Expectation.Expectation (Expectation(..))
import Core.Mod.Projection.Finder.Filter (EqualsUpToNormalization(..), Limit(..), StrictlyEquals(..), by, noLimit)
import Core.Mod.Projection.Finder.Finder (defaultFindOpt, findMany_)
import Core.Mod.Projection.Finder.Sort (SortDirection(..), noSort)
import Core.Mod.Projection.Finder.Sort as Sort
import Core.Mod.Projection.Projection (noAfter)
import Core.Mod.Time.Year as Time
import Data.Array (length, (!!))
import Data.Array as Array
import Data.DateTime.Instant as DateTimeInstant
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Newtype (unwrap)
import Data.String as String
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff)
import Infra.Projection.Postgres.Finder.Test.Integration.TestM (TestM)
import Run.Reader (localAt)
import Test.Spec (SpecT, before, describe, it)
import Test.Spec.Assertions (fail)
import Test.Util.Assert ((=?))
import Util.Html.Clean.Clean (TagList(..))
import Util.Type.Random (random)
import Util.Type.String.ToString (toString)

fullModuleName :: String
fullModuleName = "Infra.Projection.Postgres.Finder.Test.Integration.HandleProjectionReadFind"

spec :: SpecT TestM Ɩ Aff Ɩ
spec = before setupEntities $ describe fullModuleName do
  it "can search news topics with needs and exclude removed topics" \_ -> do
    id <- random
    otherId <- random
    let searchInput = NonEmptyString.unsafeFromString "wwegr"

    handleCommand_ false $ AddNewsTopic { id, searchInput }
    handleCommand_ false $ AddNewsTopic { id: otherId, searchInput: NonEmptyString.unsafeFromString "climat" }

    let
      payload =
        { filter: Just $ NewsTopicHasSearchInput { searchInput, weight: 1.0 }
        , limit: BoundedLimit 5
        , after: Nothing
        , expectation: QuickNothingBetterThanSlowerSomething
        , needs: { id: Needed ι ι, searchInput: Needed ι ι }
        }

    { newsTopics, limit, hasNextPage } <- searchNewsTopics payload
    limit =? 5
    hasNextPage =? false
    case newsTopics of
      [ { id: Given foundId, searchInput: Given foundSearchInput } ] -> do
        foundId =? id
        foundSearchInput =? searchInput
      _ -> ʌ' $ fail "Expected the matching news topic with both requested fields"

    { newsTopics: idsOnly } <- searchNewsTopics (payload { needs = defaultNeeds { id = Needed ι ι } })
    case idsOnly of
      [ { id: Given foundId, searchInput: NotGivenBecauseNotNeeded } ] -> foundId =? id
      _ -> ʌ' $ fail "Expected only the requested news topic ID"

    handleCommand_ false $ RemoveNewsTopic { newsTopic: id }

    { newsTopics: removed } <- searchNewsTopics payload
    length removed =? 0

    { items: remaining } <- findNewsTopics defaultFindOpt
    (remaining <#> \(NewsTopic { id: remainingId }) -> remainingId) =? [ otherId ]

  it "can find a book by exact year" \{ author, editor } -> do
    _ <- referenceBook author editor "Germinal" 1885
    _ <- referenceBook author editor "L'Assommoir" 1877

    { items: books } <- findBooks (defaultFindOpt { filter = Just $ BookHasYear (Time.unsafeFromInt 1885), limit = noLimit, expectation = QuickNothingBetterThanSlowerSomething, sort = noSort })

    length books =? 1

    "Germinal" =? (books !! 0 ?? (unwrap ▷ _.name ▷ toString) ⇔ "")

  it "can correctly interpret and find texts stored in a list" \{ author, editor } -> do
    harryPotterBookId <- referenceBook author editor "Harry Potter et la Chambre des Secrets" 1998
    lotrBookId <- referenceBook author editor "Le Seigneur des Anneaux" 1954
    germinalBookId <- referenceBook author editor "Germinal" 1885
    writeArticle author [ harryPotterBookId, lotrBookId ] "My Fantasy Article"
    writeArticle author [ germinalBookId ] "My Realistic Article"

    let
      filter1 = Just $ ArticleBookHasName { name: unsafeFromString "Potter", weight: 1.0 }
      filter2 = Just $ ArticleBookHasName { name: unsafeFromString "Secrets", weight: 1.0 }
      filter3 = Just $ ArticleBookHasName { name: unsafeFromString "Anneaux", weight: 1.0 }
      filter4 = Just $ ArticleBookHasName { name: unsafeFromString "Germinal", weight: 1.0 }
      filter5 = Just $ ArticleBookHasName { name: unsafeFromString "Harry Seigneur", weight: 1.0 }

    { items: res1 } <- findArticles (defaultFindOpt { filter = filter1, limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length res1 =? 1
    "My Fantasy Article" =? (res1 !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

    { items: res2 } <- findArticles (defaultFindOpt { filter = filter2, limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length res2 =? 1
    "My Fantasy Article" =? (res2 !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

    { items: res3 } <- findArticles (defaultFindOpt { filter = filter3, limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length res3 =? 1
    "My Fantasy Article" =? (res3 !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

    { items: res4 } <- findArticles (defaultFindOpt { filter = filter4, limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length res4 =? 1
    "My Realistic Article" =? (res4 !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

    { items: res5 } <- findArticles (defaultFindOpt { filter = filter5, limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length res5 =? 1
    "My Fantasy Article" =? (res5 !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

  it "can find an article using global full-text search (ByMatches)" \{ author, editor } -> do
    maryGabrielId <- random
    handleCommand_ false $ ReferenceAuthor
      { id: maryGabrielId
      , name: unsafeFromString "Mary Gabriel"
      , biography: Nothing
      , portrait: Nothing
      -- , legacyIds: []
      }

    marxMaryGabrielBookId <- do
      bId <- random
      coverUrl <- random
      handleCommand_ false $ ReferenceBook
        { id: bId
        , authors: [ maryGabrielId ]
        , editor: Just editor
        , name: unsafeFromString "Marx intime"
        , year: Just $ Year { year: Time.unsafeFromInt 2014, approximately: false }
        , cover: coverUrl
        -- , legacyId: Nothing
        }
      η bId

    let
      articleCapital = "Article sur le Capital"
      articleSansRapport = "Un autre article sans rapport"

    writeArticle author [ marxMaryGabrielBookId ] articleCapital
    writeArticle author [] articleSansRapport

    let filter1 = Just $ ArticleMatches { query: "marx intime mary gabriel", weight: 1.0 }

    { items: res1 } <- findArticles (defaultFindOpt { filter = filter1, limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length res1 =? 1

    articleCapital =? (res1 !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

  it "can find articles using semantic and hybrid search (ArticleSemanticMatches / ArticleHybridMatches)" \{ author, editor } -> do
    phareBookId <- referenceBook author editor "L'Archipel des brumes" 2023
    cuisineBookId <- referenceBook author editor "Huile d'olive et romarin" 2022

    let
      titleMer = "L'odyssée immobile"
      titleCuisine = "Saveurs du bassin méditerranéen"

    writeArticleWithLead author [ phareBookId ] titleMer
      (Just "Un récit contemplatif sur l'isolement d'un gardien de phare face à l'océan Atlantique.")
    writeArticleWithLead author [ cuisineBookId ] titleCuisine
      (Just "Recettes ensoleillées autour des légumes rôtis, des épices levantines et des grandes tables partagées.")

    -- Pure conceptual query with zero exact words from title/lead -> found via semantic HNSW
    { items: semRes } <- findArticles (defaultFindOpt { filter = Just $ ArticleSemanticMatches { query: "roman sur la solitude en mer", weight: 1.0 }, limit = Finite 5, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    titleMer =? (semRes !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

    -- Hybrid query finds conceptual match #1 AND exact/fuzzy lexical match #1
    { items: hybConcept } <- findArticles (defaultFindOpt { filter = Just $ ArticleHybridMatches { query: "cuisine végétarienne du Moyen-Orient", weight: 1.0 }, limit = Finite 5, expectation = SlowerSomethingBetterThanQuickNothing, after = noAfter, sort = noSort })
    titleCuisine =? (hybConcept !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

    { items: hybTypo } <- findArticles (defaultFindOpt { filter = Just $ ArticleHybridMatches { query: "Archpel brumes", weight: 1.0 }, limit = Finite 5, expectation = SlowerSomethingBetterThanQuickNothing, after = noAfter, sort = noSort })
    titleMer =? (hybTypo !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

    -- Off-topic noise returns 0 hits (both pure semantic tolerant and hybrid strict)
    { items: semNoise } <- findArticles (defaultFindOpt { filter = Just $ ArticleSemanticMatches { query: "vidange courroie distribution embrayage camionnette", weight: 1.0 }, limit = Finite 5, expectation = SlowerSomethingBetterThanQuickNothing, after = noAfter, sort = noSort })
    length semNoise =? 0

    { items: hybNoise } <- findArticles (defaultFindOpt { filter = Just $ ArticleHybridMatches { query: "vidange courroie distribution embrayage camionnette", weight: 1.0 }, limit = Finite 5, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length hybNoise =? 0

  it "can find similar articles via pure HNSW vector similarity (ArticleSimilarTo, 0 @Python on read)" \{ author, editor } -> do
    algoBookId <- referenceBook author editor "La Servitude connectée" 2023
    iaBookId <- referenceBook author editor "La Voix et le Code" 2024
    cuisineBookId <- referenceBook author editor "Huile d'olive et romarin" 2022

    algoId <- writeArticleWithLeadId author [ algoBookId ] "L'empire des algorithmes"
      (Just "Un essai critique sur l'économie de l'attention, la marchandisation des données et l'automatisation du travail.")
    _ <- writeArticleWithLeadId author [ iaBookId ] "Traduire à l'heure des machines"
      (Just "Débat entre maisons d'édition, juristes du droit d'auteur et traducteurs littéraires face aux intelligences artificielles.")
    _ <- writeArticleWithLeadId author [ cuisineBookId ] "Saveurs du bassin méditerranéen"
      (Just "Recettes ensoleillées autour des légumes rôtis, des épices levantines et des grandes tables partagées.")

    let
      simFilter = (ArticleSimilarTo { id: algoId, weight: 1.0 }) && (ArticleHasNotId algoId)

    { items: related } <- findArticles (defaultFindOpt { filter = Just simFilter, limit = Finite 5, expectation = SlowerSomethingBetterThanQuickNothing, after = noAfter, sort = noSort })
    length related =? 2
    "Traduire à l'heure des machines" =? (related !! 0 ?? (unwrap ▷ _.title ▷ toString) ⇔ "")

  it "enforces server-side paywall on profitable articles across anonymous, non-donor, supporter, admin, and SearchArticles" \{ author } -> do
    profitableId <- random
    profitableLegacyId <- random
    freeId <- random
    freeLegacyId <- random
    trace <- askTrace

    let
      fillerPara = "<p>Cet essai de fond examine les transformations contemporaines du débat public et de l'édition européenne au fil des décennies.</p>"
      longBody = String.joinWith " " (Array.replicate 18 fillerPara) <> " <p>SECRET_LATE_PARAGRAPH_END</p>"
      freeBody = String.joinWith " " (Array.replicate 18 fillerPara) <> " <p>FREE_ARTICLE_ENDING</p>"
      noLock = { filter: Nothing, expectedMaxSequenceNumber: Nothing, requiresStrictConcurrencyProtection: false }

    _ <- appendEvents trace
      [ ArticleWritten
          { id: profitableId
          , legacyId: profitableLegacyId
          , books: []
          , author: Just author
          , theme: Nothing
          , title: unsafeFromString "Archive protégée paywall"
          , lead: Just (unsafeFromString "Un chapô visible de tous.")
          , notes: Just (unsafeFromString "<p>SECRET_NOTES_TEXT</p>")
          , sources: Just (unsafeFromString "<p>SECRET_SOURCES_TEXT</p>")
          , content: unsafeFromString longBody
          , illustrations: []
          , profitable: true
          , slug: ArticleSlug.unsafeFromString "archive-protegee-paywall"
          , magazineIssue: Nothing
          , frontPagePosition: Nothing
          }
      , ArticleWritten
          { id: freeId
          , legacyId: freeLegacyId
          , books: []
          , author: Just author
          , theme: Nothing
          , title: unsafeFromString "Article en accès libre"
          , lead: Just (unsafeFromString "Un article gratuit.")
          , notes: Just (unsafeFromString "<p>PUBLIC_NOTES_TEXT</p>")
          , sources: Just (unsafeFromString "<p>PUBLIC_SOURCES_TEXT</p>")
          , content: unsafeFromString freeBody
          , illustrations: []
          , profitable: false
          , slug: ArticleSlug.unsafeFromString "article-acces-libre"
          , magazineIssue: Nothing
          , frontPagePosition: Nothing
          }
      ]
      noLock

    smallDonorId <- random
    supporterId <- random
    let
      smallDonorEmail = Email.unsafeFromString "small-donor@books.test"
      supporterEmail = Email.unsafeFromString "supporter@books.test"
    handleCommand_ false $ RegisterUser { id: smallDonorId, email: smallDonorEmail }
    handleCommand_ false $ RegisterUser { id: supporterId, email: supporterEmail }

    nowMs <- Generate.now
    let nowInstant = Instant (fromMaybe bottom (DateTimeInstant.instant (Milliseconds nowMs)))
    handleCommand_ false $ TrackUserDonated { email: smallDonorEmail, donatedAt: nowInstant, amount: minSupportAmountCents - 100 }
    handleCommand_ false $ TrackUserDonated { email: supporterEmail, donatedAt: nowInstant, amount: minSupportAmountCents }

    let
      withSubject :: ∀ a. Subject -> TestM a -> TestM a
      withSubject subj = localAt readerTrace' (\t -> t { cause = Just (Query { run: t.run, subject: Just subj, name: "GetArticle" }) })

      articleNeeds = GetArticleNeeds.defaultNeeds
        { content = Needed (defaultContentOpt { excerpt = No { newlineReplacement: Nothing }, untagHtml = { whitelist: All, blacklistInWhitelist: Tags [] } }) ι
        , notes = Needed ι ι
        , sources = Needed ι ι
        , profitable = Needed ι ι
        , paywalled = Needed ι ι
        }

      anonSubject = AnonymousUiHuman { ip: Nothing, agent: Nothing }
      smallDonorSubject = IdentifiedUiHuman { userId: smallDonorId, ip: Nothing, agent: Nothing }
      supporterSubject = IdentifiedUiHuman { userId: supporterId, ip: Nothing, agent: Nothing }

    -- 1. Anonymous user sees truncated preview and hidden notes/sources on profitable article.
    mAnon <- withSubject anonSubject $ getArticle { identifier: Id profitableId, needs: articleNeeds }
    case mAnon of
      Just { profitable: Given true, paywalled: Given true, content: Given c, notes: Given n, sources: Given s } -> do
        String.contains (String.Pattern "SECRET_LATE_PARAGRAPH_END") (toString c) =? false
        (String.length (toString c) > 0) =? true
        n =? Nothing
        s =? Nothing
      _ -> ʌ' $ fail "Expected paywalled preview for anonymous user"

    -- 2. Logged-in user with donation < 4 EUR stays paywalled.
    mSmall <- withSubject smallDonorSubject $ getArticle { identifier: Id profitableId, needs: articleNeeds }
    case mSmall of
      Just { paywalled: Given true, content: Given c } ->
        String.contains (String.Pattern "SECRET_LATE_PARAGRAPH_END") (toString c) =? false
      _ -> ʌ' $ fail "Expected paywalled preview for user below 4 EUR threshold"

    -- 3. Active supporter (>= 4 EUR in last 35 days) unlocks full article, notes, and sources.
    mSupporter <- withSubject supporterSubject $ getArticle { identifier: Id profitableId, needs: articleNeeds }
    case mSupporter of
      Just { profitable: Given true, paywalled: Given false, content: Given c, notes: Given (Just n), sources: Given (Just s) } -> do
        String.contains (String.Pattern "SECRET_LATE_PARAGRAPH_END") (toString c) =? true
        String.contains (String.Pattern "SECRET_NOTES_TEXT") (toString n) =? true
        String.contains (String.Pattern "SECRET_SOURCES_TEXT") (toString s) =? true
      _ -> ʌ' $ fail "Expected full unlocked article for active supporter"

    -- 4. CliAdmin bypasses paywall.
    mAdmin <- withSubject CliAdmin $ getArticle { identifier: Id profitableId, needs: articleNeeds }
    case mAdmin of
      Just { paywalled: Given false, content: Given c } ->
        String.contains (String.Pattern "SECRET_LATE_PARAGRAPH_END") (toString c) =? true
      _ -> ʌ' $ fail "Expected full unlocked article for CliAdmin"

    -- 5. Free article (profitable = false) stays completely open for anonymous users.
    mFree <- withSubject anonSubject $ getArticle { identifier: Id freeId, needs: articleNeeds }
    case mFree of
      Just { profitable: Given false, paywalled: Given false, content: Given c, notes: Given (Just n) } -> do
        String.contains (String.Pattern "FREE_ARTICLE_ENDING") (toString c) =? true
        String.contains (String.Pattern "PUBLIC_NOTES_TEXT") (toString n) =? true
      _ -> ʌ' $ fail "Expected full free article for anonymous user"

    -- 6. SearchArticles cannot be used by anonymous callers to dump full profitable article body.
    searchRes <- withSubject anonSubject $ searchArticles
      { sort: []
      , filter: Just (ArticleHasId profitableId)
      , limit: BoundedLimit 5
      , expectation: QuickNothingBetterThanSlowerSomething
      , after: Nothing
      , needs: SearchArticlesNeeds.defaultNeeds
          { content = Needed (defaultContentOpt { excerpt = No { newlineReplacement: Nothing }, untagHtml = { whitelist: All, blacklistInWhitelist: Tags [] } }) ι
          , notes = Needed ι ι
          , sources = Needed ι ι
          }
      }
    case Array.head searchRes.articles of
      Just { content: Given c, notes: Given n, sources: Given s } -> do
        String.contains (String.Pattern "SECRET_LATE_PARAGRAPH_END") (toString c) =? false
        n =? Nothing
        s =? Nothing
      _ -> ʌ' $ fail "Expected paywalled SearchArticles entry for anonymous caller"

  it "supports targeted SearchArticles filters by article title, book title, article author, and book author" \{ editor } -> do
    bookAuthorId <- referenceAuthor "Stefan Zweig"
    articleAuthorId <- referenceAuthor "Claire Delacroix"
    otherAuthorId <- referenceAuthor "Marc Bloch"

    zweigBookId <- referenceBook bookAuthorId editor "Le Monde d'hier" 1942
    otherBookId <- referenceBook otherAuthorId editor "Apologie pour l'histoire" 1949

    art1Id <- writeArticleWithLeadId articleAuthorId [ zweigBookId ] "Souvenirs d'une Europe disparue" Nothing
    _ <- writeArticleWithLeadId otherAuthorId [ otherBookId ] "Le métier d'historien aujourd'hui" Nothing

    -- 1. ArticleBookAuthorHasName finds only the article reviewing Stefan Zweig's book.
    { items: byBookAuthor } <- findArticles
      (defaultFindOpt { filter = Just (ArticleBookAuthorHasName { name: unsafeFromString "Zweig", weight: 1.0 }), limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length byBookAuthor =? 1
    (byBookAuthor !! 0 <#> (unwrap ▷ _.id)) =? Just art1Id

    -- 2. ArticleAuthorHasName finds only the article written by Claire Delacroix.
    { items: byArticleAuthor } <- findArticles
      (defaultFindOpt { filter = Just (ArticleAuthorHasName { name: unsafeFromString "Delacroix", weight: 1.0 }), limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length byArticleAuthor =? 1
    (byArticleAuthor !! 0 <#> (unwrap ▷ _.id)) =? Just art1Id

    -- 3. ArticleBookHasName finds only the article reviewing "Le Monde d'hier".
    { items: byBookTitle } <- findArticles
      (defaultFindOpt { filter = Just (ArticleBookHasName { name: unsafeFromString "Monde d'hier", weight: 1.0 }), limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length byBookTitle =? 1
    (byBookTitle !! 0 <#> (unwrap ▷ _.id)) =? Just art1Id

    -- 4. ArticleHasTitle finds only the article titled "Souvenirs d'une Europe disparue".
    { items: byArticleTitle } <- findArticles
      (defaultFindOpt { filter = Just (ArticleHasTitle { title: unsafeFromString "Europe disparue", weight: 1.0 }), limit = Finite 10, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = noSort })
    length byArticleTitle =? 1
    (byArticleTitle !! 0 <#> (unwrap ▷ _.id)) =? Just art1Id

  it "can sort books by multiple criteria" \{ author, editor } -> do
    _ <- referenceBook author editor "Book B" 2000
    _ <- referenceBook author editor "Book A" 2000
    _ <- referenceBook author editor "Book D" 1990
    _ <- referenceBook author editor "Book C" 2010

    let
      sort =
        [ Sort.by @"year.year" Desc
        , Sort.by @"name" Asc
        ]

    { items: books } <- findBooks (defaultFindOpt { limit = noLimit, expectation = QuickNothingBetterThanSlowerSomething, sort = sort })

    let names = map (\(Book { name }) -> toString name) books

    names =? [ "Book C", "Book A", "Book B", "Book D" ]

  it "combines text search score and custom sort" \{ author, editor } -> do
    _ <- referenceBook author editor "Le Loup quantique" 1927
    _ <- referenceBook author editor "Le Loup de Wall Street quantique" 2007
    _ <- referenceBook author editor "Loup quantique" 2020

    let
      sort = [ Sort.by @"year.year" Desc ]
      filter = Just $ BookHasName { name: unsafeFromString "Le Loup quantique", weight: 1.0 }

    { items: books } <- findBooks (defaultFindOpt { filter = filter, limit = noLimit, expectation = QuickNothingBetterThanSlowerSomething, sort = sort })

    let namesAndYears = map (\(Book b) -> toString b.name <> " " <> show (b.year <#> (\yr -> (unwrap yr).year))) books

    namesAndYears =?
      [ "Le Loup quantique (Just (Year 1927))"
      , "Loup quantique (Just (Year 2020))"
      , "Le Loup de Wall Street quantique (Just (Year 2007))"
      ]

  it "can sort books by multiple criteria with limit, filter and cursor pagination (after)" \{ author, editor } -> do
    _ <- referenceBook author editor "Book AAA" 2010
    _ <- referenceBook author editor "Book ZZZ" 2010
    _ <- referenceBook author editor "Book CCC" 2000
    _ <- referenceBook author editor "Book BBB" 2000
    _ <- referenceBook author editor "Book EEE" 1990

    let
      sort =
        [ Sort.by @"year.year" Desc
        , Sort.by @"name" Asc
        ]
      filter = Just $ (BookHasYear (Time.unsafeFromInt 2010)) || (BookHasYear (Time.unsafeFromInt 2000))

    { items: page1 } <- findBooks (defaultFindOpt { filter = filter, limit = Finite 2, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = sort })
    let names1 = map (\(Book { name }) -> toString name) page1
    names1 =? [ "Book AAA", "Book ZZZ" ]

    let afterId = page1 !! 1 <#> unwrap ▷ _.id

    { items: page2 } <- findBooks (defaultFindOpt { filter = filter, limit = Finite 2, expectation = QuickNothingBetterThanSlowerSomething, after = afterId, sort = sort })
    let names2 = map (\(Book { name }) -> toString name) page2
    names2 =? [ "Book BBB", "Book CCC" ]

    let afterId2 = page2 !! 1 <#> unwrap ▷ _.id

    { items: page3 } <- findBooks (defaultFindOpt { filter = filter, limit = Finite 2, expectation = QuickNothingBetterThanSlowerSomething, after = afterId2, sort = sort })
    let names3 = map (\(Book { name }) -> toString name) page3
    names3 =? []

  it "can sort books by text search score (implicit sort) with limit and cursor pagination (after)" \{ author, editor } -> do
    _ <- referenceBook author editor "Apple" 2001
    _ <- referenceBook author editor "Apple Banana" 2002
    _ <- referenceBook author editor "Apple Banana Carrot" 2003

    let
      sort = noSort
      filter = Just $ BookHasName { name: unsafeFromString "Apple", weight: 1.0 }

    { items: page1 } <- findBooks (defaultFindOpt { filter = filter, limit = Finite 1, expectation = QuickNothingBetterThanSlowerSomething, after = noAfter, sort = sort })
    let names1 = map (\(Book { name }) -> toString name) page1
    names1 =? [ "Apple" ]

    let afterId = page1 !! 0 <#> unwrap ▷ _.id

    { items: page2 } <- findBooks (defaultFindOpt { filter = filter, limit = Finite 1, expectation = QuickNothingBetterThanSlowerSomething, after = afterId, sort = sort })
    let names2 = map (\(Book { name }) -> toString name) page2
    names2 =? [ "Apple Banana" ]

    let afterId2 = page2 !! 0 <#> unwrap ▷ _.id

    { items: page3 } <- findBooks (defaultFindOpt { filter = filter, limit = Finite 1, expectation = QuickNothingBetterThanSlowerSomething, after = afterId2, sort = sort })
    let names3 = map (\(Book { name }) -> toString name) page3
    names3 =? [ "Apple Banana Carrot" ]

  it "can find a book by strict name" \{ author, editor } -> do
    let
      germinal' = "gErminaL   "
      germina' = "germina"
      germinalll' = "germinalll"
      germinalBis' = "Germinal Bis"
      lassommoir' = "L'Assommoir"

    _ <- referenceBook author editor germinal' 1885
    _ <- referenceBook author editor germina' 1885
    _ <- referenceBook author editor germinalll' 1885
    _ <- referenceBook author editor germinalBis' 1885
    _ <- referenceBook author editor lassommoir' 1877

    { items: books } <- findMany_ (defaultFindOpt { filter = Just $ by @"name" @Book StrictlyEquals (unsafeFromString germinal') })

    length books =? 1

    germinal' =? (books !! 0 ?? (unwrap ▷ _.name ▷ toString) ⇔ "")

  it "can find a book by name up to normalization" \{ author, editor } -> do
    let
      germinal' = "gErminaL   "
      germina' = "germina"
      germinalll' = "germinalll"
      germinalBis' = "Germinal Bis"
      lassommoir' = "L'Assommoir"

    _ <- referenceBook author editor germinal' 1885
    _ <- referenceBook author editor germina' 1885
    _ <- referenceBook author editor germinalll' 1885
    _ <- referenceBook author editor germinalBis' 1885
    _ <- referenceBook author editor lassommoir' 1877

    { items: books } <- findMany_ (defaultFindOpt { filter = Just $ by @"name" @Book EqualsUpToNormalization (unsafeFromString "\n gerMinàl!") })

    length books =? 1

    germinal' =? (books !! 0 ?? (unwrap ▷ _.name ▷ toString) ⇔ "")

    { items: books' } <- findMany_ (defaultFindOpt { filter = Just $ by @"name" @Book StrictlyEquals (unsafeFromString "\n gerMinàl!") })

    length books' =? 0

  it "follows our weights" \{ author, editor } -> do
    _ <- referenceBook' author editor germinal
    _ <- referenceBook' author editor uneHistoireVraie

    assertSortedBooks
      (BookHasName { name: unsafeFromString "Germinal", weight: 1.0 })
      [ germinal
      ]

    assertSortedBooks
      ( (BookHasName { name: unsafeFromString "germinal", weight: 1.0 })
          || (BookHasName { name: unsafeFromString "histoire", weight: 1.0 })
      )
      [ germinal
      , uneHistoireVraie
      ]

    assertSortedBooks
      ( (BookHasName { name: unsafeFromString "germinal", weight: 1.0 })
          || (BookHasName { name: unsafeFromString "une histoire vraie", weight: 3.0 })
      )
      [ uneHistoireVraie
      , germinal
      ]

    assertSortedBooks
      ( (BookHasName { name: unsafeFromString "germinal", weight: 2.0 })
          || (BookHasName { name: unsafeFromString "histoire vraie", weight: 1.0 })
      )
      [ germinal
      , uneHistoireVraie
      ]

    assertSortedBooks
      ( (BookHasName { name: unsafeFromString "germinal", weight: 1.0 })
          || (BookHasName { name: unsafeFromString "une histoire vraie", weight: 3.0 })
      )
      [ uneHistoireVraie
      , germinal
      ]

    assertSortedBooks
      ( (BookHasName { name: unsafeFromString "germinal", weight: 1.0 })
          || (BookHasName { name: unsafeFromString "histoire", weight: 2.0 })
      )
      [ germinal
      , uneHistoireVraie
      ]

    assertSortedBooks
      ( (BookHasName { name: unsafeFromString "germinal", weight: 1.0 })
          || (BookHasName { name: unsafeFromString "histoire", weight: 1000000000.0 })
      )
      [ uneHistoireVraie
      , germinal
      ]

  it "follows match weights internally" \{ author, editor } -> do
    _ <- referenceBook' author editor germinal
    _ <- referenceBook' author editor lesMiserables
    _ <- referenceBook' author editor lassommoir
    _ <- referenceBook' author editor histoire
    _ <- referenceBook' author editor histoires
    _ <- referenceBook' author editor uneHistoireVraie
    _ <- referenceBook' author editor lhistoireTragiqueDeLaBelleAuBoisDormant
    _ <- referenceBook' author editor laBelleEtGrandeHistoire
    _ <- referenceBook' author editor laBelleAuBoisDormant_etc
    _ <- referenceBook' author editor piegeeParLaFee_etc_withCharlesPerroFlip
    _ <- referenceBook' author editor piegeeParLaFee_etc

    assertSortedBooks'
      "Histoire"
      QuickNothingBetterThanSlowerSomething
      [ histoire
      , histoires
      , uneHistoireVraie
      , laBelleEtGrandeHistoire
      , lhistoireTragiqueDeLaBelleAuBoisDormant
      , laBelleAuBoisDormant_etc
      , piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      "histoire"
      QuickNothingBetterThanSlowerSomething
      [ histoire
      , histoires
      , uneHistoireVraie
      , laBelleEtGrandeHistoire
      , lhistoireTragiqueDeLaBelleAuBoisDormant
      , laBelleAuBoisDormant_etc
      , piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      "histoires"
      QuickNothingBetterThanSlowerSomething
      [ histoires
      , histoire
      , uneHistoireVraie
      , laBelleEtGrandeHistoire
      , lhistoireTragiqueDeLaBelleAuBoisDormant
      , laBelleAuBoisDormant_etc
      , piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      "hÎstôrïque"
      QuickNothingBetterThanSlowerSomething
      [ piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      ""
      QuickNothingBetterThanSlowerSomething
      []

    assertSortedBooks'
      ""
      SlowerSomethingBetterThanQuickNothing
      []

    assertSortedBooks'
      "a"
      QuickNothingBetterThanSlowerSomething
      []

    assertSortedBooks'
      "a"
      SlowerSomethingBetterThanQuickNothing
      []

    assertSortedBooks'
      "."
      QuickNothingBetterThanSlowerSomething
      []

    assertSortedBooks'
      "."
      SlowerSomethingBetterThanQuickNothing
      []

    assertSortedBooks'
      "harry potter"
      QuickNothingBetterThanSlowerSomething
      []

    assertSortedBooks'
      "harry potter"
      SlowerSomethingBetterThanQuickNothing
      []

    assertSortedBooks'
      "grandehistoire"
      QuickNothingBetterThanSlowerSomething
      []

    assertSortedBooks'
      "grandehistoire"
      SlowerSomethingBetterThanQuickNothing
      [ laBelleEtGrandeHistoire
      ]

    assertSortedBooks'
      "rgandehistoire"
      SlowerSomethingBetterThanQuickNothing
      [ laBelleEtGrandeHistoire
      ]

    assertSortedBooks'
      "lassommoir"
      QuickNothingBetterThanSlowerSomething
      [ lassommoir
      ]

    assertSortedBooks'
      "lassommoir"
      SlowerSomethingBetterThanQuickNothing
      [ lassommoir
      ]

    assertSortedBooks'
      "l assommoir"
      QuickNothingBetterThanSlowerSomething
      [ lassommoir
      ]

    assertSortedBooks'
      "l.assommoir"
      QuickNothingBetterThanSlowerSomething
      [ lassommoir
      ]

    assertSortedBooks'
      "miserâBle"
      QuickNothingBetterThanSlowerSomething
      [ lesMiserables
      ]

    assertSortedBooks'
      "miserâBle"
      SlowerSomethingBetterThanQuickNothing
      [ lesMiserables
      ]

    assertSortedBooks'
      "germinall"
      QuickNothingBetterThanSlowerSomething
      [ germinal
      ]

    assertSortedBooks'
      "germinall"
      SlowerSomethingBetterThanQuickNothing
      [ germinal
      ]

    assertSortedBooks'
      "histoie"
      QuickNothingBetterThanSlowerSomething
      [ histoire
      , histoires
      , uneHistoireVraie
      , laBelleEtGrandeHistoire
      , lhistoireTragiqueDeLaBelleAuBoisDormant
      , laBelleAuBoisDormant_etc
      , piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      "histoier"
      QuickNothingBetterThanSlowerSomething
      [ histoire
      , histoires
      , uneHistoireVraie
      , laBelleEtGrandeHistoire
      , lhistoireTragiqueDeLaBelleAuBoisDormant
      , laBelleAuBoisDormant_etc
      , piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      "ihstoire"
      QuickNothingBetterThanSlowerSomething
      [ histoire
      , histoires
      , uneHistoireVraie
      , laBelleEtGrandeHistoire
      , lhistoireTragiqueDeLaBelleAuBoisDormant
      , laBelleAuBoisDormant_etc
      , piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      "belle histoire"
      QuickNothingBetterThanSlowerSomething
      [ laBelleEtGrandeHistoire
      , lhistoireTragiqueDeLaBelleAuBoisDormant
      , laBelleAuBoisDormant_etc
      ]

    assertSortedBooks'
      "belle histoire"
      SlowerSomethingBetterThanQuickNothing
      [ laBelleAuBoisDormant_etc
      , piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      , laBelleEtGrandeHistoire
      , lhistoireTragiqueDeLaBelleAuBoisDormant
      , uneHistoireVraie
      , histoires
      , histoire
      ]

    assertSortedBooks'
      "histoire, belle ?!"
      QuickNothingBetterThanSlowerSomething
      [ laBelleEtGrandeHistoire
      , lhistoireTragiqueDeLaBelleAuBoisDormant
      , laBelleAuBoisDormant_etc
      ]

    assertSortedBooks'
      "mauvaise aiternel jeun"
      QuickNothingBetterThanSlowerSomething
      [ piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      "Charles Perr"
      QuickNothingBetterThanSlowerSomething
      [ piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      "Charles Perr"
      SlowerSomethingBetterThanQuickNothing
      [ piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      , laBelleAuBoisDormant_etc
      ]

    assertSortedBooks'
      "Charles Perro"
      QuickNothingBetterThanSlowerSomething
      [ piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

    assertSortedBooks'
      "Charles Perrault"
      QuickNothingBetterThanSlowerSomething
      [ laBelleAuBoisDormant_etc
      ]

    assertSortedBooks'
      "Perro Charles"
      QuickNothingBetterThanSlowerSomething
      [ piegeeParLaFee_etc
      , piegeeParLaFee_etc_withCharlesPerroFlip
      ]

referenceAuthor :: String -> TestM AuthorId
referenceAuthor name = do
  authorId <- random
  handleCommand_ false $ ReferenceAuthor
    { id: authorId
    , name: unsafeFromString name
    , biography: Nothing
    , portrait: Nothing
    }
  η authorId

referenceBook :: AuthorId -> EditorId -> String -> Int -> TestM BookId
referenceBook author editor name year = do
  bookId <- random

  coverUrl <- random

  handleCommand_ false $ ReferenceBook
    { id: bookId
    , authors: [ author ]
    , editor: Just editor
    , name: unsafeFromString name
    , year: Just $ Year { year: Time.unsafeFromInt year, approximately: false }
    , cover: coverUrl
    -- , legacyId: Nothing
    }

  η bookId

referenceBook' :: AuthorId -> EditorId -> String -> TestM BookId
referenceBook' author editor name = referenceBook author editor name 2000

writeArticle :: AuthorId -> Array BookId -> String -> TestM Ɩ
writeArticle authorId bookIds titleStr = writeArticleWithLead authorId bookIds titleStr Nothing

writeArticleWithLead :: AuthorId -> Array BookId -> String -> Maybe String -> TestM Ɩ
writeArticleWithLead authorId bookIds titleStr mLead = ø $ writeArticleWithLeadId authorId bookIds titleStr mLead

writeArticleWithLeadId :: AuthorId -> Array BookId -> String -> Maybe String -> TestM ArticleId
writeArticleWithLeadId authorId bookIds titleStr mLead = do
  articleId <- random
  legacyId <- random

  handleCommand_ false $ WriteArticle
    { id: articleId
    , legacyId: legacyId
    , books: bookIds
    , author: Just authorId
    , theme: Nothing
    , title: unsafeFromString titleStr
    , lead: mLead <#> unsafeFromString
    , notes: Nothing
    , sources: Nothing
    , content: Url.unsafeFromString "http://example.com/content.txt"
    , illustrations: []
    , slug: Nothing
    , frontPagePosition: Nothing
    -- , profitable: true
    -- , magazineIssue: Nothing
    }

  η articleId

searchBooks :: String -> Expectation -> TestM (Array Book)
searchBooks search expectation =
  findBooks (defaultFindOpt { filter = Just $ BookHasName { name: unsafeFromString search, weight: 1.0 }, limit = noLimit, expectation = expectation, sort = noSort }) >>= (η ◁ _.items)

assertFoundBooks :: String -> Int -> TestM Ɩ
assertFoundBooks name count = do
  books <- searchBooks name QuickNothingBetterThanSlowerSomething
  length books =? count

assertSortedBooks :: BookFilter -> Array String -> TestM Ɩ
assertSortedBooks filter expectedBookNames = do
  { items: books } <- findBooks (defaultFindOpt { filter = Just filter, limit = noLimit, expectation = QuickNothingBetterThanSlowerSomething, sort = noSort })

  expectedBookNames =? (map (\(Book { name }) -> toString name) books)

assertSortedBooks' :: String -> Expectation -> Array String -> TestM Ɩ
assertSortedBooks' search expectation expectedBookNames = do
  books <- searchBooks search expectation

  expectedBookNames =? (map (\(Book { name }) -> toString name) books)

type SharedEntities =
  { author :: AuthorId
  , editor :: EditorId
  }

setupEntities :: TestM SharedEntities
setupEntities = do
  author <- random
  handleCommand_ false $ ReferenceAuthor
    { id: author
    , name: unsafeFromString "Zola"
    , biography: Nothing
    , portrait: Nothing
    }

  editor <- random
  handleCommand_ false $ ReferenceEditor
    { id: editor
    , name: unsafeFromString "Flammarion"
    -- , legacyBookIds: [ 1 ]
    }

  η { author, editor }

withEntities :: (SharedEntities -> TestM Ɩ) -> TestM Ɩ
withEntities f = do
  ctx <- setupEntities
  f ctx

germinal = "Germinal" :: String
lesMiserables = "Les Misérables" :: String
lassommoir = "L'Assommoir" :: String
histoire = "Histoire" :: String
histoires = "Histoires" :: String
uneHistoireVraie = "Une histoire vraie" :: String
lhistoireTragiqueDeLaBelleAuBoisDormant = "L'histoire tragique de la belle au bois dormant" :: String
laBelleEtGrandeHistoire = "La belle et grande histoire" :: String
laBelleAuBoisDormant_etc = "La Belle au bois dormant[1] est un conte populaire, une histoire, qui se rattache au conte-type 410, dans les dernières versions de la classification Aarne-Thompson[2]. Parmi les versions les plus célèbres figurent celle de Charles Perrault, publiée en 1697 dans Les Contes de ma mère l'Oye (une autre histoire), et celle des frères Grimm Dornröschen publiée en 1812.La version de Perrault est fondée sur Soleil, Lune et Thalie de Giambattista Basile (publié à titre posthume en 1634), un conte lui-même fondé sur un ou plusieurs contes populaires. Une des premières versions connues de l'histoire est Perceforest, composé entre 1330 et 1344 et imprimé en 1528. Mais on peut aussi mentionner la version provençale (parfois considérée comme catalane) de la même époque que constitue Frayre de Joy e Sor de Plaser[3],[4]." :: String
piegeeParLaFee_etc = "Piégée par la Fée de la peur afin qu'elle touche une rose empoisonnée, une jeune princesse tombe dans un sommeil profond et éternel. Un seul remède peut rompre cet haineux sortilège - le premier baiser du véritable amour (Charles Perro).L'histoire familière de la princesse ensorcelée Aurore, des bonnes et des mauvaises fées et du prince aventureux prend tout son sens comme ballet. Les costumes et les décors époustouflants évoquent un monde de contes de fées richement coloré, qui captivera le public, des jeunes enfants aux adultes. La Belle au Bois Dormant est une première expérience idéale de ballet pour un enfant. Voilà pour l'historique." :: String
piegeeParLaFee_etc_withCharlesPerroFlip = "Piégée par la Fée de la peur afin qu'elle touche une rose empoisonnée, une jeune princesse tombe dans un sommeil profond et éternel. Un seul remède peut rompre cet haineux sortilège - le premier baiser du véritable amour (Perro Charles).L'histoire familière de la princesse ensorcelée Aurore, des bonnes et des mauvaises fées et du prince aventureux prend tout son sens comme ballet. Les costumes et les décors époustouflants évoquent un monde de contes de fées richement coloré, qui captivera le public, des jeunes enfants aux adultes. La Belle au Bois Dormant est une première expérience idéale de ballet pour un enfant. Voilà pour l'historique." :: String
