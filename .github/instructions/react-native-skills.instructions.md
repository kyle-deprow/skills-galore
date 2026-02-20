---
applyTo: "**/*.tsx,**/*.ts,**/*.jsx,**/*.js"
---

# React Native & Expo Best Practices

Comprehensive performance and UI guidelines for React Native and Expo applications. 36 rules across 8 categories, prioritized by impact.

---

## 1. List Performance (CRITICAL)

Virtualized list performance is the most impactful area in React Native. Scroll jank is immediately visible to users.

- **Always use a list virtualizer.** Use LegendList, FlashList, or FlatList instead of ScrollView with mapped children — even for short lists. Virtualizers only render visible items, reducing memory usage and mount time.
- **Never transform data before passing to lists.** Don't `.map()` or `.filter()` data inline before passing to virtualized lists. Virtualization relies on stable object references to know what changed — new references cause full re-renders of all visible items.
- **Memoize list items and pass primitives.** Pass only primitive values as props to list item components. Primitives enable shallow comparison in `memo()` to work correctly.
- **Stabilize callbacks at the list root.** Create a single callback instance at the root of the list. Items call it with a unique identifier instead of creating new callbacks each render.
- **Avoid inline objects in `renderItem`.** Inline objects create new references on every render, breaking memoization. Extract styles and objects.
- **Use compressed, appropriately-sized images.** Full-resolution images in lists consume excessive memory and cause scroll jank.
- **Keep list items lightweight.** Minimize hooks, avoid queries, and limit React Context access inside list items since virtualized lists render many items during scroll.
- **Use item types for heterogeneous lists.** When a list has different item layouts, use a `type` field and provide `getItemType` so items go into separate recycling pools.

## 2. Animation (HIGH)

GPU-accelerated animations and Reanimated patterns.

- **Animate only `transform` and `opacity`.** Never animate `width`, `height`, `top`, `left`, `margin`, or `padding`. These trigger layout recalculation on every frame. `transform` and `opacity` run on the GPU.
- **Use `useDerivedValue` over `useAnimatedReaction`.** When deriving a shared value from another, `useDerivedValue` is declarative and automatically tracks dependencies.
- **Use `GestureDetector` for animated press states.** Use `Gesture.Tap()` with shared values instead of Pressable callbacks. Gesture callbacks run on the UI thread as worklets with no JS thread round-trip.

## 3. Navigation (HIGH)

- **Always use native navigators.** Use `@react-navigation/native-stack` and `react-native-bottom-tabs` instead of JS-based navigators. Native navigators use platform APIs for better performance, native transitions, and correct behavior.

## 4. UI Patterns (HIGH)

- **Use `expo-image` for all images.** It provides memory-efficient caching, blurhash placeholders, progressive loading, and better list performance than React Native's `Image`.
- **Use `Pressable` instead of `TouchableOpacity`/`TouchableHighlight`.** Pressable is the modern, more flexible API.
- **Use `contentInsetAdjustmentBehavior="automatic"` for safe areas.** On root ScrollViews, let iOS handle safe area insets natively instead of wrapping in SafeAreaView or manual padding.
- **Use native context menus.** Use zeego for native platform menus instead of custom JS implementations. Built-in accessibility and consistent platform UX.
- **Use native modals.** Prefer `<Modal presentationStyle="formSheet">` or React Navigation v7 native form sheets over JS-based bottom sheet libraries.
- **Measure views with `onLayout`.** Use `onLayout` (not `measure()`) for view dimensions. Combine with `useLayoutEffect` for the initial synchronous measurement.
- **Use `StyleSheet.create` or Nativewind.** Follow modern styling: `borderCurve: 'continuous'` with `borderRadius`, `gap` over margin, `experimental_backgroundImage` for gradients.
- **Use `contentInset` for dynamic spacing.** Changing `contentInset` on a ScrollView doesn't trigger layout recalculation, unlike padding.
- **Use Galeria for image galleries.** `@nandorojo/galeria` provides native shared-element transitions with pinch/double-tap zoom and pan-to-close.

## 5. State Management (MEDIUM)

- **Minimize state variables.** If a value can be computed from existing state or props, derive it during render instead of storing it in state.
- **Use dispatch updaters for dependent state.** When next state depends on current state, use `setState(prev => ...)` instead of reading the state variable directly in a callback, to avoid stale closures.
- **Use fallback state pattern.** Use `undefined` as initial state and nullish coalescing (`??`) to fall back to parent/server values. State represents user intent only; fallbacks update reactively.
- **State must represent ground truth.** State variables should represent the actual state (`pressed`, `progress`, `isOpen`), not derived visual values (`scale`, `opacity`). Derive visual values via computation or interpolation.
- **Never track scroll position in `useState`.** Scroll events fire rapidly; state updates cause render thrashing and dropped frames. Use a Reanimated shared value or ref instead.

## 6. Rendering (MEDIUM)

- **Wrap all strings in `<Text>`.** React Native crashes if a string is a direct child of `<View>`.
- **Never use `&&` with potentially falsy values.** `{value && <Component />}` when `value` could be `0` or `""` will cause a hard crash in React Native because these are falsy but JSX-renderable, rendered outside a `<Text>` component.

## 7. React Compiler Compatibility (MEDIUM)

- **Destructure functions from hooks early.** Destructure functions at the top of render scope instead of dotting into objects. Destructured functions are stable references; dotting creates new references that break memoization.
- **Use `.get()`/`.set()` for Reanimated shared values.** With React Compiler enabled, use `.get()` and `.set()` instead of `.value` because the compiler can't track property access.

## 8. Monorepo & Configuration (MEDIUM-LOW)

- **Install native dependencies in the app directory.** In a monorepo, packages with native code must be installed in the native app's directory directly because autolinking only scans the app's `node_modules`.
- **Use single dependency versions across the monorepo.** Prefer exact versions over ranges to avoid duplicate bundles, runtime conflicts, and inconsistent behavior.
- **Load fonts natively at build time.** Use the `expo-font` config plugin to embed fonts instead of `useFonts` or `Font.loadAsync`.
- **Re-export from a design system folder.** Import third-party dependencies from a design system folder so app code has a single swap point.
- **Hoist `Intl` formatter creation.** Don't create `Intl.DateTimeFormat`, `Intl.NumberFormat` inside render or loops — they are expensive to instantiate. Hoist to module scope.
