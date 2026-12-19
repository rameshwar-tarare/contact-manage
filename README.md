# Offline-First Contacts Manager

A production-structured, **offline-first** Contacts Manager app built in Flutter against the [DummyJSON Users API](https://dummyjson.com/docs/users). The local SQLite database is the **single source of truth**: the UI always reads reactively from local storage, and offline mutations are queued, coalesced, and synced automatically with exponential backoff when connectivity returns.

- **GitHub:** https://github.com/rameshwar-tarare/contact-manage
- **Flutter Version:** `3.38.8` (channel `stable`, revision `bd7a4a6b5576630823ca44e3e684c53aa1a0f46`)
- **Dart SDK:** `3.10.7` (DevTools `2.51.1`)

---

## Setup & Run Commands

```bash
# Install dependencies
flutter pub get

# Static analysis
flutter analyze

# Run all unit & widget tests
flutter test

# Run tests with coverage report
flutter test --coverage

# Run on a connected device/emulator
flutter run

# Build a shareable debug APK
flutter build apk --debug
```

---

## Architecture

The codebase follows a clean layered architecture (**presentation → domain → data**) with strict separation of concerns. No networking or SQLite code lives inside widgets.

```mermaid
flowchart TD
    UI["Presentation Layer<br/>(Screens, Widgets, Riverpod Notifiers)"]
    UC["Domain Layer<br/>(Entities, Use Cases, Repository Interface)"]
    REPO["Data Layer<br/>(ContactRepositoryImpl, SyncEngine)"]
    LOCAL["Local Data Source<br/>(sqflite SQLite + Broadcast Streams)"]
    REMOTE["Remote Data Source<br/>(Dio -> dummyjson.com/users)"]
    CONN["ConnectivityService<br/>(connectivity_plus)"]

    UI --> UC
    UC --> REPO
    REPO --> LOCAL
    REPO --> REMOTE
    REPO --> CONN
    LOCAL -. "reactive watch streams" .-> UI
```

### Folder Structure

```text
lib/
  app.dart                     # MaterialApp root + provider-driven navigation host
  main.dart                    # Bootstraps SharedPreferences + ProviderScope
  core/
    error/                     # Typed AppException & domain Failure classes
    network/                   # Dio client (timeouts + error mapping) & ConnectivityService
    theme/                     # Material 3 light & dark themes
    utils/                     # Field validators, name splitter, Unicode-safe initials
  domain/
    entities/                  # Immutable Contact, SyncOperation, SyncSummary, results
    repositories/              # ContactRepository interface
    usecases/                  # Watch, Refresh, LoadMore, Search, Create, Update, Delete, Sync
  data/
    datasources/               # AppDatabase, SqfliteContactLocalDataSource, WebContactLocalDataSource, DummyJsonContactRemoteDataSource
    models/                    # Immutable ContactModel & SyncOperationModel (JSON + SQLite)
    repositories/              # Offline-first ContactRepositoryImpl
    services/                  # SyncEngine (reconnect listener + exponential backoff timer)
  presentation/
    providers/                 # Riverpod DI graph, navigation stack, theme, debounced list, form guard
    screens/                   # ContactsList, ContactDetail, ContactForm, SyncQueue
    widgets/                   # Avatar, SyncStatusBadge, SyncStatusBanner, ListTile, states, dialogs
```

---

## Key Technical Decisions

- **State Management & DI — Riverpod (`flutter_riverpod`):** Compile-safe dependency injection without global singletons, clean `StreamProvider` bindings for local database streams, and trivial provider overrides in unit and widget tests.
- **Local Database — SQLite (`sqflite` + `sqflite_common_ffi` in tests):** Real relational database on Android/iOS supporting indexed `LIKE` queries for offline search, atomic transactions across `contacts` and `sync_queue`, and deterministic in-memory unit tests without code generation. On Flutter Web (where `sqflite` has no default `databaseFactory`), `di_providers.dart` swaps in `WebContactLocalDataSource` implementing the exact same `ContactLocalDataSource` interface via `SharedPreferences` JSON storage so Chrome runs immediately with full offline/sync behavior.
- **Networking — `dio`:** Configured with explicit 10s connect/send/receive timeouts, `CancelToken` support for cancelling stale search requests, and exhaustive mapping of `DioException`s (including timeouts and cancellations) to typed exceptions/failures.
- **Immutable Models — hand-written + `equatable`:** Fast builds, zero generated file bloat, full null-safety, and transparent JSON/SQLite mapping.
- **Navigation — Riverpod state stack (`navigationProvider`):** Simple state-driven navigation using a sealed `AppPage` stack with `PopScope` back handling (no named route strings or `go_router` dependency).

---

## Offline-First & Sync Queue Design

### 1. Local Database as Single Source of Truth
- Every screen subscribes to reactive streams emitted by `AppDatabase` (`onContactsChanged`, `onSyncQueueChanged`).
- Creating, editing, or deleting writes immediately inside a SQLite transaction and flips the contact's per-row `sync_status` (`synced` / `pending` / `failed`).
- Pull-to-refresh merges remote data inside a transaction that **never overwrites** rows with `sync_status != 'synced'`, soft-deleted tombstones (`is_deleted = 1`), or locally created records (`is_local_only = 1`).

### 2. Stable Local Primary Key vs. `remoteId`
DummyJSON's `POST /users/add` is simulated and returns the same ID (`209`) for every created user. To prevent two offline-created contacts from overwriting each other when synced:
- Each offline-created contact receives an immutable negative local primary key (`-1`, `-2`, ...).
- When `POST /users/add` succeeds, the server ID is stored in a separate `remote_id` column instead of mutating `id`.
- `is_local_only = 1` ensures subsequent refreshes do not drop locally created records.

### 3. Conflict & Ordering Rules (Offline Mutations)
All queue mutations execute atomically per `contact_id`:
- **Create → Edit (offline):** Coalesced into the existing pending `create` operation with the latest payload, resetting attempts and retry timer. On reconnect, only one `POST /users/add` runs.
- **Create → Delete (offline):** Cancels out completely — the local row is hard-deleted and the pending `create` is dropped from `sync_queue`. Zero remote calls are made.
- **Edit → Edit (offline):** Coalesced into a single `update` operation with the latest payload.
- **Edit → Delete (offline):** Replaces any pending/failed `update` with a single `delete` operation and immediately sets `is_deleted = 1` (optimistic removal).
- **Delete Tombstones:** After a remote `DELETE` succeeds, a synced tombstone (`is_deleted = 1, sync_status = 'synced'`) is retained locally so pull-to-refresh won't resurrect contacts deleted against DummyJSON's simulated API.
- **Edited Remote Records:** Once a server-fetched contact is edited locally, `is_local_only = 1` prevents `refreshContactDetail`, pull-to-refresh, or search sync from overwriting your local edit with DummyJSON's unmodified simulated response.

### 4. Automatic Flush & Exponential Backoff
- `SyncEngine` listens to `ConnectivityService.onConnectivityChanged` and triggers a single-flight flush whenever the device transitions back online.
- If a queued operation fails, it is marked `failed`, `attempt_count` is incremented, `last_error` is saved, and `next_retry_at` is scheduled using capped exponential backoff: `baseBackoff * 2^(attempt - 1)` (default `2s → 4s → 8s → 16s → 32s → 60s` cap).
- The `SyncStatusBanner` and dedicated **Sync Queue** screen surface pending/failed counts, error details, next retry time, and a manual **Retry / Sync now** button.

---

## Edge Cases Handled

| Edge Case | How It Is Handled |
| --- | --- |
| First run with no internet (empty cache) | Shows a clean offline error state with **Retry** and **Add offline** buttons (no crash or infinite spinner). |
| Connection drops mid-pagination | Keeps already-cached rows visible and displays a retry footer inside the list. |
| Connection drops mid-sync | Re-checks connectivity before each queued item; stops cleanly and preserves remaining ops. |
| Rapid typing in search | 350ms debounce + Dio `CancelToken` + monotonic `_searchRequestId` guard to discard stale responses. |
| Create offline, then edit or delete before sync | Handled atomically via queue coalescing (`create+edit -> create`, `create+delete -> noop`). |
| Double-tap Save (duplicate submission) | Synchronous `isSubmitting` guard in `ContactFormController` disables the button and ignores duplicate taps. |
| Very long names / Unicode / emojis | `TextOverflow.ellipsis` in list rows, `SelectionArea` + wrapping in details, rune-safe initials extraction. |
| Small screens / rotation / text scaling | Flexible layouts (`Expanded`, `Wrap`, `SingleChildScrollView`, no hard-coded row heights). Verified at 360×740 with 1.5× text scale. |

---

## Testing & Coverage

Single command to run all tests:

```bash
flutter test --coverage
```

**Latest results:** `44/44` tests passing, `flutter analyze` passing with `0` issues.

| Layer | Covered / Total Lines | Coverage |
| --- | --- | --- |
| `lib/data/` | 891 / 1263 | **70.5%** |
| `lib/presentation/` | 742 / 1039 | **71.4%** |
| `lib/core/` | 63 / 111 | **56.8%** |
| `lib/domain/` | 76 / 172 | **44.2%** |
| **Total** | **1772 / 2585** | **68.5%** |

Test suites included:
- `test/core/validators_test.dart` — name/email/phone validators, `splitFullName`, Unicode/emoji `extractInitials`
- `test/data/contact_model_test.dart` — DummyJSON JSON parsing (complete + missing/null fields), DB round-trip, `hasMore`
- `test/data/contact_remote_datasource_test.dart` — mocked `Dio` pagination, timeouts, cancellation, CRUD endpoints
- `test/data/contact_repository_test.dart` — real in-memory SQLite (`sqflite_common_ffi`) + mocked remote covering caching, offline first run, mid-pagination drop, search/sort, duplicate DummyJSON `209` ID safety, all conflict/ordering rules, exponential backoff, and mid-sync disconnect
- `test/data/sync_engine_test.dart` — automatic reconnect flush & manual retry
- `test/data/web_contact_local_datasource_test.dart` — Web fallback coalescing & dirty merge guard
- `test/presentation/navigation_provider_test.dart` — provider-based navigation stack push/pop/goHome
- `test/presentation/contacts_list_screen_test.dart` — offline empty state, long Unicode names at 360×740 / 1.5× scale, per-row `Synced`/`Pending` badges, debounced search
- `test/presentation/contact_detail_screen_test.dart` — full details view, delete confirmation dialog, optimistic removal & back navigation
- `test/presentation/contact_form_screen_test.dart` — inline validation messages & double-tap Save guard
- `test/presentation/sync_queue_screen_test.dart` — empty state, failed operation details & manual retry

---

## Completed, Skipped & Assumptions

### Completed
- Must-have: Paginated infinite-scroll list (including warm-start `nextSkip` preservation), loading footer, graceful missing fields, pull-to-refresh, distinct initial loading / loaded / empty / error states, and per-row `Synced` / `Pending` / `Failed` badges.
- Must-have: Debounced search (350ms) with stale-response cancellation, remote search pagination, preserved query/scroll position across navigation, and offline local DB search.
- Must-have: Contact detail screen, validated create/edit form (double-tap protected), optimistic delete with confirmation dialog.
- Must-have: Offline-first SQLite source of truth, pending/failed sync queue, automatic reconnect flush, exponential backoff, conflict coalescing, sync queue screen.
- Must-have: Layered architecture, repository interface, Riverpod DI, Dio with timeouts, immutable models, `go_router`, unit & widget tests, clean Git history.
- Bonus completed: Persistent Light/Dark theme toggle, sort options (Default, Name A–Z, Name Z–A, City A–Z), GitHub Actions CI workflow (`.github/workflows/ci.yml`).

### Skipped / Known Issues
- **Web SQLite:** Android/iOS use `sqflite` SQLite; Flutter Web swaps in `WebContactLocalDataSource` (JSON persistence via `SharedPreferences`) so Chrome works without WASM worker setup.
- **Routing:** Uses Riverpod state-driven navigation (`navigationProvider`) instead of `go_router` by explicit project choice.
- **No server-side cursor pagination:** DummyJSON exposes `limit`/`skip` pagination rather than cursor/keyset tokens.
- **Simulated API persistence:** DummyJSON does not persist `POST`/`PUT`/`DELETE` server-side; the app keeps local-only records and delete tombstones intentionally so refreshes behave consistently.
- **Golden tests:** Skipped in favor of focused widget tests covering offline state, overflow/text scaling, debounce, validation, and double-tap protection.

### Assumptions
- Phone validation allows international `+`, digits, spaces, dots, hyphens, and parentheses with 7–15 digits total.
- Full name is split on whitespace into `firstName` and `lastName` (preserving multi-word surnames) when syncing with DummyJSON.
- Contacts created locally do not include an avatar URL, so the UI renders rune-safe initials derived from the name.
