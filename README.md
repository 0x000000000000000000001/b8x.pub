<p align="center">
  <img src="assets/b8x-logo-badge.svg?v=27df14b3" alt="b8x logo" width="160" />
</p>

<h1 align="center">📚<br>b8x</h1>

<p align="center">
  A real-world, production web platform built <strong>100% in <a href="https://www.purescript.org/">PureScript</a></strong>.
</p>

<p align="center">
  The public, shareable engine behind <a href="https://books.actualitte.com"><strong>books.actualitte.com</strong></a> (modern successor to the legacy <a href="https://leg.books.actualitte.com">WordPress site</a>).
</p>

<p align="center">
  <strong>2,711 modules</strong> (1,858 app) · <strong>4 active runtimes</strong> via <a href="https://github.com/0x000000000000000000001/octopurs"><code>octopurs</code></a> · <strong>70 µs</strong> page latency · <strong>2 vCPU / 8 GB RAM</strong>
</p>

---

My goal with `b8x` is simple: demonstrate that **building a large-scale, real-world web application in PureScript is not only viable, but genuinely enjoyable and rock solid.** It aims to move PureScript past its "experimental" reputation and serve as a concrete, living reference for everyday web engineering.

As with any living production codebase, a few areas still have cleanup ahead of them (see [Current status](#current-status)).

---

## Performance and scale

Strong types and purity did not come at the expense of speed. Under high-traffic load testing, the event-sourced PureScript engine leaves the legacy WordPress stack several orders of magnitude behind:

![Page response latency: b8x PureScript event-sourced vs Legacy WordPress, log scale (lower is better)](docs/assets/bench-page-latency.svg?v=8d9e4fbb)

![Sustained concurrency: b8x PureScript event-sourced vs Legacy WordPress (higher is better)](docs/assets/bench-concurrency.svg?v=f3acece6)

<details>
<summary>Detailed load-test numbers</summary>

| Metric | Legacy system (WordPress) | `b8x` (PureScript / Event-sourced) |
| --- | :---: | :---: |
| **Page response time** | ~5 s *(struggling)* | **70 µs** |
| **Sustained concurrency** | 10 users/sec *(crashes beyond)* | **1,500 reqs/sec** |

</details>

### What this means at scale

On a single budget-friendly **2 CPU cores / 8 GB RAM** server (less powerful than a standard laptop), those numbers translate to **~22M to ~110M requests/day** (~11M to ~60M users/day), rivaling major national newspapers.

Server upgrades will not be needed for the foreseeable future, giving predictable costs where image storage is effectively the only growing line item (a few extra cents per year).

<details>
<summary>Traffic capacity projections (optimal vs. peak)</summary>

| Traffic profile | Requests / day | Users / day | Monthly scale |
| --- | ---: | ---: | ---: |
| **Optimal capacity** | ~110M | ~60M | ~1.6B users/month |
| **Pessimistic capacity** *(peak heavy traffic)* | ~22M | ~11M | ~648M reqs/month *(~324M users/month)* |

</details>

<sub>*Note: backend API calls follow the same profile, with a factor ranging from 0.2 to 0.7 depending on the endpoint.*</sub>

---

## Polyglot and runtime-agnostic in production (`octopurs`)

**[books.actualitte.com](https://books.actualitte.com) runs live in production on [`octopurs`](https://github.com/0x000000000000000000001/octopurs)**, compiling **one standard PureScript 0.15 codebase** (**1,858** app modules, **2,711** total with dependencies, one unified `spago.yaml`) into **4 active runtimes collaborating inside a single API container** on that same **2 vCPU / 8 GB RAM** VPS.

**Node.js (`purjs`)** orchestrates HTTP, PostgreSQL, RabbitMQ, and background workers, while offloading targeted operations over warm local Unix sockets (~0.05 to ~0.09 ms) to **Go (`gopurs`)** for HTML excerpts, **Rust (`purust`)** for HTTP ETag `xxhash64`, and **PHP (`phpurs`)** for PASETO v3.local sessions. The **Halogen** browser frontend builds from the exact same repository with **`0`** IPC endpoints and zero worker overhead.

![b8x production polyglot topology with octopurs: Browser Halogen UI with zero IPC, single API container running Node.js orchestrator offloading Go HTML excerpts, Rust ETag xxhash64, and PHP PASETO v3.local over private Unix sockets](docs/assets/arch-polyglot.svg?v=6498e2ab)

<details>
<summary>Active runtimes breakdown (modules, binary sizes & code links)</summary>

| Runtime | Compiler / Call | Responsibility in `b8x` | Key numbers & notes |
| --- | --- | --- | --- |
| **Node.js** | [`purjs`](https://github.com/0x000000000000000000001/purjs) *(orchestrator)* | API, HTTP/I/O, PostgreSQL, RabbitMQ, background workers | Configured in [`octopurs.toml`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/octopurs.toml) |
| **Go** | [`gopurs`](https://github.com/0x000000000000000000001/gopurs) (`callAff @Go`) | HTML excerpt truncation & DOM tag healing ([`Excerpt.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/Excerpt/Excerpt.purs) + [`Native.go`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Core/Mod/Article/Content/Excerpt/Native.go)) | **~0.05 ms** warm UDS, **5.3 MB** worker binary (102-module slice), drops `jsdom` from server boot |
| **Rust** | [`purust`](https://github.com/0x000000000000000000001/purust) (`callAff @Rust`) | HTTP ETag `xxhash64` digests ([`Hash.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/Hash/Hash.purs) + [`Native.rs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/Hash/Native.rs)) | **~0.06 ms** warm UDS, **1.0 MB** worker binary |
| **PHP** | [`phpurs`](https://github.com/0x000000000000000000001/phpurs) (`callAff @PHP`) | PASETO v3.local session encryption & verification via `ParagonIE\Paseto` ([`Paseto.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Util/Crypto/Paseto/Paseto.purs) + [`Native.php`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Util/Crypto/Paseto/Native.php)) | **~0.09 ms** warm UDS (105-module slice), 100% compatible with existing JS-issued session cookies |
| **Browser JS** | Halogen frontend | Client-side UI built from the exact same repository | **`0`** IPC endpoints, zero worker overhead |

</details>

The full **288-test integration suite** (live PostgreSQL + multi-runtime Go/Rust/PHP calls) runs in a single command across this polyglot stack.

### Single-target mode on demand (`--single-target`)

Moving to `octopurs` does **not** make single-runtime builds obsolete. It replaces the old manual symlink-swapping setup with a first-class `--single-target` switch (via [`bin/target`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/bin/target) and [`bin/build`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/bin/build)) on the same unified `spago.yaml`:

```bash
bin/target auto       # Default: polyglot mode following @Go / @Rust / @PHP calls
bin/build             # Build all entries with octopurs (uses embedded mu + PBO)
bin/build -t go       # Collapse the entire backend onto Go (0 IPC, 0 workers)
bin/target php        # Set default single-target (auto|js|go|rust|php|python|erlang)
```

Forcing a single target collapses the entire call graph into **one runtime** (`0` IPC, `0` workers, falling back transparently to each leaf module's local `Native.*` implementation) without touching a single line of PureScript application code.

Beyond the live 4-runtime production stack, the full 2,711-module workspace is continuously cross-validated in CI across **5 autonomous PureScript compilers**: [`purjs`](https://github.com/0x000000000000000000001/purjs), [`gopurs`](https://github.com/0x000000000000000000001/gopurs), [`phpurs`](https://github.com/0x000000000000000000001/phpurs), [`purust`](https://github.com/0x000000000000000000001/purust) (`cargo check`), and [`pypurs`](https://github.com/0x000000000000000000001/pypurs) (`py_compile`).

#### Earlier full-backend swap demo (now unified under `--single-target`)

Before running multiple runtimes side by side with `octopurs`, the entire `b8x` test suite and API were validated by swapping the whole backend from Node.js to PHP ([`phpurs`](https://github.com/0x000000000000000000001/phpurs), running its own native event loop and HTTP server with no PHP-FPM) or natively compiled Go ([`gopurs`](https://github.com/0x000000000000000000001/gopurs), compiling into a single ultra-lightweight native binary that starts instantly) with zero application code changes.

**Tests:**

<p align="center">
  <img src="readme/bakswap1.gif" alt="Bakswap Demo 1" />
</p>

**UI & API:**

<div align="center">
  <video src="https://github.com/user-attachments/assets/bed48187-70b3-4886-9f68-af76516a8c6d" autoplay loop muted playsinline width="100%"></video>
</div>

For a deeper dive, read the full article: [The ultimate polymorphism: PureScript as a universal language](https://dev.to/0x1/the-ultimate-polymorphism-purescript-as-a-universal-language-5gdi).

---

## Philosophy: safety first, no implicit hell

Change a single letter in critical business logic (for example `by @"id" ...` -> `by @"if" ...`), and the compiler immediately rejects it.

Everything is built around uncompromising safety: **types are explicit**, constraints come afterwards, and there is no "implicit hell". Once it compiles, deploying with calm confidence quickly becomes the new normal.

---

## Architecture and patterns

`b8x` brings classic software architecture patterns into a purely functional setting:

- **100% PureScript (isomorphic & polyglot via [`octopurs`](https://github.com/0x000000000000000000001/octopurs)):** backend orchestrator (Node.js), native workers (Go, Rust, PHP), background jobs, and the Halogen browser UI all live in one standard PureScript 0.15 codebase.
- **Hexagonal architecture (ports & adapters) / SOLID:** built the FP way, originally inspired by [this article](https://deque.blog/2017/07/06/hexagonal-architecture-a-less-declarative-free-monad/) and pushed further with modern specialized libraries. Ports are defined with Algebraic Effects and the Free Monad pattern, and interpreted into concrete side effects only at the edge inside `Inter` entrypoints (via specialized monads such as `ApiM`):
  - `src/Core`: pure business logic, isolated from the outside world.
  - `src/Infra` & `src/Inter`: concrete adapters (UI, API, CLI, Workers).
- **Event sourcing & CQRS:** state is modeled as a sequence of events, with Commands and Projections strictly separated. Thanks to the algebraic-effects / Free-Monad hexagonal style, even Projections and their Finders stay completely pure algebraic constructs in `Core` with zero concrete implementation details (no SQL). They use a pure micro-DSL (`add`, `del`, `update`) and live right next to their Features in `Core`.
- **Domain-driven design (DDD):** follows [Rico Fritzsche's approach](https://blog.ricofritzsche.de) so the code closely reflects real business needs (his blog is well worth reading).
- **Pragmatic infrastructure:** shaped by tight financial constraints, favoring disk usage over RAM (PostgreSQL, robust file-system caching, RabbitMQ).

![b8x hexagonal architecture and pragmatic vertical slicing: src/Inter driving shell and src/Infra driven adapters depending inward on pure src/Core with Run algebraic effects and pure CQRS projections](docs/assets/arch-hexagonal.svg?v=e8ee6dde)

### Project structure

Strongly inspired by [Domain-Driven Hexagon (DDX)](https://github.com/Sairyss/domain-driven-hexagon#diagram):

```text
src/
├── Core/          # The heart, the business value: Models, Events, Exceptions, and pure business logic
├── Infra/         # Infrastructure implementations of Core contracts: DB, Cache, External API Clients, Queues
├── Inter/         # The shell, the interfaces: how the core interacts with the world
│   ├── Api/       # Backend HTTP Endpoints & Middleware
│   ├── Cli/       # Workers, Code Generators, and CLI utilities
│   └── Ui/        # Frontend (built with Halogen): Pages, Router, Components
├── Proem.purs     # Custom symbolic prelude re-exporting Prelude + concise combinators
└── Util/          # Low-level helpers (Crypto, HTML parsers, Logging...)
```

> [!NOTE]
> **Pragmatic vertical slicing:** while the architecture is fundamentally hexagonal, it makes a deliberate compromise for maximal *Vertical Slicing*. When infrastructure or interface code belongs strictly to a single business module (such as an `Author` feature), those parts of `Infra` and `Inter` live inside the `Core` module's directory under explicit `Infra/...` and `Inter/...` subfolders. This cuts cross-tree navigation while keeping each vertical slice concise (indexes, utility CLI commands, and similar glue).

### Commands, Queries, and Services: owning a view of the world

Rather than treating "only Commands and Queries may own a projection" as an arbitrary restriction, `b8x` defines these building blocks the other way around: **`Command` (write) and `Query` (read) are the names given to any autonomous slice that owns its own view of the world** (whether folded on the fly from the `EventStore` or materialized into a dedicated projection) and acts on it.

- **Commands and Queries (autonomous view owners):** a `Command` or `Query` does not have to be exposed at the HTTP or CLI boundary. Any internal read or write capability that warrants its own projection (for performance, indexing, or cross-stream aggregation) is modeled as an internal `Query` or `Command` and composed by its callers (for example macro-commands invoking sub-commands via [`Compose.child`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Core/Message/Command/Compose.purs), or queries delegating to internal sub-queries).
- **Services (ephemeral, projection-free helpers):** a `Service` (such as [`VerifyEmailUniqueness.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Core/Feat/Membership/Message/Command/_/Service/VerifyEmailUniqueness.purs)) is not an independent read model. It reads a narrow slice of events straight from the `EventStore` and folds them synchronously; when used inside a `Command`, it exports its event filter (`neededEventsFilter`) so the parent `Command` includes it in its atomic optimistic-concurrency boundary (CCO / Dynamic Consistency Boundary). If a `Service` ever grows to need a materialized projection, it gets promoted to an internal `Query`.
- **No entity-wide projections in `Mod`:** projections are never attached to generic domain entities (`Core/Mod`). Binding every read model to a concrete `Command` or `Query` keeps vertical slices decoupled and independently replayable, preventing drift back toward shared monolithic CRUD tables.

---

## Interesting techniques

### Type system and functional core

- **Custom prelude ([`Proem`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Proem.purs)) & symbolic functions:** replaces verbose combinators with math, Greek, and Latin-inspired symbols for compact, visual data pipelines (`compose` becomes `◁`, `const` becomes `κ`, `pure` becomes `η`), typed effortlessly via VS Code snippets that expand standard names automatically.
- **Type-level programming (`RowList`):** leans on `RowList` and zero-cost coercion to eliminate repetitive boilerplate, from automated PostgreSQL index generation to compile-time event payload validation.
- **Extensible effects with `Run`:** composes side effects through the `Run` monad (algebraic effects) instead of rigid monad transformer stacks, keeping effects explicit, isolated, and easy to interpret.
- **Polymorphic variants for exceptions:** models business errors with `Variant` rather than generic `Error` types or unchecked throws, giving compile-time exhaustiveness guarantees at every call site.
- **Zero-cost abstractions (`Newtype`) & phantom types:** uses `Newtype` and phantom types pervasively to enforce domain invariants (such as tracking business states without runtime fields) while compiling down to raw native target primitives (JavaScript primitives, Go scalars/strings, Rust values, etc.) for maximum performance and seamless FFI/JSON interop.

### Domain engines and API

- **Type-driven, homegrown full-text search:** powered solely by PostgreSQL (no Elasticsearch). It natively handles typos (trigrams), accents, casing, joined words, and Postgres `A`/`B`/`C`/`D` weight classes. Type-level metadata (`FullTextSearchable` newtypes) lets the projection engine generate and maintain `tsvector` indexes and weights automatically without manual SQL migrations.
- **Robust type refinement & sanitization (DTO-free):** every base domain type (such as `Email`) is strictly refined and encapsulates its own sanitization rules, and the same pattern applies structurally to Command Fields. Cleaning and normalizing messy external inputs (like inconsistent JSON payloads) at the edge eliminates a separate DTO layer as long as API versions do not start piling up.
- **Custom typed GQL-like API engine:** a homegrown, strictly typed API engine inspired by GraphQL that explicitly encodes in the type system the exact *reason* a field was "nullified" (for example unauthorized vs. not found), ensuring bulletproof frontend consumption.

### Frontend styling

- **Type-safe CSS-in-PS DSL:** couples styling directly to components through custom symbolic combinators (such as `:|>` and `|*¨`), removing brittle string-based CSS classes so DOM structure and styling logic never drift apart. *(Much of the frontend is still "speed first" and messy; for a clean example with a natural SASS-like tree structure, see [`src/Inter/Ui/Router/Menu/Core/Items/Item/Style/Style.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Inter/Ui/Router/Menu/Core/Items/Item/Style/Style.purs).)*

---

## Event sourcing architecture (PostgreSQL native)

`b8x` runs on an optimized, PostgreSQL-native event sourcing architecture (implemented in [`EventStore.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/EventStore/Postgres/EventStore.purs) and [`Projector.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/Projection/Projector.purs)) designed for FAANG-level scale and high concurrency, powered by a lock-free, mathematically proven **Context Collision Observer (CCO)**.

Its guiding goal is to decouple physical infrastructure limits from business logic while preserving both strict ACID guarantees and a smooth developer experience.

![b8x PostgreSQL-native Event Sourcing architecture: lock-free CCO write path through PgBouncer store-lock and store tx_pool into store DB, and gapless read path via SQL polling TxID Ratchet and Gap Detector feeding pure projections into physically isolated edge DB](docs/assets/arch-event-sourcing.svg?v=768f55d0)

### 1. The lock-free CCO (write side)

To prevent the Write Skew anomaly under high load, overlaps are evaluated contextually so strictly independent contexts (such as "Alice" vs. "Bob") execute in pure parallel:

- **The Intent Registry (`UNLOGGED`):** before appending, a transaction registers its append "intent" (a `JSONPath` filter representing the context it depends on, plus incoming events) in a tiny ephemeral in-memory `UNLOGGED` table (`cco.append_intents`). By Little's Law, the table stays tiny (~30 rows even at 15,000 reqs/sec), keeping native C-level sequential scans instantaneous.
- **Bidirectional check & Enriched Atomic CTE:** collision detection is pushed directly into the final OCC `INSERT`. Postgres takes an atomic snapshot and verifies two conditions at once:
  1. **Sequence check:** is the expected version still valid?
  2. **Bidirectional CCO check:** do my events trigger someone else's registered `JSONPath` filter, or do their incoming events trigger mine?

  On any overlap, the `INSERT` safely returns `0` rows; the application rolls back cleanly, re-fetches the latest state, and retries.
- **The Sieve (DDoS protection):** under heavy contention on a *single* context (such as a "Flash Sale"), active collisions are counted in the registry before opening an application transaction. Once the threshold is reached, requests fail fast natively, protecting the main database pool from connection exhaustion.
- **Zombie Garbage Collection:** each intent holds a session-level heartbeat lock (`pg_advisory_lock`) so crashed servers never strand "zombie" intents. On collision, the incoming transaction probes `pg_try_advisory_lock` and silently clears dead zombies.

### 2. Mega-OCC (optimistic batching)

Even with lock-free CCO eliminating heavy locking, 10,000 parallel commands still generate 30,000 network roundtrips. Designed and proven in the companion concurrency POC as the architecture's scale-out batching layer for extreme write bursts, optimistic batching (**Mega-OCC**) pushes past physical TCP and context-switching ceilings:

- **The Mega-Intent:** an application buffer groups up to **100** requests, combines their contexts via the `JSONPath` `||` operator, and registers one mega-intent in the registry.
- **The Batched Lock-Free Insert:** one JSON payload carrying all 100 expected states is sent to Postgres. The enriched CTE unpacks it, checks all 100 expected versions, and evaluates the mega-intent bidirectionally in one pass, writing all 100 events in a single `INSERT` when clear.
- **Atomized Fallback:** if even one context in the batch collides, Mega-OCC rolls back immediately and falls back to sequential atomized execution for that batch to isolate the conflicting transaction.

This compresses thousands of network roundtrips and transactions into a fraction of the cost, comfortably achieving tens of thousands of events per second on a single instance.

### 3. TxID ratchet and gap detector (read side)

Because events are inserted asynchronously with a `BIGSERIAL` primary key, sequence numbers can commit slightly out of order due to OS thread preemption or network jitter:

- **The Ratchet (`pg_snapshot_xmin`):** to guarantee strict, gapless consumption, Projections (global subscribers) filter the event stream through PostgreSQL's native transaction visibility horizon. The cursor refuses to advance past a "newer" event while an "older" transaction is still active, silently handling 99% of out-of-order commits.
- **The Gap Detector:** for the rare remaining cases, the Gap Detector catches any non-contiguous sequence jump, pauses the cursor, and waits briefly for the missing transaction to commit or roll back.
- **Physical isolation:** for the Ratchet to remain safe, read models **must** live on a separate database instance (`edge`) so a slow projection write never freezes the `xmin` horizon of the primary event store (`store`).

### 4. Connection multiplexing (two-pool architecture)

Database connections are strictly multiplexed through **PgBouncer** (acting as a latency multiplier) across three dedicated targets (`store`, `store-lock`, and `edge`) to avoid CPU context-switching bottlenecks.

<details>
<summary>PgBouncer pool topology (<code>store</code>, <code>store-lock</code>, <code>edge</code>)</summary>

| Pool / Instance | Role |
| --- | --- |
| `store` (`tx_pool`) | Heavy event polling and appending. |
| `store-lock` (`lock_pool`) | Dedicated strictly to CCO heartbeat locks, guaranteeing background session locks never deadlock or starve the main transaction pool. |
| `edge` | Asynchronous projection writes, physically isolated from `store`. |

</details>

Because `lock_pool` caps connections tightly (for example at 100), it doubles as an application-level rate limiter: at most 100 workers touch the database concurrently while thousands of others wait cheaply in memory without hitting the OS network stack or Postgres. The Sieve then ensures only a tiny fraction open heavy transactions on `tx_pool`.

### 5. Why SQL polling beats logical decoding

**Logical decoding** (streaming directly from the WAL via Replication Slots) looks attractive on paper (zero lag, zero stutters, strict ordering), but breaks down for wide fan-out architectures where dozens of independent microservices connect directly to Postgres:

- **Hard slot limits:** every consumer needs a dedicated physical replication slot (PostgreSQL defaults to `max_replication_slots=10`).
- **The WAL ticking time bomb:** a replication slot prevents Postgres from pruning Write-Ahead Logs until acknowledged. A single crashed or disconnected microservice leaves an orphaned slot that stockpiles WAL files indefinitely until disk exhaustion crashes the database.

Sticking to **Ratchet XMIN (SQL polling)** achieves near real-time consumption safely, enabling limitless, risk-free fan-out directly from Postgres without external brokers like Kafka.

> Full proof and benchmark details live in the companion POC repository: [`ccc-postgres-concurrency-proof` (`feat/cco` branch)](https://github.com/0x000000000000000000001/ccc-postgres-concurrency-proof/tree/feat/cco), alongside the [original architectural discussion](https://github.com/ricofritzsche/ccc-postgres-concurrency-proof/issues/1).

---

## Current status

`b8x` runs in production on [books.actualitte.com](https://books.actualitte.com) while continuing to evolve:

- **Backend:** structurally mature. The closer you get to `Core`, the more battle-tested and refined the code is. A few peripheral corners (such as parts of Auth) are still being polished; in particular, the `MagicLink` code inside `Feat/Membership` was written "speed first" and awaits proper cleanup.
- **Frontend:** functional, with several "speed first" sections that remain visually unpolished. A major UI cleanup is planned soon.
- **Transparent note on "messy" code:** practically everything still rough or unpolished in this repository (most of the frontend, the Auth/Membership backend, and similar corners) has a **higher AI generation ratio**, written quickly to reach a working state and awaiting thorough human refactoring.
- **Expect occasional quirks:** you may still run into brief infinite loading (for example during background data remigration) or minor oddities as legacy data finishes transitioning to the event-sourced model.

---

## Links

- **New platform (PureScript):** [books.actualitte.com](https://books.actualitte.com)
- **Legacy platform (WordPress):** [leg.books.actualitte.com](https://leg.books.actualitte.com)
- **Compiler & polyglot ecosystem:** [`octopurs`](https://github.com/0x000000000000000000001/octopurs) · [`mu`](https://github.com/0x000000000000000000001/mu) · [`gopurs`](https://github.com/0x000000000000000000001/gopurs) · [`purust`](https://github.com/0x000000000000000000001/purust) · [`phpurs`](https://github.com/0x000000000000000000001/phpurs) · [`purjs`](https://github.com/0x000000000000000000001/purjs) · [`pypurs`](https://github.com/0x000000000000000000001/pypurs)

---

<p align="center">
  <em>Made with ❤️ for the PureScript community.</em> Have a good reading!
</p>
