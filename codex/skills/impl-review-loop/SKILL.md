---
name: impl-review-loop
description: Run scoped implement and fix rounds with a selectable implementer (a worker of the parent's own model with Opus design and review: codex/opus, recommended; gpt-6-luna via spawn_agent, or Claude Haiku 5.5 via the Claude Code CLI), then review with a selectable reviewer (gpt-6.2-sol via spawn_agent, or Claude Opus via the CLI). Supports luna/sol, luna/opus, haiku/sol, haiku/opus. Use when the user names a pairing or asks for an implement-review-fix loop with a choice of models.
---

# Implement-review-fix, any of four pairings (Codex parent)

The parent Codex session owns the task definition, coordination, final
verification, and all git operations. Sibling of the fixed-pairing skills
`luna-sol-implementation` and `luna-opus-implementation`; this one is
parameterized and adds a Haiku implementer.

| Pairing | Implementer | Reviewer |
|---|---|---|
| `codex/opus` (recommended) | A worker of the parent's own model, `spawn_agent` (fork context when offered), one per step and worktree | Opus, Claude CLI (`--permission-mode plan`) |
| `luna/sol` | Luna, `spawn_agent` worker | Sol, `spawn_agent` worker (read-only) |
| `luna/opus` | Luna, `spawn_agent` worker | Opus, Claude CLI (`--permission-mode plan`) |
| `haiku/sol` | Haiku 5.5, Claude CLI (`acceptEdits`) | Sol, `spawn_agent` worker (read-only) |
| `haiku/opus` | Haiku 5.5, Claude CLI (`acceptEdits`) | Opus, Claude CLI (`--permission-mode plan`) |

Take the pairing from the user's words. If none is named, ask, offering `codex/opus` first as the
recommended pairing (the mirror of Claude Code's measured `claude/sol`; see "Who implements" below).
Do not default silently. Never substitute another model, runtime, or fallback:
if a model is unavailable, report it and stop the affected round. The one owner-sanctioned exception is the reviewer and
designer swap in "Who implements": Opus declines or the Claude CLI is out → a read-only Sol worker, and back when it returns. Never pass
`--fallback-model` to the Claude CLI.

| Role | Settings |
|---|---|
| Luna | `gpt-6-luna`, `reasoning_effort: xhigh`, `priority` tier |
| Sol | `gpt-6.2-sol`, `reasoning_effort: xhigh`, `priority` tier |
| Haiku | `claude -p --model haiku --effort xhigh` (Haiku 5.5, `claude-haiku-5-5`) |
| Opus | `claude -p --model opus --effort xhigh` |

Claude CLI rounds spend Claude budget; Luna and Sol rounds spend Codex budget.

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
  read-only, Standard) from Claude Code or Opus (`claude -p --model opus --effort xhigh --permission-mode plan`) from Codex. Reuse one
  accepted design across related steps; send only changed questions for revisions. The parent arbitrates. The
  designer names the smallest solution, acceptance rows, races/fences and tests; target one implementation
  round, at most two. Oversized designs get a simplification review before code. From Claude Code, Claude forks implement; from Codex, the parent's own workers implement (Luna for bulk work).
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
- **Who implements, from a Codex parent: the parent's own workers. Opus designs and reviews (owner, Dec 7 2026).**
  This mirrors the measured Claude Code cycle, where Claude forks implement and Sol designs and reviews, with the two
  roles swapped so that each harness calls the other model the way it is called.
  - **Implement.** Give each designed step to a worker of the parent's own model: `spawn_agent` with
    `agent_type: "worker"` and the parent's model and effort, plus fork context when the runtime offers it. Each worker
    has its own worktree and build cache. Run every independent step in parallel. The parent implements only tiny
    steps itself, and fixes a one-line rebase fallout itself.
    - Use Luna (`gpt-6-luna`, xhigh) for bulk mechanical work, or when the parent model's budget is the constraint.
    - Never send size cuts to Luna.
    - A Claude CLI implementer (`acceptEdits`) is the option when Codex budget, not Claude, is what runs out.
  - **Design (when needed).** Opus at xhigh through the CLI, read-only:
    `claude -p --model opus --effort xhigh --permission-mode plan --no-session-persistence --output-format text "$design_prompt"`.
    It writes the step design: the smallest solution, acceptance rows, every race and fence, the named tests, and an
    LOC budget. A worker that reports BLOCKED with evidence of a design gap sends that evidence to Opus for a focused
    v2. The worker does not improvise.
  - **Review once, fixes stay with the context.**
    - When a step warrants a pre-landing review (see Land first), Opus reviews it once through the same CLI in plan
      mode, alongside the parent's own full verification.
    - The parent arbitrates, then sends the arbitrated list back to the same worker with `send_input`. The worker
      may push back with file:line evidence.
    - No re-review round: the parent verifies the listed fixes itself.
    - If Opus declines, or the Claude CLI is unavailable, the same prompt goes to a read-only Sol worker
      (`gpt-6.2-sol`, xhigh).
    - Never park a step after N rounds when the owner says land everything. Fix or redesign until it lands.
  - **Why** (measured in Claude Code on one plan, Dec 7 2026, with the roles swapped). Parent-model workers with one
    cross-vendor review beat the Luna implement and fix loop:
    - Codex tokens per step: about 0.16M, against about 1.25M with Luna.
    - Wall time: similar.
    - Much better follow-through on arbitrated fixes and cut lists.
    - Real production bugs found while writing the design's proofs.
    - Difficulty, not the implementer, decides the rounds: steps under about +150 production lines landed after one
      review, while +300 to +600 lines in restart, teardown or persistence paths took 3–6 rounds. Split those at
      design time.
  - **Worker prompt rules.** Quote these in every worker prompt (workers broke each one until it was quoted):
    - no compat paths;
    - never use git stash;
    - tests only for the design's rows;
    - a bite for every fix;
    - don't stop on a time target: finish every round, then end with DONE.

    A worker can build on an unlanded predecessor through a "WIP base" commit, then rebase with
    `--onto origin/main <base>` once the predecessor lands.
  - **Landing hygiene.**
    - Uncommit a worker's squash for review (`git reset <base>`) so the reviewer sees the diff.
    - Land through one flock queue that rebases, rechecks and fast-forwards.
    - A rebase conflict goes back to the worker that holds the context.
    - Never run two full checks of one step at once; they give false reds.
    - When main itself goes red, bisect at once and list the test in the known-failing baseline so other landings
      continue. Fix it on its own short branch with a quick review, then take it out of the baseline.
    - Close workers whose steps have landed.
## Before delegation

Inspect enough of the repo to bound the work: applicable `AGENTS.md` files, the
exact files the implementer owns, test commands, plan convention. For multi-file
or multi-step work write a plan in the repo's planning directory (else
`.archive/PLAN-<task>.md`) with: implementation order and acceptance criteria;
exact files the implementer may change and the scope fence; verification
commands and completion criteria. Skip it for a single-file, single-step edit.
Keep run artifacts (prompts, logs, diffs) in one run directory.

