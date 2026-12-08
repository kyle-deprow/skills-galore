---
name: codex-worker-delegation
description: Delegate bounded coding, review, and verification work to native Codex subagents using gpt-6-luna at xhigh reasoning. Use when the main Codex session should orchestrate implementation instead of editing delegated code itself.
---

# Native Codex Worker Delegation

The current Codex session is the orchestrator. Hand off bounded implementation
work through the native `spawn_agent` tool. Do not launch worker sessions from
the shell or use a second runtime for delegated coding.

## Luna coding worker

For ordinary implementation work, use the native worker role with the explicit
Luna tier:

```text
spawn_agent({
  agent_type: "worker",
  model: "gpt-6-luna",
  reasoning_effort: "xhigh",
  service_tier: "priority",
  message: "<strict task prompt>"
})
```

The model and reasoning override are intentional for this skill. If the
repository provides a configured specialist agent, use that agent type and
preserve its declared model and reasoning settings instead of forcing Luna.

## Why Luna needs structured handoffs

Luna performs best when the orchestrator removes ambiguity before delegation.
Do not send a broad goal and expect the worker to infer the architecture,
ownership, or completion criteria. Make the work concrete, narrow, and
mechanically verifiable.

Every coding handoff must include:

1. An explicit objective and acceptance criteria.
2. The exact files or directories the worker owns.
3. A precise scope fence naming files and actions that are out of scope.
4. Required behavior, interfaces, edge cases, and error handling.
5. Exact verification commands and a requirement to report real output.
6. A final report listing changed files, checks run, remaining risks, and a
   `DONE` sentinel only when the task is complete.

Use this prompt shape:

```text
You are the implementation worker. You are not alone in the repository. Do
not revert edits made by other agents. Own only the files listed below.

## Task
<specific implementation objective>

## Files you may change
- <exact path>

## Files you must not change
- <exact path or category>

## Requirements
- <precise behavior, interfaces, and edge cases>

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
List changed files, verification output, and unresolved issues. Reply DONE as
the final line only if the implementation is complete.
```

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
## Planning documents

For work spanning multiple files, phases, or dependent steps, create a real
plan file before dispatching implementation. Use the repository's established
planning directory. If it has no convention, use `.archive/PLAN-<task>.md`.

The plan must contain the file ownership, requirements, scope fence,
verification commands, implementation order, and completion criteria. Give the
worker the plan path and require it to read the plan in full before editing.
Keep the plan read-only unless it is explicitly listed as an owned file. Use a
new plan for a new task or materially changed scope.

Do not create a plan file for a genuinely single-file, single-step edit when
the inline handoff already captures the complete contract.

## Orchestration cycle

1. Inspect the repository enough to define a bounded task and decide what the
   parent can do locally without duplicating the worker's work.
2. Split parallel work into disjoint write sets. Never send two workers to
   edit the same unresolved files.
3. Spawn the worker with the full prompt or a pointer to the plan document.
4. Continue non-overlapping parent work while the worker runs. Use
   `wait_agent` only when its result is required for the next critical-path
   step.
5. Inspect the returned changes and run relevant verification independently.
   Do not trust a claimed test result without checking it yourself.
6. Review per step only when the step warrants it (see Land first): then spawn
   a separate read-only worker for one adversarial review of the diff. Otherwise
   land through the gate and review once per batch of landed steps.
7. If review finds defects, send concrete file-and-line findings to the owner
   with `send_input`, then verify the fixes yourself; no re-review round.
8. The parent owns final integration, verification, and commits unless the
   user explicitly delegates those actions.
9. Stop only workers you hold a handle for (agent id, exec session, or a
   `run-detached.sh` pidfile via `stop-run.sh`). Never `pkill -f`/`pgrep -f`
   or kill by cwd: other sessions you cannot see share these trees. Run
   `~/.claude/skills/codex-subagent/scripts/who-else.sh <dir>` before
   launching into or removing a worktree; leave UNKNOWN processes alone and
   tell the user.

## Review contract

Reviewers must check correctness, regressions, error handling, scope
compliance, tests, typing, security implications, and applicable repository
skills. Require findings grouped as `Must-Fix`, `Should-Fix`, and `Nits`, with a
final status of `READY`, `NEEDS WORK`, or `MAJOR ISSUES`. The review must also include a `Bloat` section: the reviewer counts production
vs test lines per file itself, compares them with the step's budget, and lists
concrete cuts with file:line and estimated lines saved.
Require the reviewer to report every fallback, default-on-missing, legacy or compat branch as Must-Fix unless the plan quotes an owner instruction for it.

## Boundaries

- Workers may operate only in the target repository and explicitly approved
  worktrees.
- Do not expose credentials, live runtime state, or deployment systems through
  a worker without explicit authorization.
- Do not silently switch runtimes or models after a worker fails.
- If a worker stops after planning, send: `Skip exploration. Execute the
  approved implementation plan now.`
- If a worker fails or disappears, inspect its status and on-disk changes
  before retrying; do not assume the work was lost or complete.

