<p align="center">
  <img src="assets/b8x-logo-badge.svg?v=27df14b3" alt="b8x logo" width="160" />
</p>

<h1 align="center">📚<br>b8x</h1>

<p align="center">
  A real-world, production-ready web platform built <strong>100% in <a href="https://www.purescript.org/">PureScript</a></strong>.
</p>

<p align="center">
  The public, shareable engine behind <a href="https://books.actualitte.com"><strong>books.actualitte.com</strong></a> (modern successor to the legacy <a href="https://leg.books.actualitte.com">WordPress site</a>).
</p>

<p align="center">
  <strong>2,711 modules</strong> (1,858 app) · <strong>4 active runtimes</strong> via <a href="https://github.com/0x000000000000000000001/octopurs"><code>octopurs</code></a> · <strong>70 µs</strong> page latency · <strong>2 vCPU / 8 GB RAM</strong>
</p>

---

My primary intention with this project is to demonstrate that **coding a large-scale, real-world web application in PureScript is not only possible, but immensely enjoyable and robust.** It aims to help move PureScript beyond its perceived "experimental" status and serves as a comprehensive, living guide to the concerns that matter most to everyday web developers.

As with any living production codebase, a few areas still have cleanup ahead of them (see [Current status](#current-status)).

---

## Performance and scale

The architecture is not only about safety and type-level guarantees; it is also engineered for speed and strict resource efficiency. A high-traffic load test highlighted the gap between the legacy stack and the event-sourced PureScript engine:

![Page response latency: b8x PureScript event-sourced vs Legacy WordPress, log scale (lower is better)](docs/assets/bench-page-latency.svg?v=8d9e4fbb)

![Sustained concurrency: b8x PureScript event-sourced vs Legacy WordPress (higher is better)](docs/assets/bench-concurrency.svg?v=f3acece6)

| Metric | Legacy system (WordPress) | `b8x` (PureScript / Event-sourced) |
| --- | :---: | :---: |
| **Page response time** | ~5 s *(struggling)* | **70 µs** |
| **Sustained concurrency** | 10 users/sec *(crashes beyond)* | **1,500 reqs/sec** |

### What this means at scale

| Traffic profile | Requests / day | Users / day | Monthly scale |
| --- | ---: | ---: | ---: |
| **Optimal capacity** | ~110M | ~60M | ~1.6B users/month |
| **Pessimistic capacity** *(peak heavy traffic)* | ~22M | ~11M | ~648M reqs/month *(~324M users/month)* |

These numbers rival major national newspapers, yet the entire stack runs effortlessly on a single budget-friendly **2 CPU cores / 8 GB RAM** server (less powerful than a standard laptop).

This level of efficiency guarantees extreme financial predictability: server upgrades will not be necessary for the foreseeable future, leaving image storage as the only growing cost (a few extra cents per year).

<sub>*Note: same story for backend API calls, with a factor ranging from 0.2 to 0.7 depending on the endpoint.*</sub>

---

## Polyglot and runtime-agnostic in production (`octopurs`)

**[books.actualitte.com](https://books.actualitte.com) runs live in production on [`octopurs`](https://github.com/0x000000000000000000001/octopurs)**, compiling **one standard PureScript 0.15 codebase** (**1,858** app modules, **2,711** total with dependencies, one unified `spago.yaml`) into **4 active runtimes collaborating inside a single API container**, all on that same **2 vCPU / 8 GB RAM** VPS:

| Runtime | Compiler / Call | Responsibility in `b8x` | Key numbers & notes |
| --- | --- | --- | --- |
| **Node.js** | [`purjs`](https://github.com/0x000000000000000000001/purjs) *(orchestrator)* | API, HTTP/I/O, PostgreSQL, RabbitMQ, background workers | Configured in [`octopurs.toml`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/octopurs.toml) |
| **Go** | [`gopurs`](https://github.com/0x000000000000000000001/gopurs) (`callAff @Go`) | HTML excerpt truncation & DOM tag healing ([`Excerpt.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/Excerpt/Go/Excerpt.purs) + [`Native.go`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Core/Mod/Article/Content/Excerpt/Native.go)) | **~0.05 ms** warm UDS, **5.3 MB** worker binary (102-module slice), drops `jsdom` from server boot |
| **Rust** | [`purust`](https://github.com/0x000000000000000000001/purust) (`callAff @Rust`) | HTTP ETag `xxhash64` digests ([`Hash.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/Hash/Rust/Hash.purs) + [`Native.rs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/Hash/Rust/Native.rs)) | **~0.06 ms** warm UDS, **1.0 MB** worker binary |
| **PHP** | [`phpurs`](https://github.com/0x000000000000000000001/phpurs) (`callAff @PHP`) | PASETO v3.local session encryption & verification via `ParagonIE\Paseto` ([`Paseto.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Util/Crypto/Paseto/Paseto.purs) + [`Native.php`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Util/Crypto/Paseto/Native.php)) | **~0.09 ms** warm UDS (105-module slice), 100% compatible with existing JS-issued session cookies |
| **Browser JS** | Halogen frontend | Client-side UI built from the exact same repository | **`0`** IPC endpoints, zero worker overhead |

![Warm local Unix-socket RPC latency across b8x active octopurs workers: Go, Rust, and PHP (lower is better)](docs/assets/bench-polyglot-ipc.svg?v=8e10e965)

The full **288-test integration suite** (live PostgreSQL + multi-runtime Go/Rust/PHP calls) runs as a single command over this polyglot stack.

### Compilation speed (2,711 modules)

Measured on the full `b8x` workspace (`2,711` modules, `Test.Main`, Apple M4 Pro; lower is better). Compiling **all 4 active runtimes together** via `octopurs` (embedding [`mu`](https://github.com/0x000000000000000000001/mu) + PBO) is still more than **2× faster** cold than compiling JavaScript alone with upstream `purs`, and 1-file edits skip untouched runtimes in **`0 ms`**:

![Cold compilation time on b8x (2,711 modules, Test.Main): purjs, phpurs, gopurs, octopurs 4-runtime polyglot, and upstream purs JS (lower is better)](docs/assets/bench-compile-b8x.svg?v=2db661e3)

![Multi-tier octopurs --dev 1-file incremental edits vs cold 4-runtime build on b8x (2,711 modules, 0 ms early cutoff on untouched targets) (lower is better)](docs/assets/bench-compile-octopurs-inc.svg?v=ec0388a7)

<sub>Source tables in [`polypurs`](https://github.com/0x000000000000000000001/polypurs): [single-target compilation (`b8x`)](https://github.com/0x000000000000000000001/polypurs#focus-on-b8x-js-vs-go-vs-php-vs-rust-vs-python-end-to-end-compilation-2711-modules-testmain) · [`octopurs` multi-tier slicing & 0 ms early cutoff](https://github.com/0x000000000000000000001/polypurs#focus-on-b8x-multi-tier-slicing--0ms-early-cutoff-2711-modules-js-go-rust-php).</sub>

### Single-target mode on demand (`--single-target`)

Moving to `octopurs` does **not** make single-runtime builds obsolete; it replaces the old manual symlink-swapping workflow with a first-class `--single-target` switch (via [`bin/target`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/bin/target) and [`bin/build`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/bin/build)) on the same unified `spago.yaml`:

```bash
bin/target auto       # Default: polyglot mode following @Go / @Rust / @PHP calls
bin/build             # Build all entries with octopurs (uses embedded mu + PBO)
bin/build -t go       # Collapse the entire backend onto Go (0 IPC, 0 workers)
bin/target php        # Set default single-target (auto|js|go|rust|php|python|erlang)
```

Forcing a single target collapses the whole call graph into **one runtime** (`0` IPC, `0` workers, falling back transparently to each leaf module's local `Native.*` implementation) without touching a single line of PureScript application code. Beyond the live 4-runtime production stack, the full 2,711-module workspace is continuously cross-validated in CI across **5 autonomous PureScript compilers**: [`purjs`](https://github.com/0x000000000000000000001/purjs), [`gopurs`](https://github.com/0x000000000000000000001/gopurs), [`phpurs`](https://github.com/0x000000000000000000001/phpurs), [`purust`](https://github.com/0x000000000000000000001/purust) (`cargo check`), and [`pypurs`](https://github.com/0x000000000000000000001/pypurs) (`py_compile`).

#### Earlier full-backend swap demo (now unified under `--single-target`)

Before running multiple runtimes side by side with `octopurs`, the entire `b8x` test suite and API were already validated by swapping the whole backend from Node.js to PHP ([`phpurs`](https://github.com/0x000000000000000000001/phpurs), running with its own native event loop and HTTP server, no PHP-FPM needed) or to natively compiled Go ([`gopurs`](https://github.com/0x000000000000000000001/gopurs), compiling into a single ultra-lightweight native binary that starts instantly) with zero application code changes:

**Tests:**

<p align="center">
  <img src="readme/bakswap1.gif" alt="Bakswap Demo 1" />
</p>

**UI & API:**

<div align="center">
  <video src="https://github.com/user-attachments/assets/bed48187-70b3-4886-9f68-af76516a8c6d" autoplay loop muted playsinline width="100%"></video>
</div>

For a deeper dive into this concept, read the full article: [The ultimate polymorphism: PureScript as a universal language](https://dev.to/0x1/the-ultimate-polymorphism-purescript-as-a-universal-language-5gdi).

---

## Philosophy: safety first, no implicit hell

Change just one tiny letter in something critical inside the business logic (for example `by @"id" ...` -> `by @"if" ...`), and the compiler immediately refuses the change.

Everything is built with uncompromising safety in mind. **Types are explicit**, constraints come afterwards, and there is no "implicit hell". If it compiles, you can deploy with a peace of mind that quickly becomes your new normal.

---

## Architecture and patterns

`b8x` applies classic software architecture principles in a purely functional setting:

- **100% PureScript (isomorphic & polyglot via [`octopurs`](https://github.com/0x000000000000000000001/octopurs)):** from the polyglot backend (Node.js orchestrator + Go, Rust, and PHP workers) to the Halogen browser UI and background workers, the entire application lives in one standard PureScript 0.15 codebase.
- **Hexagonal architecture (ports & adapters) / SOLID:** implemented the FP way, originally inspired by [this article](https://deque.blog/2017/07/06/hexagonal-architecture-a-less-declarative-free-monad/) and taken further with modern specialized libraries. Interfaces (Ports) are modeled using Algebraic Effects and the Free Monad pattern, and are interpreted into real side effects at the very last moment, exclusively in `Inter` entrypoints (via specialized monads such as `ApiM`):
  - `src/Core`: pure business logic, heavily isolated from the outside world.
  - `src/Infra` & `src/Inter`: adapters (UI, API, CLI, Workers).
- **Event sourcing & CQRS:** application state is a sequence of events, with Commands and Projections strictly separated. Thanks to the algebraic-effects / Free-Monad hexagonal style, separation of concerns remains absolute: even Projections and their Finders are pure algebraic constructs in `Core`, without a single trace of concrete implementation (such as SQL). They are built using a pure micro-DSL (`add`, `del`, `update`) and live naturally in `Core`, right next to their Features.
- **Domain-driven design (DDD):** modeled following [Rico Fritzsche's approach](https://blog.ricofritzsche.de) so the code closely reflects actual business needs (his blog is well worth a read).
- **Pragmatic infrastructure:** designed under tight financial constraints, optimizing for disk usage over RAM (PostgreSQL, robust file-system caching, RabbitMQ).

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
> **Pragmatic vertical slicing:** while the architecture is fundamentally hexagonal, a deliberate compromise favors maximal *Vertical Slicing*. When infrastructure or interface code strictly belongs to a single business module (for example an `Author` feature), those parts of `Infra` and `Inter` are placed inside the `Core` module's directory under explicit `Infra/...` and `Inter/...` subfolders. This avoids constant jumping across global trees and keeps each vertical slice self-contained when evolving business logic, while staying concise in scope (indexes, utility CLI commands, and similar glue).

---

## Interesting techniques

The codebase explores a range of expressive PureScript and systems patterns.

### Type system and functional core

- **Custom prelude ([`Proem`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Proem.purs)) & symbolic functions:** replaces verbose standard combinators with math, Greek, and Latin-inspired symbols for concise, visual data pipelines: `compose` becomes `◁`, `const` becomes `κ`, and `pure` becomes `η`. Typing them stays effortless via lightweight VS Code snippets that expand standard names automatically.
- **Type-level programming (`RowList`):** heavy use of `RowList` and zero-cost coercion eliminates repetitive boilerplate, such as generating PostgreSQL indexes automatically or validating event payloads at compile time.
- **Extensible effects with `Run`:** side effects are composed through the `Run` monad (algebraic effects) rather than rigid monad transformer stacks, keeping effect definitions explicit, isolated, and straightforward to interpret.
- **Polymorphic variants for exceptions:** business errors are modeled with `Variant` instead of generic `Error` values or unchecked throws. The compiler tracks every exception a function can yield and enforces exhaustive handling at every call site.
- **Zero-cost abstractions (`Newtype`) & phantom types:** pervasive use of `Newtype` and phantom types enforces strict domain invariants (such as tracking business states without extra runtime fields) while compiling down to raw native target primitives (JavaScript primitives, Go scalars/strings, Rust values, etc.) for maximum speed and frictionless FFI/JSON interop with zero runtime overhead.

### Domain engines and API

- **Type-driven, homegrown full-text search:** built entirely on PostgreSQL (no Elasticsearch). It natively handles typos (trigrams), accents, casing, and joined words, with Postgres `A`/`B`/`C`/`D` weight classes for high relevance. Type-level metadata (such as `FullTextSearchable` newtypes) drives the projection engine to automatically generate and maintain `tsvector` indexes and weights without manual SQL migrations.
- **Robust type refinement & sanitization (DTO-free):** every base domain type (such as `Email`) is refined and encapsulates its own sanitization rules, and the same principle applies structurally to Command Fields. Combining type-level and field-level sanitization lets the system tolerate, clean, and normalize messy external inputs (like inconsistent JSON payloads) right at the edge, eliminating a separate DTO layer as long as API versions do not start piling up.
- **Custom typed GQL-like API engine:** a homegrown, strictly typed API engine inspired by GraphQL that goes further on business precision, explicitly encoding in the type system the exact *reason* why a field was "nullified" (for instance unauthorized vs. not found) for bulletproof frontend consumption.

### Frontend styling

- **Type-safe CSS-in-PS DSL:** avoids brittle string-based CSS classes by coupling styling tightly to components through custom symbolic combinators (such as `:|>` and `|*¨`), guaranteeing that DOM structure and styles never drift apart. *(Much of the frontend is currently "speed first" and still messy; for a clean example with a natural SASS-like tree structure, see [`src/Inter/Ui/Router/Menu/Core/Items/Item/Style/Style.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Inter/Ui/Router/Menu/Core/Items/Item/Style/Style.purs).)*

---

## Event sourcing architecture (PostgreSQL native)

`b8x` runs on an optimized, PostgreSQL-native event sourcing architecture (implemented in [`EventStore.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/EventStore/Postgres/EventStore.purs) and [`Projector.purs`](https://github.com/0x000000000000000000001/b8x.pub/blob/main/src/Infra/Projection/Projector.purs)) built for FAANG-level scale and high concurrency, powered by a lock-free, mathematically proven **Context Collision Observer (CCO)**.

The core principle is to decouple physical infrastructure limits from business logic, preserving a clean developer experience alongside strict ACID guarantees.

### 1. The lock-free CCO (write side)

To prevent the Write Skew anomaly under high load, overlaps are evaluated contextually so strictly independent contexts (for example "Alice" vs. "Bob") execute in pure parallel:

- **The Intent Registry (`UNLOGGED`):** before appending, a transaction registers its append "intent" (a `JSONPath` filter describing the context it depends on, plus the incoming events) in a tiny ephemeral in-memory `UNLOGGED` table (`cco.append_intents`). By Little's Law, this registry stays tiny (~30 rows even at 15,000 reqs/sec), making native C-level sequential scans instantaneous.
- **Bidirectional check & Enriched Atomic CTE:** collision detection is pushed directly into the final `INSERT` (the OCC statement). Postgres takes an atomic snapshot and checks two conditions simultaneously:
  1. **Sequence check:** is the expected version still valid?
  2. **Bidirectional CCO check:** do my events trigger someone else's registered `JSONPath` filter, OR do their incoming events trigger mine?
  If an overlap occurs, the `INSERT` safely returns `0` rows; the application rolls back cleanly, re-fetches the latest state, and retries.
- **The Sieve (DDoS protection):** under heavy contention on a *single* context (such as a "Flash Sale"), active collisions are counted in the registry before opening an application transaction. Once the limit is hit, requests fail fast natively, shielding the main database pool from connection exhaustion.
- **Zombie Garbage Collection:** to keep crashed servers from stranding "zombie" intents in the registry, each intent holds a session-level heartbeat lock (`pg_advisory_lock`). On a collision, a new transaction probes the heartbeat (`pg_try_advisory_lock`) and silently clears dead zombies.

### 2. Mega-OCC (optimistic batching)

Even with lock-free CCO eliminating heavy locking, 10,000 parallel commands still imply 30,000 network roundtrips. Designed and proven in the companion concurrency POC as the architecture's scale-out batching layer for extreme write bursts, optimistic batching (**Mega-OCC**) breaks through physical TCP and context-switching ceilings:

- **The Mega-Intent:** an application-level buffer groups up to **100** requests, merges their contexts dynamically via the `JSONPath` `||` operator, and registers one mega-intent in the registry.
- **The Batched Lock-Free Insert:** a single JSON payload carrying all 100 expected states is sent to Postgres. The enriched CTE unpacks it, validates all 100 expected versions, and evaluates the mega-intent bidirectionally in a single pass. If everything holds, one `INSERT` writes all 100 events at once.
- **Atomized Fallback:** if even one context in the batch collides, Mega-OCC rolls back immediately and falls back gracefully to sequential atomized execution for that batch to isolate the conflicting transaction.

This compresses thousands of network roundtrips and database transactions into a fraction of the cost, comfortably reaching tens of thousands of events per second on a single instance.

### 3. TxID ratchet and gap detector (read side)

Because events are appended asynchronously with a `BIGSERIAL` primary key, sequence numbers can commit slightly out of order due to OS thread preemption or network jitter:

- **The Ratchet (`pg_snapshot_xmin`):** to guarantee strict, gapless consumption, Projections (global subscribers) filter the stream using PostgreSQL's native transaction visibility horizon. The consumer refuses to advance past a "newer" event while an "older" transaction is still in flight, silently handling 99% of out-of-order commits.
- **The Gap Detector:** for the rare remaining cases, the Gap Detector spots any non-contiguous sequence jump, pauses the cursor, and waits briefly for the missing transaction to commit or roll back.
- **Physical isolation:** for the Ratchet to work safely, read models **must** be written to a separate database instance (`edge`) so a slow projection write can never freeze the `xmin` horizon of the primary event store (`store`).

### 4. Connection multiplexing (two-pool architecture)

Database connections are strictly multiplexed through **PgBouncer** (acting as a latency multiplier) to avoid CPU context-switching bottlenecks:

| Pool / Instance | Role |
| --- | --- |
| `store` (`tx_pool`) | Heavy event polling and appending. |
| `store-lock` (`lock_pool`) | Dedicated strictly to CCO heartbeat locks, guaranteeing background session locks never deadlock or starve the main transaction pool. |
| `edge` | Asynchronous projection writes, physically isolated from `store`. |

Because `lock_pool` caps connections tightly (for example at 100), it acts as an application-level rate limiter: at most 100 workers touch the database concurrently while thousands of others wait cheaply in memory without hitting the OS network stack or Postgres. The Sieve then ensures only a tiny fraction of those workers proceed to open a heavy transaction on `tx_pool`.

### 5. Why SQL polling beats logical decoding

**Logical decoding** (streaming directly from the WAL via Replication Slots) looks appealing on paper (zero lag, zero stutters, strict ordering), but breaks down for wide fan-out architectures where dozens of independent microservices connect directly to Postgres:

- **Hard slot limits:** every consumer needs a dedicated physical replication slot (PostgreSQL defaults to `max_replication_slots=10`).
- **The WAL ticking time bomb:** a replication slot forbids Postgres from pruning Write-Ahead Logs until the consumer acknowledges them. One crashed or disconnected microservice leaves an orphaned slot that forces Postgres to stockpile WAL files indefinitely until disk exhaustion takes the database down.

Sticking to **Ratchet XMIN (SQL polling)** delivers near real-time delivery safely, with limitless, risk-free fan-out directly from Postgres and zero external brokers like Kafka.

> Full proof and benchmark details live in the dedicated POC repository: [`ccc-postgres-concurrency-proof` (`feat/cco` branch)](https://github.com/0x000000000000000000001/ccc-postgres-concurrency-proof/tree/feat/cco), alongside the [original architectural discussion](https://github.com/ricofritzsche/ccc-postgres-concurrency-proof/issues/1).

---

## Current status

This codebase is **under active development**:

- **Backend:** structurally mature. The closer you get to `Core`, the more battle-tested and refined the code is. A few peripheral corners (such as parts of Auth) are still being polished; in particular, the `MagicLink` code inside `Feat/Membership` was written "speed first" and is currently messy, awaiting cleanup.
- **Frontend:** functional, with several "speed first" areas that remain visually unpolished. A major UI cleanup is planned soon.
- **A transparent note on "messy" code:** practically everything that still feels rough or unpolished in this repository (most of the frontend, the Auth/Membership backend, and similar areas) has a **higher AI generation ratio**, written quickly to reach a working state and awaiting thorough human refactoring.
- **Expect quirks:** you may occasionally encounter infinite loading (for example during background data remigration) or minor oddities while legacy data continues transitioning to the event-sourced architecture.

---

## Links

- **New platform (PureScript):** [books.actualitte.com](https://books.actualitte.com)
- **Legacy platform (WordPress):** [leg.books.actualitte.com](https://leg.books.actualitte.com)
- **Compiler & polyglot ecosystem:** [`octopurs`](https://github.com/0x000000000000000000001/octopurs) · [`mu`](https://github.com/0x000000000000000000001/mu) · [`gopurs`](https://github.com/0x000000000000000000001/gopurs) · [`purust`](https://github.com/0x000000000000000000001/purust) · [`phpurs`](https://github.com/0x000000000000000000001/phpurs) · [`purjs`](https://github.com/0x000000000000000000001/purjs) · [`pypurs`](https://github.com/0x000000000000000000001/pypurs)

---

<p align="center">
  <em>Made with ❤️ for the PureScript community.</em> Have a good reading!
</p>