## Implementation prompt (both implementers)

Include objective, owned files, forbidden files/actions, requirements and edge
cases, exact verification commands, and a completion report. Require the plan to
be read in full before editing and a final `DONE` line only if complete. Always
say: do not commit, reset, stash, or revert others' edits.

```text
You are the implementation worker. You are not alone in the repository.
Do not revert edits made by other agents. Own only the files listed below.
Read <PLAN path> in full before editing.

## Task
<specific objective and acceptance criteria>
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
Changed files, checks run with actual output, unresolved issues. Do NOT commit.
Reply DONE as the final line only if the implementation is complete.
```

### Luna: native worker

```text
spawn_agent({ task_name: "implementation", fork_turns: "none",
  model: "gpt-6-luna", reasoning_effort: "xhigh", service_tier: "priority", message: "<self-contained prompt>" })
```

If Luna stops after planning, send: `Skip exploration. Execute the approved
implementation plan now.` If it fails or vanishes, inspect status and the
worktree before retrying; never restart a live worker.

### Haiku: Claude CLI

Write the prompt to a file, pick a fresh UUID, and run from the repo root:

```bash
claude -p --model haiku --effort xhigh \
  --session-id "$impl_session" \
  --permission-mode acceptEdits \
  --output-format text \
  "$(cat "$run_dir/impl-prompt.md")" > "$run_dir/haiku-r1.txt" 2>&1
echo "CLAUDE_EXIT:$?" >> "$run_dir/haiku-r1.txt"
```

Add `--add-dir` after the prompt argument only if needed (it takes multiple
values). `acceptEdits` allows edits but still gates unlisted shell commands in
non-interactive mode; if the verification commands are blocked, add
`--allowedTools "Bash(<exact command prefix>:*)"` for exactly those commands
rather than widening the permission mode. Start the prompt with an instruction
to state its exact model ID first; require `claude-haiku-5-5` or stop. A zero
exit without the `DONE` sentinel is not completion. For fix rounds, resume the
same session after the process exits:
`claude -p --model haiku --effort xhigh --resume "$impl_session" --permission-mode acceptEdits "<findings>"`.

Generate session IDs with an available system tool such as `python3`; do not
assume a `python` shim exists. Preserve the session ID in the run directory so
every fix round can resume it.

Claude may not be permitted to read artifacts outside the working directory,
including `/tmp`, even when the parent can. Pass review findings in the resume
prompt, or explicitly add the artifact directory with `--add-dir`; do not make
completion depend on an unreadable review log.

