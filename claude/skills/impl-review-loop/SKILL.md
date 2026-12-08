---
name: impl-review-loop
description: Run a scoped implement → review → fix loop from Claude Code with a selectable implementer (a fork of the parent via the Agent tool — recommended, claude/sol — Luna via Codex CLI, or Haiku 5.5 via the Agent tool) and a selectable reviewer (Sol via Codex CLI, or Opus via the Agent tool). Supports claude/sol (recommended), luna/sol, luna/opus, haiku/sol, haiku/opus. Use when the user names a pairing ("haiku/opus", "haiku implements and sol reviews", "luna/sol loop"), or asks for an implementer/reviewer loop against a written plan. Sibling of codex-subagent (which is fixed to luna/opus); this skill is the parameterized version. Do NOT use for open-ended design, ambiguous requirements, or work you cannot verify afterwards.
---

# Implement → review → fix, any of five pairings

The parent (you, the Claude Code session) writes the plan, arbitrates, runs the
real tests, and makes every commit. Two roles are pluggable:

| Pairing | Implementer | Reviewer |
|---|---|---|
| `luna/sol` | Luna — `codex exec`, `workspace-write` | Sol — `codex exec`, `read-only` |
| `luna/opus` | Luna — `codex exec`, `workspace-write` | Opus — Agent tool, `Plan` type |
| `haiku/sol` | Haiku 5.5 — Agent tool, `general-purpose` | Sol — `codex exec`, `read-only` |
| `haiku/opus` | Haiku 5.5 — Agent tool, `general-purpose` | Opus — Agent tool, `Plan` type |
| `claude/sol` (recommended) | Fork of the parent — Agent tool, `subagent_type: "fork"`, one per step/worktree | Sol — `codex exec`, `read-only` |

**Pick the pairing from the user's words.** If they name one, use exactly that. If
they name none, ask, offering `claude/sol` first as the recommended pairing (it measured faster with
fewer rounds than `luna/sol` on the Dec 7 2026 parity run; see the Claude-loop rule) — do not default silently. Never substitute a
model for an unavailable one; report it and stop that round.

| Role | Model / settings |
|---|---|
| Luna | `gpt-6-luna`, `model_reasoning_effort=xhigh`, `service_tier=priority` |
| Sol | `gpt-6.2-sol`, `model_reasoning_effort=high`, `service_tier=priority` |
| Haiku | Agent `model: "haiku"` (Haiku 5.5, `claude-haiku-5-5`) |
| Opus | Agent `model: "opus"` |

Haiku and Opus rounds spend Claude session budget; Luna and Sol rounds spend
Codex budget. Mention this to the user if a long loop on a Claude-heavy pairing
(`haiku/opus`) looks expensive, and keep review rounds to the minimum below.

Workers have **no context on your conversation** — only the prompt, the plan file
and what they find on disk. Every failure mode traces back to under-specifying.
Delegation does not transfer responsibility: you reproduce every check yourself.

## Delegation rules (binding)

Full rules, with the reasons and the data behind them: read
`~/.claude/skills/impl-review-loop/references/delegation-rules.md` before planning. This summary is identical in every
implement/review skill; the file is the single source.

- **Few outcome steps.** 3–5 vertical slices per plan that each land on their own. Name them
  `<Track> <n>/<N> · <outcome>` and start plans with `Progress: <landed> of <N> landed, <left> left`. No opaque codes.
- **Acceptance list before code.** When a reference, legacy code or spec exists, a read-only reviewer first lists every
  behavior the step must reproduce (file:line, current location, proving test). That list is the step's "done means".
- **Design only when needed, by a designer model.** A closed, reference-backed step needs an acceptance list,
  not a second design pass. Resolve genuinely open design questions in writing with Sol (`gpt-6.2-sol`, xhigh,
  read-only, Standard) from Claude Code or Fable (`claude-fable-5-2`, xhigh, read-only) from Codex. Reuse one
  accepted design across related steps; send only changed questions for revisions. The parent arbitrates. The
  designer names the smallest solution, acceptance rows, races/fences and tests; target one implementation
  round, at most two. Oversized designs get a simplification review before code. Claude forks or Luna implement.
