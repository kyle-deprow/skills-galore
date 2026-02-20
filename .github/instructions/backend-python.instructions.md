---
applyTo: "**/*.py"
---

# Python Backend Best Practices

TDD, strong typing, Alembic, and clean architecture for the SpineSense Python backend. 18 rules across 5 categories, prioritized by impact.

---

## 1. Test-Driven Development (CRITICAL)

- **Red-Green-Refactor.** Write a failing test first, write the minimum code to pass, then refactor. Never write production code without a failing test demanding it.
- **Test behavior, not implementation.** Assert on return values, state changes, and side effects — not on which internal methods were called. Tests should survive refactors.
- **One assertion per concept.** Each test verifies one logical behavior. Multiple asserts checking facets of the same outcome are fine.
- **Arrange-Act-Assert.** Structure every test as three clear phases separated by blank lines.
- **No test interdependence.** Each test owns its own state. No global variables, no execution-order assumptions. Use function-scoped pytest fixtures.
- **Fixtures over factories.** Use pytest fixtures for reusable setup. Compose fixtures for complex scenarios. Reserve factory functions for parameterized domain object variations.

## 2. Type Safety & Pydantic (CRITICAL)

- **Strict Pydantic models at API boundaries.** All request/response schemas use `BaseModel` with `ConfigDict(strict=True, frozen=True)`. Strict mode rejects type coercion; frozen prevents mutation.
- **No primitive obsession.** Use `NewType` for domain IDs (`PatientId = NewType("PatientId", str)`). Prevents argument-swap bugs; mypy catches mix-ups at zero runtime cost.
- **Never use `Any`.** Narrow with `Union`, `Protocol`, or generics. This project runs `mypy --strict`, which flags implicit `Any`.
- **UTC datetimes only.** Use `datetime.now(UTC)`. Pydantic models use `AwareDatetime` to reject naive datetimes. Database columns use `TIMESTAMPTZ`.
- **`X | None` over `Optional[X]`.** Use PEP 604 union syntax. Never use mutable default values (`list`, `dict`) for optional parameters — use `None` and resolve inside the function.

## 3. Design Principles (HIGH)

- **YAGNI.** Don't build functionality until a test or requirement explicitly demands it. Speculative abstractions are usually wrong when the real need arrives.
- **DRY — extract on the third occurrence.** Tolerate duplication once. When the same pattern appears a third time, extract it — by then you know the true shape of the abstraction.
- **Single responsibility.** Each module, class, and function has one reason to change. Separate validation (Pydantic), business logic (service), and persistence (repository).
- **Dependency inversion.** Depend on `Protocol` types, not concrete implementations. Inject dependencies via constructor parameters. Production wires the real implementation; tests wire fakes.
- **Fail fast.** Validate inputs at boundaries — Pydantic at the API layer, precondition checks at service entry points. Use custom domain exception types (`PatientNotFoundError`), never bare `ValueError`.

## 4. Database & Alembic (HIGH)

- **One logical change per migration.** Don't bundle unrelated DDL. One table creation, one column addition, or one index per migration file.
- **Every migration has a downgrade.** Each `upgrade()` must have a working `downgrade()` that fully reverses the change. No `pass` downgrades in production code.
- **Separate schema and data migrations.** Never mix DDL (table changes) and DML (row updates) in the same migration. Use a multi-step approach: add column → backfill data → drop old column.
- **Descriptive migration messages.** Use `verb + object` format: `"create symptom_entries table"`, `"add insurance_carrier to patients"`. Never ticket numbers or vague labels.

## 5. Project Conventions (MEDIUM)

- **src-layout.** All source under `src/spine_sense/`, all tests under `tests/` with `test_` filename prefix mirroring source structure.
- **uv only.** Use `uv add`, `uv sync --extra dev`, `uv run pytest`. Never `pip install` or `poetry`.
- **No raw SQL construction.** Never use f-strings or `.format()` to build SQL. Use parameterized queries (`text("... WHERE id = :id")`) or ORM query builders. SQL injection is a HIPAA breach vector.
