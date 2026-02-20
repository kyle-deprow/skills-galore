---
applyTo: "**/*.kt,**/*.kts,**/build.gradle*,**/*.toml"
---

# Android Development Best Practices

Architecture and patterns for Android apps using Kotlin, Jetpack Compose, and Google's official guidance (NowInAndroid patterns). 22 rules across 6 categories, prioritized by impact.

---

## 1. Architecture (CRITICAL)

Core architectural patterns that affect every layer of the app.

- **Unidirectional data flow.** Events flow down (UI → Domain → Data), data flows up (Data → Domain → UI). Screens send actions to ViewModels; ViewModels expose read-only `StateFlow<UiState>`. Screens never interact with repositories or data sources directly.
- **Offline-first architecture.** Local Room database is the source of truth. The network is a sync mechanism, not a primary data source. Users see cached data immediately; `WorkManager` handles background sync.
- **Sealed interface UiState.** Model every screen's state as a `sealed interface` with explicit `Loading`, `Success`, `Error` variants. The compiler enforces exhaustive `when` handling — no impossible states, no forgotten cases.
- **StateFlow with WhileSubscribed(5000).** Expose UI state via `stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), initialValue)`. The 5-second timeout keeps upstream alive during config changes but cancels when the screen is truly gone.
- **Use cases are optional.** Only create domain-layer use cases when logic is reused by 2+ ViewModels or combines data from multiple repositories. Don't wrap single-repository calls in a use case.

## 2. Compose UI (HIGH)

Jetpack Compose patterns for testable, previewable UIs.

- **Route-Screen split.** Separate Route (ViewModel injection, navigation callbacks) from Screen (pure UI). The Screen receives all data and callbacks as parameters — testable and previewable without Hilt.
- **Stateless components.** UI components receive all data and callbacks as parameters. No internal data fetching, no `LaunchedEffect` loading data.
- **State hoisting.** Composables that display state don't own it. The caller provides state and receives events via callback lambdas.
- **collectAsStateWithLifecycle.** Always use `collectAsStateWithLifecycle()` to collect Flows. It stops collection when the app is backgrounded, preventing wasted work.
- **Multi-preview annotations.** Create `@ThemePreviews` (light + dark) and `@DevicePreviews` (phone + tablet) annotations for consistent preview coverage.
- **Stable keys for lazy lists.** Always provide `key = { it.id }` to `items()` in `LazyColumn`/`LazyRow`. Without keys, insertions or removals recompose every item.

## 3. Data Layer (HIGH)

Repository, DAO, and model patterns.

- **Repository pattern.** One public interface per domain area. Implementation is `internal` and offline-first: Room as source of truth, Retrofit for sync.
- **Flow, not suspend.** All data exposed as `Flow<T>`. Never use `suspend fun getX(): T` for data that changes over time. Room DAO queries return `Flow<List<Entity>>`.
- **@Upsert DAO.** Use `@Upsert` for insert-or-update (no manual conflict resolution). Delete by ID list for batch operations. All read queries return `Flow`.
- **Separate model layers.** Maintain Entity (Room), Network (Retrofit), and Domain (pure Kotlin) models. Map between them with explicit extension functions (`asExternalModel()`, `asEntity()`).
- **WorkManager sync.** Background sync via `CoroutineWorker` with network constraints. Each repository implements `syncWith(synchronizer)`.

## 4. Modularization (HIGH)

Multi-module project structure.

- **Feature api/impl split.** Each feature has `api` (navigation route, NavController extension) and `impl` (Screen, ViewModel, UiState, Hilt module). Only `app` depends on `impl`.
- **Standard core modules.** `model` (pure Kotlin), `data` (repositories), `database` (Room), `network` (Retrofit), `ui` (reusable composables), `designsystem` (theme), `testing` (test doubles), `common` (utilities), `datastore` (preferences).
- **Strict dependency rules.** Features never depend on other feature impls (use api for cross-feature navigation). Core never depends on features. `core:model` depends on nothing.
- **Pure Kotlin model module.** `core:model` has zero Android dependencies — plain `data class` only. Uses JVM library Gradle plugin, not Android library.

## 5. Testing (MEDIUM)

Test doubles and patterns.

- **No mocking libraries.** Hand-written test doubles implementing production interfaces. No Mockito, no MockK.
- **Test repositories.** Use `MutableSharedFlow(replay = 1)` with `sendX()` test hooks for controllable data emission.
- **ViewModel tests.** Inject test doubles, assert on `UiState` transitions using `runTest` and Turbine.
- **TestDispatcherRule.** JUnit rule that replaces `Dispatchers.Main` with `UnconfinedTestDispatcher` for deterministic coroutine tests.
- **Compose UI tests.** `createComposeRule()`, set content with app theme, pass known `UiState`, assert on semantic nodes and callback invocations.

## 6. Build Configuration (MEDIUM)

Gradle convention plugins and version management.

- **Convention plugins.** Shared config lives in `build-logic/convention/`. Plugin types: `AndroidApplicationConventionPlugin`, `AndroidLibraryConventionPlugin`, `AndroidFeatureConventionPlugin`, `HiltConventionPlugin`.
- **Version catalog.** All dependency versions in `gradle/libs.versions.toml`. Use type-safe accessors (`libs.hilt.android`) in build files.
- **Feature plugin.** `AndroidFeatureConventionPlugin` applies library + compose + hilt and adds core:ui, core:designsystem, navigation, lifecycle dependencies automatically.