- **Tier the process; every step pays ~1–1.5 h of fixed overhead.** Design, implementation, two reviews and full suites
  cost about the same for a 20-line step as for a 200-line one, so match the process to the step:
  - *Trivial closed step* (deploy/config file, a removal, about 30 lines or less): the parent does it, runs the targeted
    checks and lands it.
  - *Closed, reference-backed step* (the reference says exactly what to do, up to about +150 production lines, no
    restart/persistence/replay state): the parent writes the acceptance list, an implementer builds it, the landing
    gate passes, it lands. No designer and no pre-landing review; the batch review covers it.
  - *Open step, or one touching restart, persistence or core state*: designer, implementer, crash/replay sweep; one
    pre-landing correctness review only when it adds such state without a reviewed design (see Land first). Size
    overruns go to the batch review's Bloat section.
  - Merge steps that edit the same file when together they stay within about +250 production lines and outside restart
    paths; split anything designed above about +300 production lines before it starts.
- **Porting from a moving field branch.** The branch the field device runs is the spec, not an older reference branch;
  re-diff it before each step and record new commits in the plan. Port the intent, not the mechanism, where the target
  already has better data than the reference worked around (e.g. source timestamps vs. arrival-time heuristics), and say
  so in the plan. Every reference default or fallback becomes a question for the owner. When the question is what the
  device actually does, look at the device read-only and at its output data (e.g. photo EXIF) before answering: config
  files and environment variables can say one thing while the data shows another.
- **Verification hygiene.** A flake list cannot see tests a step edited inside their bodies: rerun alone every excused
  failure in a test the diff touches before landing. Never start a fix round while a verification run reads that tree.
  Reviewers diff against the step's merge-base, not a moving main. Parallel forks share the session scratchpad: each
  keeps its backups and scratch files in its own step directory, never at a fixed shared path. Edit quoted/CRLF ledgers line by line (a CSV writer
  re-quotes untouched rows). Never push another session's local branch: land from the step's own worktree under the
  shared landing lock with a fast-forward check (`git push origin HEAD:main`).
- **Astra is an exception, not a pipeline stage.** Keep Luna xhigh/Fast (priority). Escalate to Astra only for
  a named high-impact unresolved design decision after the normal designer, or when explicitly requested.
  First give it a compact evidence packet and one question, never a whole-repo discovery or repeat review.
  Use Standard, high effort, one read-only pass and one active Astra run across the machine; stop at 10 minutes,
  20 responses, or 1M aggregate input tokens (whichever is reached first; see shared rules for measurement).
  Do not automatically resume/relaunch Astra. Record the reason, usage and resolution. Honor the shared
  quota gate and cumulative task budget; no new automatic Astra runs at 85% weekly usage.
- **Measure value, not just tokens.** For the next development batch and subsequent multi-step loops, log
  each design/implementation/review attempt (including failures and resumes), actual usage and elapsed time,
  and whether its decision was accepted, work landed, or rework was needed. At batch completion compare
  quota per landed step, quality, and turnaround against comparable prior work; compare Astra passes with
  the Dec 7 audit baseline. Do not run an extra Astra pass just to collect a comparison. Keep the cheapest
  workflow that meets the same acceptance and verification gates; change tier/model defaults only on evidence.
- **Size by risk, not lines.** Luna writes ~350 lines inside 30 minutes. A step keeps to one invariant area
  (state machine, replay/crash harness, reference model); a new harness invariant is a step of its own.
- **Budget is a tripwire, not a gate.** Production and test lines are estimated from comparable code; more than 25% over
  keeps the code and flags the step for the batch review's simplification pass (a per-step simplification review only
  above 2x budget).
- **Hard 30-minute round cap, enforced by tooling** (`codex-subagent/scripts/cap-run.sh`). Implementing and fix rounds
  alike. At the cap, stop and checkpoint (untracked files included);
  the parent verifies, then starts a smaller round with an explicit remaining list. Never extend a round.
- **Size check at 10 minutes; checks before the cap.** At ~10 minutes the parent counts the round's lines
  (`git add -N . && git diff --numstat`); over 1.3x the round budget with tests still to come, it stops the round and
  resumes with an explicit cut list. Round prompts say: stop editing at 25 minutes and run the listed checks, so the cap
  never lands mid-check.
- **Implementer runs targeted tests only.** Slow suites (exhaustive, property, crash/replay, whole workspace) run once
  in the parent's verification.
- **Two hard prompt rules:** never change a test, harness, comparator, fixture or expected value to make a failing test
  pass (stop and report); never mock the component being changed.
- **Tests prove the design's acceptance rows, nothing more.** The design names each new or extended test and the row
  it proves; the implementer writes only those (a test it thinks is missing is reported, not written), extends existing
  tests and fixtures first, puts boundary values in one table-driven test, and never re-asserts one fact at several
  layers. Test budgets come from the rows, normally no more than production (removal and crash/replay steps excepted).
  Reviewers list tests that duplicate another test's proof or would not fail on a regression; the fix round cuts them.
