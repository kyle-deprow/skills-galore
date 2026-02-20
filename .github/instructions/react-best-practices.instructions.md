---
applyTo: "**/*.tsx,**/*.ts,**/*.jsx,**/*.js"
---

# React & Next.js Performance Best Practices

Comprehensive performance optimization guidelines for React and Next.js applications. 57 rules across 8 categories, prioritized by impact.

---

## 1. Eliminating Waterfalls (CRITICAL)

Waterfalls are the #1 performance killer. Each sequential `await` adds full network latency.

- **Defer await until needed.** Move `await` into the branch where the value is actually used. Start the promise early, await late.
- **Use `Promise.all()` for independent operations.** When async operations have no interdependencies, execute them concurrently.
- **Use dependency-based parallelization.** For operations with partial dependencies, use `better-all` to start each task at the earliest possible moment.
- **Start promises early in API routes.** In API routes and Server Actions, start independent operations immediately even if you don't await them yet.
- **Use Suspense boundaries.** Instead of awaiting data in async components before returning JSX, use `<Suspense>` boundaries to stream content. Show the wrapper UI faster while data loads.

## 2. Bundle Size Optimization (CRITICAL)

Reducing initial bundle size improves Time to Interactive and Largest Contentful Paint.

- **Avoid barrel file imports.** Import directly from source files (`import { Button } from './Button'`), not barrel/index files that pull in everything.
- **Use `next/dynamic` for heavy components.** Lazy-load large components not needed on initial render.
- **Defer non-critical third-party libraries.** Analytics, logging, and error tracking don't block user interaction — load them after hydration.
- **Load modules conditionally.** Only load large data or modules when a feature is activated.
- **Preload on user intent.** Preload heavy bundles on hover/focus before they're needed to reduce perceived latency.

## 3. Server-Side Performance (HIGH)

- **Authenticate Server Actions like API routes.** Server Actions are exposed as public endpoints; always verify auth and authorization inside each one.
- **Use `React.cache()` for per-request deduplication.** Multiple calls within a single request execute the query only once.
- **Use LRU cache for cross-request caching.** `React.cache()` only works within one request; use LRU for data shared across requests.
- **Minimize serialization at RSC boundaries.** Only pass fields that the client actually uses across the Server/Client boundary.
- **Parallelize data fetching with component composition.** Restructure React Server Components to parallelize data fetches and eliminate server-side waterfalls.
- **Use `after()` for non-blocking operations.** Use Next.js `after()` to schedule logging/analytics work after the response is sent.

## 4. Client-Side Data Fetching (MEDIUM-HIGH)

- **Use SWR for automatic request deduplication.** SWR enables dedup, caching, and revalidation across component instances.
- **Deduplicate global event listeners.** Use `useSWRSubscription()` to share global event listeners (N instances = 1 listener).
- **Use passive event listeners for scrolling.** Add `{ passive: true }` to touch and wheel event listeners to allow immediate scrolling.
- **Version and minimize localStorage data.** Add version prefix to keys and store only needed fields.

## 5. Re-render Optimization (MEDIUM)

- **Defer state reads to usage point.** Don't subscribe to dynamic state (searchParams, localStorage) if you only read it inside callbacks.
- **Extract expensive work into memoized components.** Enable early returns before computation.
- **Hoist default non-primitive props.** When a memoized component has a default non-primitive optional parameter, extract it to a module-level constant to preserve memoization.
- **Use primitive dependencies in effects.** Specify primitive dependencies instead of objects to minimize effect re-runs.
- **Subscribe to derived booleans, not raw values.** Subscribe to derived boolean state instead of continuous values to reduce re-render frequency.
- **Derive state during render, not in effects.** If a value can be computed from current props/state, derive it during render instead of storing in state or updating in `useEffect`.
- **Use functional `setState` updates.** Prevents stale closures, eliminates unnecessary dependencies, and creates stable callback references.
- **Use lazy state initialization.** Pass a function to `useState` for expensive initial values so the initializer doesn't run on every render.
- **Don't wrap simple expressions in `useMemo`.** When an expression is simple and returns a primitive, the hook overhead may exceed the computation cost.
- **Put interaction logic in event handlers.** If a side effect is triggered by a specific user action, run it in the event handler, not as state + effect.
- **Use `startTransition` for non-urgent updates.** Mark frequent, non-urgent state updates as transitions to maintain UI responsiveness.
- **Use `useRef` for transient values.** When a value changes frequently and doesn't need to trigger re-renders (e.g., mouse position), store it in `useRef`.

## 6. Rendering Performance (MEDIUM)

- **Animate wrapper div, not SVG element.** Wrap SVG in a `<div>` and animate the wrapper for hardware-accelerated CSS3 animations.
- **Use `content-visibility: auto` for long lists.** Defer rendering of off-screen elements.
- **Hoist static JSX outside components.** Extract JSX that doesn't depend on props/state to avoid re-creation on every render.
- **Reduce SVG coordinate precision.** Fewer decimal places = smaller file size.
- **Prevent hydration flicker.** For client-side storage dependent content, inject a synchronous script that updates DOM before React hydrates.
- **Use `suppressHydrationWarning`** for intentionally different server vs. client values (random IDs, dates).
- **Use `<Activity>` for show/hide.** Preserve state/DOM for expensive components that frequently toggle visibility.
- **Use ternary, not `&&`** for conditional rendering when the condition can be `0`, `NaN`, or other falsy values that render visibly.
- **Prefer `useTransition`** over manual `useState` for loading states.

## 7. JavaScript Performance (LOW-MEDIUM)

- **Avoid layout thrashing.** Don't interleave style writes with layout reads.
- **Build index Maps for repeated lookups.** Multiple `.find()` calls by the same key should use a Map for O(1) lookups.
- **Cache property access in loops.** Store deep property lookups in a variable in hot paths.
- **Cache repeated function calls.** Use a module-level Map when the same function is called repeatedly with the same inputs.
- **Cache storage API reads.** `localStorage`, `sessionStorage`, and `document.cookie` are synchronous and expensive — cache reads in memory.
- **Combine multiple array iterations.** Multiple `.filter()` or `.map()` calls iterate the array multiple times; combine into one loop.
- **Check array length first.** Before expensive element-by-element comparisons, check `.length` — different lengths mean arrays can't be equal.
- **Return early from functions.** Skip unnecessary processing when the result is determined.
- **Hoist RegExp creation.** Don't create RegExp inside render; hoist to module scope or memoize.
- **Use loop for min/max, not sort.** Finding the smallest/largest element requires a single O(n) pass, not O(n log n).
- **Use Set/Map for O(1) lookups.** Convert arrays to Set/Map for repeated membership checks.
- **Use `toSorted()` instead of `sort()`.** `sort()` mutates in place which causes bugs with React state; `toSorted()` creates a new array.

## 8. Advanced Patterns (LOW)

- **Store event handlers in refs.** When used in effects that shouldn't re-subscribe on callback changes.
- **Initialize app once, not per mount.** Don't put app-wide initialization inside `useEffect([])`; use a module-level guard since components can remount.
- **Use `useEffectEvent` for stable callback refs.** Access latest values in callbacks without adding them to dependency arrays.
