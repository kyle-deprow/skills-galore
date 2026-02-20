---
applyTo: "**/*.tsx,**/*.ts,**/*.jsx,**/*.js"
---

# React Composition Patterns

Composition patterns for building flexible, maintainable React components. Avoid boolean prop proliferation by using compound components, lifting state, and composing internals.

## 1. Avoid Boolean Prop Proliferation (CRITICAL)

Never add boolean props like `isThread`, `isEditing`, `isDMThread` to customize component behavior. Each boolean doubles possible states and creates unmaintainable conditional logic. Use composition instead.

- Instead of one component with `isThread`, `isEditing`, `isForwarding` booleans, create explicit variant components: `ThreadComposer`, `EditComposer`, `ForwardComposer`.
- Each variant composes shared internals (compound component parts) but is explicit about what it renders. No hidden conditionals, no impossible states.

## 2. Use Compound Components (HIGH)

Structure complex components as compound components with a shared context. Each subcomponent accesses shared state via context, not props.

```tsx
const Composer = {
  Provider: ComposerProvider,
  Frame: ComposerFrame,
  Input: ComposerInput,
  Submit: ComposerSubmit,
  Header: ComposerHeader,
  Footer: ComposerFooter,
}

// Usage — consumers compose exactly what they need
<Composer.Provider state={state} actions={actions} meta={meta}>
  <Composer.Frame>
    <Composer.Header />
    <Composer.Input />
    <Composer.Footer>
      <Composer.Submit />
    </Composer.Footer>
  </Composer.Frame>
</Composer.Provider>
```

Do NOT use monolithic components with `renderHeader`, `renderFooter`, `showAttachments` props.

## 3. Define Generic Context Interfaces (HIGH)

Define a generic interface for component context with three parts: `state`, `actions`, and `meta`. This interface is a contract that any provider can implement, enabling dependency injection.

```tsx
interface ComposerContextValue {
  state: ComposerState       // { input, attachments, isSubmitting }
  actions: ComposerActions   // { update, submit }
  meta: ComposerMeta         // { inputRef }
}
```

- UI components consume the interface, never the implementation.
- Different providers (ChannelProvider, ForwardMessageProvider, EditMessageProvider) implement the same interface.
- Swap the provider, keep the UI.

## 4. Decouple State Management from UI (MEDIUM)

The provider component is the only place that knows how state is managed. UI components consume the context interface — they don't know if state comes from `useState`, Zustand, or a server sync.

- Do NOT import state hooks (e.g., `useGlobalChannelState`) directly in UI components.
- The provider wraps state logic and exposes it through the generic context interface.
- The same `Composer.Input` component works with any provider because it only depends on the context interface.

## 5. Lift State into Provider Components (HIGH)

Move state management into dedicated provider components so sibling components outside the main UI can access and modify state without prop drilling.

- Do NOT trap state inside a component and then try to sync it up via `useEffect`, `onInputChange` callbacks, or `stateRef`.
- Instead, wrap the tree in a provider. Components that need shared state just need to be within the provider, not visually nested.

```tsx
<ForwardMessageProvider>
  <Dialog>
    <Composer.Frame>...</Composer.Frame>
    <MessagePreview />        {/* reads state from context */}
    <ForwardButton />         {/* calls submit from context */}
  </Dialog>
</ForwardMessageProvider>
```

## 6. Create Explicit Component Variants (MEDIUM)

Instead of one component with many boolean props, create explicit variant components. Each variant composes the shared pieces it needs.

```tsx
// Immediately clear what each renders — no boolean combination to reason about
<ThreadComposer channelId="abc" />
<EditMessageComposer messageId="xyz" />
<ForwardMessageComposer messageId="123" />
```

Each variant implementation is explicit about what provider/state it uses, what UI elements it includes, and what actions are available.

## 7. Prefer Children Over Render Props (MEDIUM)

Use `children` for composition instead of `renderX` props. Children are more readable and compose naturally.

- Use render props only when the parent needs to provide data to the child (e.g., `renderItem={({ item }) => ...}` in lists).
- Use children when composing static structure.

## 8. React 19 API Changes (MEDIUM)

> Only applies to React 19+ projects.

- `ref` is a regular prop — do NOT use `forwardRef`.
- Use `use(MyContext)` instead of `useContext(MyContext)`. `use()` can be called conditionally.