- **Pre-flight and hygiene.** Refuse empty prompts; create build caches before the worker starts; never review a moving
  tree; check data files (columns, line endings, intended rows) before landing; stop only runs you hold a handle for
  (`stop-run.sh <prefix>` or your task id), never by command-line or cwd pattern.
- **No fallbacks, defaults, legacy or compat paths (owner rule).** A missing or unknown required input (a model
  for a role, a plan kind, a manifest field, an old-format record) is an explicit error or a visible state, never
  silently replaced by another value; old formats are rejected, not mapped onto new semantics. The parent never writes
  such a rule into a plan or design prompt and never labels anything an "owner decision" unless it quotes the owner.
  Before launching, grep plans and design answers for "fall back", "default", "otherwise", "if missing",
  "treat as", "legacy", "compat"; reviewers report each such branch as Must-Fix unless the plan quotes the owner.
  Deletions and test consolidations a design asks for happen in that round, never deferred to a later review.
- **Land first, review in batches (owner, Dec 8 2026: review rounds cost Codex quota and time).** A per-step review loop
  is the exception, not the default.
  - Landing gate: the step's targeted tests, the parent's fast verification (against a recorded known-flake baseline),
    clippy and fmt, plus the crash/replay sweep when persisted or restart state changed. Green: rebase on fresh main,
    land, and update the progress line in the same commit.
  - Review before landing only when the step warrants it: new persistence, restart, teardown or concurrency state
    without a reviewed design, or a safety-critical path. Then exactly one round: the parent arbitrates, the
    implementer fixes, and the parent verifies the listed fixes itself. No re-review round.
  - Closed, reference-backed steps (a port with an acceptance list) land without a pre-landing review.
  - After several steps land (about 4-8, or a finished track), run one comprehensive read-only review of the batch: the
    commit range on origin/main plus each step's design or acceptance list. Arbitrate, then fix the findings directly
    on main in small commits, each through the same landing gate. A follow-up batch review checks only the listed items.
  - Review findings already in hand for an unlanded step: fix the real defects (each with a bite), send should-fix
    items, test cuts and simplifications to the batch review, then land.
  - Simplification reviews also move to the batch review, unless a step is more than 2x its budget.
  - Measured (Dec 7-8 2026, rig hotfix port): per-step Sol loops took 3-5 rounds on stateful steps (one step four, one
    five, one three plus a redesign), each round re-running the full verification; most late-round findings were test
    strength and cuts rather than shipped defects.
- **Who implements: Claude forks by default, Luna when Claude budget is the constraint (owner, Dec 7 2026; full-day
  measurement).** In Claude Code, each designed step is implemented by a fork of the parent (Agent
  `subagent_type: "fork"`), each in its own worktree with its own build cache. Run every independent step in parallel.
  The parent implements only tiny steps itself, and fixes a one-line rebase fallout itself.
  - **Measured.** One rig parity plan, same Sol designer and reviewer throughout (`.archive/parity/metrics.py` in
    acreatlas-edge-rig). Luna loop: 10 steps. Claude loop: 34+ steps.
    - Codex tokens per step: about 1.25M with Luna; about 0.16M with forks, which is Sol alone.
    - Claude output tokens per step: about 70k with Luna; about 330k with forks, because forks spend the Claude budget.
    - Wall time per step: similar on easy steps (50–130 minutes in both loops). Throughput is about 3 landed per hour
      with forks.
    - The deciding difference is follow-through. Forks apply arbitrated fixes and cut lists. Luna fix rounds made
      correctness fixes but ignored cuts, leaving code at about 1.8× budget twice.
    - Forks also found real production bugs while writing the design's proofs.
  - **When to use Luna instead:**
    - from Codex skills;
    - for bulk mechanical work;
    - when the Claude budget, not Codex, is what runs out.

    Never send size cuts to Luna.
  - **Difficulty decides the rounds, not the implementer.**
    - Steps under about +150 production lines landed after one review.
    - Steps of +300 to +600 lines in restart, teardown or persistence paths took 3–6 review rounds in both loops, plus
      a redesign or two.
    - Split those at design time.
    - When a fork reports a design gap (BLOCKED with evidence), send the evidence to the designer (Sol xhigh) for a
      focused v2. Don't let the fork improvise.
  - **One review, fixes stay with the context.**
    - When a step warrants a pre-landing review (see Land first), Sol reviews it once, alongside the parent's full
      verification.
    - The parent arbitrates, then resumes the same fork with the arbitrated list (SendMessage to its agent id). The
      fork may push back with file:line evidence.
    - No re-review round: the parent verifies the listed fixes itself.
    - If Sol declines (it sometimes refuses drone or payload-safety code), the same prompt goes to an Opus `Plan`
      reviewer.
    - Never park a step after N rounds when the owner says land everything. Fix or redesign until it lands.
  - **Fork prompt rules.** Quote these in every fork prompt (forks broke each one until it was quoted):
    - no compat paths;
    - never use git stash;
    - tests only for the design's rows;
    - a bite for every fix;
    - don't stop on a time target: finish every round, then end with DONE.

    A fork can build on an unlanded predecessor through a "WIP base" commit (`git diff` of the predecessor applied and
    committed). When the predecessor lands, it rebases with `--onto origin/main <base>`.
  - **Landing hygiene.**
    - Uncommit a fork's squash for review (`git reset <base>`) so the reviewer sees the diff.
    - Land through one flock queue that rebases, rechecks and fast-forwards.
    - A rebase conflict goes back to the fork that holds the context.
    - Never run two full checks of one step at once; they share a target and give false reds.
    - When main itself goes red, bisect at once and list the test in the known-failing baseline so other landings
      continue. Fix it on its own short branch with a quick review, then take it out of the baseline.
    - TaskStop forks whose steps have landed, so background tasks don't pile up.