## Parent check before review

Inspect the diff yourself: sentinel present, changed files match the owned list
(an out-of-fence file fails the round), the diff counted against the step's
line budget (`git diff --numstat`, tests separate; more than 25% over keeps the
code and flags the step for the batch review's simplification pass; per-step
only above 2x), and run the relevant tests/typecheck
yourself. Do not trust worker- or CLI-reported verification. Never spend a
review on code that does not build.

## Review prompt (both reviewers)

Give the task spec, repo guidance, changed-file paths, plan path, and
verification context. Do not give the expected verdict or a suspected defect.

```text
You are a read-only reviewer. Do not edit files, commit, reset, run the test
suite, or run destructive commands.
Intent: <paragraph>   Files in scope: <list>   Scope fence: <fence>
Review the working-tree diff (git diff, including untracked files) for
correctness, regressions, error handling, scope compliance, tests, typing,
security implications, and applicable repo skills. Do not manufacture marginal
findings. Group findings as Must-Fix / Should-Fix / Nits with file:line, what is
wrong, and what correct looks like. Add a Bloat section: count production vs
test lines per file yourself (inline test modules count as tests), compare with
the budget <budget>, and list concrete cuts (file:line, what to remove or merge,
estimated lines). End with exactly one line:
STATUS: READY | NEEDS WORK | MAJOR ISSUES
```


**Over budget: adversarial simplification review** (a separate read-only
reviewer, Sol or Opus, launched in parallel with the correctness review):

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

### Sol: native worker

```text
spawn_agent({ task_name: "review", fork_turns: "none",
  model: "gpt-6.2-sol", reasoning_effort: "xhigh", message: "<self-contained review prompt>" })
```

### Opus: Claude CLI

```bash
claude -p --model opus --effort xhigh \
  --no-session-persistence \
  --permission-mode plan \
  --output-format text \
  "$review_prompt" > "$run_dir/opus-r1.txt" 2>&1
echo "CLAUDE_EXIT:$?" >> "$run_dir/opus-r1.txt"
```

A successful exit without the `STATUS:` line is not a completed review.

## Fix loop

If the reviewer reports defects, decide yourself which are real and reachable;
discard the rest and say why. Send only concrete findings back to the same
implementer (Luna: new fix message to the worker or a fresh one with the same
scope fence; Haiku: `--resume`). Do not re-run the review: one fix
round, the parent verifies the listed fixes itself and lands (see Land first);
should-fix items, cuts and simplifications go to the next batch review. Still failing after two means the plan is
mis-scoped; rewrite it smaller.

## Parent verification and handoff

Reproduce tests and review the final diff. The parent owns git and commits.
Report pairing, changed files, model roles, checks run, review status and
rounds, Claude CLI exit statuses, discarded findings, and remaining risk.

## Long-run reliability

For runs over a few minutes preserve complete output and process handles and
monitor both completion and process death. Do not use nested shell quoting for
polling loops; provide an exact poll command (e.g. check for `CLAUDE_EXIT:` in
the output file or `kill -0 <pid>`). Launch long Claude CLI runs from a script
file, not inline-quoted. If a process is killed, inspect partial changes before
resuming; never restart a process that is still alive.

Stopping work (binding): the machine is shared with other Claude and Codex sessions
that you cannot see, working in the same trees with the same command-line words.
Launch long runs with `~/.claude/skills/codex-subagent/scripts/run-detached.sh
<prefix> <dir> <cmd...>` and stop them only with `stop-run.sh <prefix>` (or the
exec session/agent handle you hold). Never use `pkill -f`, `pgrep -f`, `killall`,
or kill what a `/proc/*/cwd` scan finds. Before launching into, cleaning, or
removing a worktree run `who-else.sh <dir> <run-dir>`; anything marked UNKNOWN
belongs to someone else: leave it and tell the user.

Claude's `--output-format text` may buffer all output until the run ends. For
long Haiku rounds, `--verbose --output-format stream-json` provides progress
events; inspect only event types and tool names when logs may contain sensitive
context. A quiet text log alone does not show that the worker is idle. If a
round appears stalled, check its process and worktree, then use a small same-model
health request before retrying a terminated round. Keep retries bounded and
preserve the original log and session ID.

Keep the unified exec session attached and poll it at least every 30 seconds.
When text output is buffered, inspect the exact Claude PID, its child commands,
and scoped file modification times. Treat an active test child or recent scoped
edit as progress. If none of those signals changes for 10 minutes, terminate
the round and split the task; total runtime alone is not a stall.

Give formatters an explicit scoped file list. Never run a repository-wide
formatter from a bounded implementation round, because restoring incidental
format changes can overwrite concurrent work.