## 1. Plan (always the parent)

Inspect enough of the repo to bound the work: applicable `CLAUDE.md`/`AGENTS.md`,
the exact files the implementer owns, test commands, existing plan convention. For
multi-file or multi-step work write `<run-dir>/PLAN.md` (use the repo's plan
directory, else `.archive/PLAN-<task>.md`). Skip it for a single-file edit. It
states:

- the step name `<Track> <n>/<N> · <outcome>` and the progress line;
- the exact deliverable and implementation order;
- the line budget per component (production vs tests) and what the step does not do;
- **files allowed** and a **scope fence** (files/actions forbidden);
- acceptance criteria you can check yourself, and exact verification commands;
- the terminator: `Reply exactly DONE when finished.`
- **"Do NOT commit, reset, stash, or revert anyone else's changes."**

Run-dir = `.archive/<task>/` or the session scratchpad. Keep logs, `-o` files and
diffs there.

## 2. Implement

Prompt shape, identical for both implementers (the plan file carries the detail):

```text
You are the implementation worker. You are not alone in the repository; do not
revert edits made by others. Read <PLAN.md> in full before editing.

## Task
<objective + acceptance criteria>
## Files you may change
- <exact path>
## Files you must not change
- <exact path or category>
## Requirements
- <behavior, interfaces, edge cases, error handling>
## Verification
Run `<exact command>` and report its real output.
While iterating run only the tests that cover what you changed. Do not run the slow suites
(exhaustive, property, crash/replay, whole workspace): the parent runs them once after you report DONE.
Time box: 30 minutes (hard cap; the round is stopped at 30). Stop editing at 25 minutes and spend the rest running the
listed checks. Report progress honestly rather than overrun.
Never change a test, harness, fixture or expected value to make a failing test pass: stop and report it.
Never mock the component you are changing; test against the real one.
No fallbacks, defaults, legacy or compat paths: a missing or unknown required input is an explicit
error or visible state, never replaced by another value. If the plan seems to need one, stop and report.
## Completion report
Changed files, checks run with actual output, unresolved issues.
Do NOT commit. Reply DONE as the final line only if the work is complete.
```

### Luna (Codex)

Run detached — a round runs up to its 30-minute cap and Bash `run_in_background` tasks are
killed at the ~10 min cap. Write the prompt to a file, then:

```bash
~/.claude/skills/codex-subagent/scripts/codex-task.sh \
  --dir /abs/repo --mode write --effort xhigh --fast \
  --out <run-dir>/luna-r1.txt --plan <run-dir>/prompt-r1.md \
  "Execute the task on stdin exactly. Do not deviate." \
  > <run-dir>/luna-r1.log 2>&1
```

(`--fast` = `service_tier=priority`; the script already defaults to it for Luna.)
For long runs launch it through
`~/.claude/skills/codex-subagent/scripts/run-detached.sh <run-dir>/luna-r1 /abs/repo <cmd…>`
(own session, `<prefix>.pid`, `CODEX_EXIT:<rc>` appended to `<prefix>.log`); watch the log for
that marker **and** for the pidfile disappearing without it.

**Stopping work (binding):** launch long runs with
`~/.claude/skills/codex-subagent/scripts/run-detached.sh <prefix> <dir> <cmd…>` and stop
them only with `stop-run.sh <prefix>` or `TaskStop <task-id>`. Never `pkill -f`, `pgrep -f`,
`killall`, or kill what a `/proc/*/cwd` scan finds — other agents you can't see share these
trees and command-line words. Before launching into, cleaning, or removing a worktree, run
`who-else.sh <dir> <run-dir>`; anything `UNKNOWN` is someone else's: leave it and tell the
user. Full rules: codex-subagent, "Launching and stopping detached work".


**Network:** `workspace-write` blocks every socket, including `127.0.0.1`, so a
Luna round cannot reach a local test database or server unless you pass
`--network` to `codex-task.sh` (it adds
`-c 'sandbox_workspace_write.network_access=true'`). Pass it whenever the
verification commands need a database, a local server or any socket. `codex exec
resume` does not inherit it: repeat the `-c` flag on every resume.

### Claude fork (Agent tool) — the `claude/sol` implementer

One fork of the parent per step, each in its own worktree and build cache; launch independent steps together.
Write the prompt to `<run-dir>/fork-prompt.md` (the step, worktree, design path, targeted commands and the binding
rules from the prompt shape above, plus "bite proof each new test; report `loc.py`; end with DONE"), then:

```
Agent({
  subagent_type: "fork",              // inherits the parent's context and model; runs in the background
  description: "Implement <step>",
  prompt: "Read and follow <run-dir>/fork-prompt.md exactly. You implement that one step only; the parent reviews, verifies and lands."
})
```

Record the returned agent id (`<run-dir>/fork-ids.txt`): fixes go back to that fork with `SendMessage`. Forks
share the parent's model and budget, so keep each prompt narrow and never fork for a step the parent can finish in a
few edits.

### Haiku 5.5 (Agent tool)

```
Agent({
  subagent_type: "general-purpose",   // needs Edit/Write/Bash
  model: "haiku",
  name: "impl-r1",                    // keep: resume it for fix rounds
  description: "Implement <task>",
  prompt: "<the prompt above>\n\nBegin your report by stating your exact model ID."
})
```

Check the stated model ID is `claude-haiku-5-5`; if the `haiku` alias resolved to
something else, report that and stop rather than proceeding. Run it in the
background when you have parent work to do and wait for the completion
notification. Inline the plan path in the prompt; do not paste your own context.

## 3. Mechanical check, then parent verification

Before any review spend:

1. Completion sentinel `DONE` present (`-o` file for Luna, the agent's final message
   for Haiku); for Luna also exit 0 and no `"type":"error"` in the log.
2. `git diff --stat` matches the promised file list. A file outside the fence fails
   the round — send it back, do not review it.
3. **You** count the diff (`git diff --numstat`, tests and inline test modules
   separate). More than 25% over the step's budget keeps the code and flags the
   step for the batch review's simplification pass (per-step only above 2x).
4. **You** run the real tests/typecheck/lint. Worker-reported results are not
   evidence (Luna's sandbox can lack network/tmp; Haiku can misread output).
   Never review code that does not build.

## 4. Review (read-only, against the diff, with the intent)

Produce the diff once: `git -C /abs/repo diff > <run-dir>/round1.diff` (add
`git add -N` for new files so they appear). Reviewer prompt, same for both:

```text
You are a read-only reviewer of an uncommitted change in <repo>.
Intent: <one paragraph>
Files in scope: <list>      Scope fence given to the implementer: <fence>
Plan: <PLAN.md path>        Diff: <round1.diff path> (also: git diff)

Check correctness, regressions, missed edge cases, plan requirements not
implemented, error handling, scope compliance, tests, typing, security
implications, repo guidance. Do NOT edit, commit, reset, or run the test suite.
Report every fallback, default-on-missing, legacy or compat branch as Must-Fix unless the plan quotes
an owner instruction for it. Do not manufacture marginal findings to avoid READY.

Group findings as Must-Fix / Should-Fix / Nits; each with file:line, what is
wrong, what correct looks like. Add a Bloat section: count production vs test
lines per file yourself (inline test modules count as tests), compare with the
budget <budget>, and list concrete cuts (file:line, what to remove or merge,
estimated lines). End with exactly one line:
VERDICT: READY   or   VERDICT: ISSUES
```

Do not tell the reviewer your expected verdict or suspected defect.

**Over budget: adversarial simplification review** (separate reviewer, launched
in parallel with the correctness review, same read-only setup):

```text
You are a read-only adversarial reviewer of an uncommitted change in <repo>.
Intent: <one paragraph>   Plan: <PLAN.md>   Diff: <roundN.diff> (also git diff)
Line budget for this step: <prod> production, <tests> test lines.
Find every place this implementation can be made simpler while keeping the same
behavior: duplicate types or forwarding layers, second helpers for one
behavior, speculative options or states, defensive branches for impossible
states, re-implemented existing helpers, state the server already owns.
Count production vs test lines per file yourself. For each simplification give
file:line, the concrete change (remove / merge / replace with <existing
helper>), estimated lines saved, and any behavior risk. Structural problems are
refactors of this code, not rewrites. Do NOT edit or run the test suite.
End with: PROJECTED: <production lines after accepted cuts>
```

The parent merges the accepted simplifications with the correctness must-fix
items into one fix round.

### Sol (Codex, read-only)

```bash
~/.claude/skills/codex-subagent/scripts/codex-task.sh \
  --dir /abs/repo --model gpt-6.2-sol --effort high --fast --mode read \
  --out <run-dir>/sol-r1.txt --plan <run-dir>/review-prompt-r1.md \
  "Perform the review described on stdin." > <run-dir>/sol-r1.log 2>&1
```

Same detach/monitor rules as Luna for large repos (long reviews have run for
hours). `read-only` is an OS sandbox: Sol cannot write. Grep `-o` for `VERDICT:`.

### Opus (Agent tool, no-write type)

```
Agent({
  subagent_type: "Plan",          // no Edit/Write/NotebookEdit — read-only by construction
  model: "opus",
  name: "review-r1",              // resume for later rounds
  description: "Adversarial review of round 1 diff",
  prompt: "<reviewer prompt above>"
})
```

The Agent tool has no OS read-only mode, hence the `Plan` type; the prompt's "do
not edit / do not run the suite" is the backstop. Read the returned text for the
`VERDICT:` line. A reply without a verdict is not a completed review.

## 5. Arbitrate, fix, repeat

`READY` → step 6. `ISSUES` → **you** decide which findings are reachable and real;
discard the rest and write down why so the next round does not re-raise them. Send
only the enumerated, real findings back, with the same scope fence:

- Luna: resume **by session id** (`session id:` header in the log), never `--last`
  (it can hit someone's live session). From the repo dir:
  `codex exec -s workspace-write resume <id> "$(cat fixes.md)"` — resume does not
  inherit flags or read stdin, so repeat the sandbox flag and pass the text inline.
- Haiku: `SendMessage({to: "impl-r1", message: "<findings + arbitration>"})`.
- Claude fork: the parent fixes small findings itself, otherwise `SendMessage({to: "<fork agent id>", message:
  "<review path + arbitration>"})`; the fork may reject a finding with a reason. At most one review per step, and
  none for closed steps (see Land first); the parent verifies the fixes itself instead of a review round 2.
- Batch follow-up: the next batch review may verify the listed fixes (scoped to "verify these N fixes; do not
  re-review the rest").

Then go back to step 3. **One fix round, no re-review** (see Land first): the parent
verifies the listed fixes itself and lands; should-fix items, cuts and simplifications go
to the next batch review. If the fixes do not converge, the task is mis-scoped: rewrite
the plan. Never loop on unarbitrated findings. Steps 4-5 run per step only when the step
warrants a pre-landing review; otherwise they run once per batch of landed steps, against
the commit range on origin/main, and the fixes land directly on main.

## 6. Commit and report

Parent only. Report: pairing, changed files, checks you ran and their results,
review verdict and rounds, any findings you discarded, remaining risk.

## Gotchas

- `< /dev/null` (or a real stdin file) on every `codex exec`, or it hangs on stdin.
- Errors print to stdout: grep logs for `"type":"error"`, not just exit status.
- "bubblewrap not found" warning is noise on this machine.
- Don't build detached commands from nested inline quoting; use launcher files.
- Run implementers and reviewers sequentially on one tree — never review a slice
  while something is still writing it. Parallel implementers need disjoint files
  or separate worktrees.
- `codex exec resume` needs a trusted cwd (run it from the repo).
- Pinned IDs (`gpt-6-luna`, `gpt-6.2-sol` @ high) come from `~/.claude/skills/codex-subagent`
  and `~/.codex/skills/luna-*-implementation`; if a model is retired, update here.
