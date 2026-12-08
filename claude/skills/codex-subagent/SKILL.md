---
name: codex-subagent
description: >-
  Delegate narrow, well-scoped work to a cheap Codex CLI implementer (`codex exec`, GPT-6-Luna) and review its diffs with a Claude Opus subagent (Agent tool, `model: opus`). Use for directed coding edits against a written plan, mechanical refactors, bulk file transformations, log/build/test monitoring, read-only research sweeps, and adversarial review of a diff before you commit it — anything where the task can be stated precisely up front and the result is checkable. Covers the implement → review → fix loop. Trigger on "delegate this to codex", "use codex", "hand this to a cheap model", "farm this out", "have Luna do it", "get Opus to review", or when you have a plan document and need someone to execute it. Do NOT use for open-ended design, ambiguous requirements, or anything you cannot verify afterwards.
---

# Luna implements (Codex), Opus reviews (Claude)

Run a cheap, capable, non-interactive implementer through the Codex CLI, and review
its diffs with a full-strength Claude subagent. Two roles:

| Role | Model | Isolation | Job |
|---|---|---|---|
| **Implementer** | `gpt-6-luna` @ `xhigh` + `service_tier=priority` (fast), via `codex exec` | `workspace-write` sandbox | Execute a written plan exactly. Never commits. |
| **Reviewer** | Claude `opus`, via the Agent tool | No Edit/Write tools (`Plan`/`Explore` subagent type) or an explicit "do not edit" instruction | Adversarially review the diff. Verdict `READY` or `ISSUES`. |
| **Parent (you)** | — | — | Write the plan, run the tests, arbitrate findings, make every commit. |

**Why Opus, not Sol (standing as of 2026-09-06):** the user standardized review
rounds on Claude Opus subagents machine-wide, replacing the earlier GPT-6.1-Sol
reviewer everywhere this skill is used. This trades Sol's free-against-Claude-limits
review for a more capable reader — Opus review rounds spend Claude session budget,
which is exactly what pushed reviews onto codex in the first place (see
`feedback-codex-implement-opus-review` in the spine-sense project memory: Claude
review rounds exhausted the session limit twice on 2026-08-01/02). Accept that
trade-off; Luna's implement/fix rounds stay on Codex and remain effectively free. If
session budget gets tight again, raise it with the user rather than silently reverting
to Sol.

The implementer **has no context on your conversation** — it only knows the prompt
you write, the files it can read, and its own exploration. The reviewer, since it runs
through the Agent tool, *does* inherit your conversation if spawned as a `fork`, but
should normally be spawned fresh (no `fork`) so it reviews the diff against the
written intent, not against everything you already believe about the change — the
same reason Sol never saw your context. Every failure mode below traces back to
under-specifying the task.

Delegation does not transfer responsibility. The parent owns correctness: you run the
suites yourself (outside the implementer's sandbox and without trusting the reviewer's
claims), you decide which of the reviewer's findings are real, and you make the
commits.

## Base command

```bash
codex exec \
  -m gpt-6-luna \
  -c model_reasoning_effort=xhigh \
  -c service_tier=priority \
  -C /abs/path/to/workdir \
  -s read-only \
  -o /abs/path/to/last-message.txt \
  "…the fully-scoped task…" < /dev/null
```

Always pass `< /dev/null` (or a real stdin payload). Without it, Codex blocks reading stdin.

**Flag reference (verified on codex-cli 0.146.0; re-verified on 0.148.0 —
`gpt-6.1-sol` read-only, `service_tier="priority"`, and `-o` capture all smoke-tested):**

| Flag | Use |
|---|---|
| `-m gpt-6-luna` | The model. Default in config may differ — always set it explicitly. |
| `-c model_reasoning_effort=xhigh` | Valid: `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`. Default `medium`. Use `xhigh` for coding, `low`/`medium` for monitoring and simple greps. |
| `-c service_tier=priority` | **This is the "fast" flag.** ~1.5x speed, higher usage cost. See below. |
| `-C <dir>` | Working root. Always absolute. |
| `-s <mode>` | `read-only` \| `workspace-write` \| `danger-full-access`. Default to `read-only`; escalate to `workspace-write` only when the subagent must edit files. |
| `--add-dir <dir>` | Extra writable dirs alongside `-C`. |
| `-o <file>` | Write the final assistant message to a file. Use this — do not scrape stdout. |
| `--output-schema <file>` | Path to a JSON Schema; forces the final message to match it. |
| `--json` | JSONL event stream on stdout, for programmatic monitoring. |
| `--skip-git-repo-check` | Required when the workdir is not a git repo (e.g. scratchpad). |
| `--search` | Enable live web search. Off by default. |
| `-a never` | Never prompt for approval. `codex exec` already defaults to this. |
| `--ephemeral` | Do not persist the session to disk. |

## Fast mode

There is **no `--fast` flag**, and `-m gpt-6-luna-fast` fails on ChatGPT-account auth
(`400: model is not supported when using Codex with a ChatGPT account`). "Fast" is a
*service tier*:

```bash
-c service_tier=priority     # displayed as "Fast" — 1.5x speed, increased usage
```

`fast` is **not** a valid `model_reasoning_effort` — it 400s with
`invalid_enum_value: Invalid value: 'fast'`.

**Luna always runs `priority`** (user decision 2026-09-02): the model is cheap enough
that the ~1.5x speed is worth it on every implement round, foreground or background.
This remains the owner's choice as of Dec 7. Do not generalize it to Astra:
automatic Astra escalation is Standard only, read-only, single-flight and time-capped.
Opus review rounds run through the Agent tool and have no `service_tier` knob.

Note `features.fast_mode` is a *different*, older knob (`-c features.fast_mode=true`,
still `stable` and enabled by default on this machine). Prefer `service_tier` — it is
the one that maps to the "Fast" display.

## Opus review (Claude, via the Agent tool)

Opus is the adversarial reader. It never writes: prefer a `subagent_type` that carries
no Edit/Write/NotebookEdit tools (`Plan` or `Explore` on this machine) so a rewrite is
structurally impossible, not just discouraged; fall back to `general-purpose` (or the
default) plus an explicit "do not edit anything" only when neither type fits the
review's shape. Spawn it always after Luna has finished a round, always against a
concrete diff, and always with a `name` so it can be resumed for later fix rounds
instead of re-described from scratch.

```
git -C /repo diff > /abs/run-dir/round1.diff
```

```
Agent({
  subagent_type: "Plan",              // no Edit/Write/NotebookEdit — read-only by construction
  model: "opus",
  name: "review-round1",              // keep it — resume this exact agent for round 2+
  description: "Adversarial review of round 1 diff",
  prompt: `
You are reviewing an uncommitted change in /repo.

Intent: <one paragraph — what the change is supposed to accomplish>
Files in scope: <exact list>
Constraints the implementer was given: <the scope fence from the plan>

Read the working-tree diff (git -C /repo diff) against that intent. Look for
correctness bugs, missed edge cases, requirements from the plan that were not
implemented, and anything touched outside the file list.
Report every fallback, default-on-missing, legacy or compat branch as a defect unless
the plan quotes an owner instruction for it.
Add a Bloat section: count production vs test lines per file yourself (inline test
modules count as tests), compare with the budget <budget>, and list concrete cuts
(file:line, what to remove or merge, estimated lines).

Do NOT edit anything. Do NOT run the test suite.

End your reply with exactly one verdict line:
  VERDICT: READY
or
  VERDICT: ISSUES
If ISSUES, precede it with a numbered list; each entry must give file:line, what
is wrong, and what correct looks like.
`,
})
```

Why the shape matters:

- **Enforce read-only with the agent type first, the prompt second.** Unlike Sol's
  codex `-s read-only` sandbox, the Agent tool has no OS-level read-only mode — a
  `general-purpose` reviewer physically *can* edit files. `Plan` and `Explore` have no
  Edit/Write/NotebookEdit tools at all, so use one of those whenever the review doesn't
  need something they lack; otherwise the "do not edit" line in the prompt is your only
  backstop, same as Luna's "do not commit."
- **It can still run read commands** — `git diff`, `grep`, reading files — same as Sol.
- **It can technically run the test suite — don't let it.** Sol's sandbox made this a
  moot point (no writable temp dir); Opus's Bash tool has no such limit, so "Do NOT run
  the test suite" must be said explicitly. Never accept an in-review test claim — *the
  parent runs the suites itself, outside the review agent.*
- **Force a machine-checkable verdict.** Grep the agent's final message for
  `VERDICT: READY` — same discipline as the old `-o` file grep, just no file to grep;
  read the returned report text (or ask it to write the verdict to a file if you need
  one for scripting).
- **Give it the intent.** Without the plan's intent and scope fence it reviews the diff
  against its own guess and produces plausible, irrelevant findings — this cost Sol
  nothing to get wrong and costs Opus real session budget, so it matters more now.
- **Resume it for fix rounds.** `SendMessage({to: "review-round1", message: "<fix
  summary + arbitration>"})` continues the same agent with full context, verifying just
  the fixes instead of a fresh full-cost sweep — this replaces codex's
  `resume --last`/`resume <session-id>`.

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
## The implement → review → fix loop

The full cycle, with the parent in the middle of every hop:

```
plan.md ──▶ Luna (codex, write) ──▶ parent: mechanical check + run suites
                                          │
                                          ▼
                                Opus (Agent tool, no-write) ──▶ VERDICT
                                          │
                          ISSUES ────────┴──────── READY
                             │                        │
            parent arbitrates findings          parent commits
                             │
       codex exec resume --last  (Luna's session, with the real findings)
                             │
                             └───────────▶ back to the mechanical check
```

1. **Plan.** Write `plan.md` yourself: exact deliverable, exact file list, scope fence,
   acceptance criteria, terminating token. Pipe it to Luna on stdin.
2. **Implement.** Luna at `xhigh`, `workspace-write`, told **"Do NOT commit"** — the
   parent owns history, and a worker commit makes the review round un-revertable. The prompt
   also says "Time box: 30 minutes (hard cap). Stop editing at 25 minutes and spend the rest
   running the listed checks." The parent counts lines at ~10 minutes and redirects a round
   running over 1.3x its budget.
3. **Mechanical check.** Sentinel present in the `-o` file; exit 0; no `"type":"error"`
   in the output; `git diff --stat` matches the promised file list. A file outside the
   fence fails the round on its own — do not review it, send it back.
4. **Parent verification.** Run the real suites and typecheck yourself, outside the
   implementer's sandbox. Do this *before* spawning Opus: there is no point spending a
   review round on code that does not compile.
5. **Review.** Opus, no-write agent type, against the diff, with the intent.
   `READY` → step 7.
6. **Arbitrate, then fix.** Opus raises theoretical findings — reachability is *your*
   call, not the reviewer's. Discard what is unreachable and say so; for what is real,
   continue Luna's own session with `codex exec resume --last "<enumerated findings>"`
   rather than re-describing the task. Then return to step 3.
7. **Commit.** The parent, always.

Before any review, count the diff (`git diff --numstat`, tests separate). More than 25%
over the step's line budget keeps the code and flags it for the batch review's
simplification pass (per-step only above 2x budget).

Review a step before landing only when it warrants it (see Land first); otherwise review
once per batch of landed steps and fix on main. **One fix round, no re-review**: the parent
verifies the listed fixes itself.
If Opus still reports ISSUES after two, the task is
mis-scoped, not mis-implemented — rewrite the plan and start a fresh Luna session.
Never loop on unarbitrated findings: two models will happily generate review rounds
forever.

Sequencing note: run Luna **backgrounded** (Bash tool, `run_in_background: true`), with
a timeout — a round runs up to its 30-minute cap and the foreground shell cap would kill it
mid-work, leaving a half-applied diff. The Opus reviewer needs no such flag: Agent
calls already run out-of-band and report back via task notification, so just spawn it
and keep working until that notification lands.

## Scoping rules — this is the whole job

Luna executes literally and does not push back. A vague prompt yields plausible,
wrong work. Before spawning, the prompt must contain:

1. **The exact deliverable.** "Edit `src/foo.py` so `add()` returns the sum" — not
   "fix the math bug".
2. **The blast radius.** "Change only that line." / "Do not touch any other file."
   / "Do not run the test suite." Luna will wander otherwise.
3. **Acceptance criteria you can check yourself** afterwards — a file's contents, a
   command that must exit 0, a string that must appear.
4. **A terminating token.** End with `Reply exactly DONE when finished.` so you can
   assert on `-o` output.

For anything longer than a paragraph, write a plan document and pipe it in:

```bash
codex exec -m gpt-6-luna -c model_reasoning_effort=xhigh \
  -C /repo -s workspace-write -o /tmp/out.txt \
  "Execute the plan provided on stdin exactly. Do not deviate. Reply PLAN_DONE." \
  < /tmp/plan.md
```

Stdin is appended to the prompt as a `<stdin>` block. This is the preferred shape for
directed coding: you keep the plan reviewable, and the invocation stays short.

## Task shapes that work

**Directed coding** — plan doc + `workspace-write` + `xhigh`. Verify by reading the
diff (`git diff`) yourself; never take "DONE" as proof.

**Mechanical bulk work** — "rename X to Y across these 14 files", "add type hints to
every function in this module", "convert these fixtures to the new format". Give the
file list explicitly rather than letting it discover the set.

**Monitoring** — `read-only`, `low` or `medium` effort, tight instruction:
```bash
codex exec -m gpt-6-luna -c model_reasoning_effort=low -C /repo -s read-only \
  -o /tmp/watch.txt \
  "Run 'npm test' once. If it passes reply PASS. If it fails, reply FAIL followed by the names of failing tests only, one per line. Do not fix anything." < /dev/null
```

**Read-only research** — "list every call site of `TenantPath` under `src/` with
file:line", "summarize what `docker/batch-stitch/entrypoint.sh` does in <=10 bullets".
Ask for `file:line` citations so you can spot-check.

## Structured output

When you need to consume the result programmatically, force a schema:

```bash
cat > /tmp/schema.json <<'EOF'
{"type":"object",
 "properties":{"status":{"type":"string"},"files":{"type":"array","items":{"type":"string"}}},
 "required":["status","files"],"additionalProperties":false}
EOF

codex exec -m gpt-6-luna -c model_reasoning_effort=xhigh -C /repo -s read-only \
  --output-schema /tmp/schema.json -o /tmp/result.json "…" < /dev/null
```

`-o` then contains exactly the JSON object.

## Parallel and background use

Each `codex exec` is an independent process — fan out freely. Give each one its own
`-o` file, and prefer `isolation`-style separation (distinct dirs or git worktrees) when
several will write, since they share no lock.

For short runs (well under 10 minutes), the Bash tool's `run_in_background: true` is fine;
its task id is the handle. Anything longer goes through `scripts/run-detached.sh` — see
"Launching and stopping detached work" below.

## Launching and stopping detached work (binding)

The machine is shared: other Claude Code sessions, Codex sessions, sibling workers and the
user's own shells may be running in the same repos, worktrees and scratch dirs, and their
command lines contain the same words as yours (`pytest`, `codex exec`, repo paths, prompt
text). You cannot see them unless you look. So:

1. **Launch every long run through `scripts/run-detached.sh [--stdin <file>] <prefix> <dir> <cmd…>`.** It
   starts the command in its own session (`setsid`), writes `<prefix>.pid` (session id,
   leader start time, dir), logs to `<prefix>.log`, appends `CODEX_EXIT:<rc>` and removes the
   pidfile when the run ends. The command's stdin is `/dev/null`; a prompt for `codex exec … -` must
   be passed with `--stdin <file>` (redirecting the launcher's own stdin does not reach the command).
   Detached and background shells may lack `~/.cargo/bin` on `PATH` (exit 127, "cargo: command not
   found"): export it in the launched script. Your own Bash background tasks have a task id — that is their
   handle.
2. **Stop only what you hold a handle for:** `scripts/stop-run.sh <prefix>` (kills that one
   session plus any descendants that started their own session — Codex sandboxes its test
   commands that way — after checking the leader's start time so a reused PID is never hit; TERM, then
   KILL after 10 s) or `TaskStop <task-id>` for your own background task.
3. **Never select processes by text or location alone.** No `pkill -f`, `pgrep -f`,
   `killall`, or loops over `/proc/*/cwd` that kill what they find. A command line or cwd
   match is not ownership: on 2026-12-06 such a loop killed a Luna round seconds after
   launch because its prompt mentioned pytest, and an earlier `pkill -f` killed its own
   shell.
4. **Before launching into, cleaning, or removing a worktree, run
   `scripts/who-else.sh <dir> <run-dir>`.** It lists every process working inside `<dir>`
   and marks the ones whose session, or an ancestor's, matches one of your pidfiles. Anything marked `UNKNOWN`
   may be another agent: do not launch a writer there, kill it, `git clean`/`reset`, or
   remove the worktree — tell the user what you found (PID, age, command name) and ask.
5. **If a handle is lost** (no pidfile, task id gone) and something must be stopped: show
   the user the candidate PIDs with `ps -o pid,sid,etime,args` and kill by numeric PID or
   `pkill -s <sid>` only after confirming ownership. Never guess.
6. **Containers outlive the session.** Killing `docker run` leaves its container running under
   the docker daemon. Give every container a run launches `--label claude.run=<prefix>`
   (same prefix as the pidfile); `stop-run.sh` stops containers with that label. To stop an
   unlabelled one, confirm it is yours from `docker inspect` (its mounts point at your
   worktree) and `docker stop <id>`; never stop containers by image name.
7. **Completion comes from the pidfile, never from log text.** `scripts/run-status.sh <prefix>…` prints
   `running`, `done:<rc>` or `gone`. Do not `grep CODEX_EXIT` anywhere in a log: workers print files and grep
   output that contain the same marker (a designer's log showed `65-CODEX_EXIT:0` from a file it read, and a
   watcher reported it finished while it was still running).
8. **Never edit a script in place while copies of it run.** Bash reads a running script lazily from its file, so
   an in-place edit can make a running watcher execute garbage later. Write a new file and `mv` it over the old
   one (new inode), or restart the running copies.
9. **Check before relaunching.** A run with a live pidfile is still running: don't start a
   second writer in the same tree. A missing `CODEX_EXIT` with no live session means it
   died — inspect its log and the worktree diff before resuming.

## Sessions (Luna's codex sessions only — for the reviewer, see "Resume it for fix rounds" above)

- `codex exec resume --last "follow-up instruction"` continues the most recent session.
- **Resume does not inherit flags or read stdin** (verified codex-cli 0.151.0): a resumed turn ignores piped stdin ("no stdin content was included") and reverts to the default read-only sandbox even when the original session was workspace-write. Pass the follow-up inline as the argument (`"$(cat fixes.md)"`) and repeat `-s workspace-write` explicitly: `codex exec -s workspace-write resume <id> "…"`.
- `codex exec resume <session-id> "…"` targets a specific one; the id is printed in the
  header and in the `thread.started` JSONL event.
- Use this instead of re-describing context when iterating on the same task.

## Gotchas

- **No conversation context.** Everything Luna needs must be in the prompt, in a piped
  plan, or on disk in `-C`.
- **`< /dev/null` or it hangs** on "Reading additional input from stdin...".
- **Sandbox warning is noise.** `Codex could not find bubblewrap on PATH … will use the
  bundled bubblewrap` is expected on this machine; it is not a failure.
- **Errors go to stdout, not just exit codes.** A 400 prints an `ERROR: {json}` block.
  Grep the output for `"type":"error"` — don't trust exit status alone.
- **`read-only` still executes commands** (it just can't write). If the subagent must not
  run anything, say so in the prompt.
- **Verify the work.** Read the diff, run the tests, check the file. Luna reports success
  optimistically. Delegation does not transfer responsibility for correctness.
- **Neither role's test claims are evidence.** Luna's sandbox can be missing network or
  temp-write permissions, so a sandbox failure gets reported as a code failure; the
  Opus reviewer can *actually run* the suite if not told not to, and its result isn't
  trustworthy either — it may be operating on stale state or a misreading of the diff.
  Re-run everything yourself.
- **Writable rounds may need network.** `workspace-write` blocks every socket, including
  `127.0.0.1`, so tests that use a local database, server or socket fail with
  `PermissionError: Operation not permitted`. Pass `--network` to `codex-task.sh` (it adds
  `-c 'sandbox_workspace_write.network_access=true'`), and repeat that `-c` on every
  `codex exec resume`, which does not inherit it.
- **Opus is advisory, not authoritative.** It will surface findings that cannot actually
  be reached. Arbitrate with the codebase in hand; write the reasoning down in the fix
  prompt so the next round does not re-raise it.
- **Never let a worker commit.** Say "Do NOT commit" in every writable prompt. Recovery
  from a worker commit is `git reset --soft` plus a re-review you did not need.
- **Long runs must be detached with `nohup`, not just backgrounded.** The Bash tool's
  `run_in_background` tasks are killed at the ~10-minute timeout cap (a `timeout` above
  600000 is silently clamped), which kills codex mid-review. For anything that can run
  long (xhigh reviews over a big repo have taken 2h): `scripts/run-detached.sh <prefix> <dir> codex exec …`
  (records `<prefix>.pid`), and watch for `CODEX_EXIT:` in `<prefix>.log` with background poll
  loops. Stop it only with `scripts/stop-run.sh <prefix>`. The detached process survives every watcher kill.
  (Observed 2026-08-30 during a 6-round Sol plan review.)
- **`resume --last` is unsafe on a shared machine — resume by session id.** `--last` can
  resolve to someone else's live codex session (e.g. the user's own interactive one) and
  fails with `thread-store conflict: thread … already has an active writer` — or worse,
  could continue the wrong thread. Grep the original run's log for the `session id:`
  header line and use `codex exec resume <session-id> "…"` instead.
- **`resume` still needs a trusted cwd.** It fails with "Not inside a trusted directory"
  if launched from a scratchpad; run it from the repo (or pass `--skip-git-repo-check`).
- **Resume the reviewer agent across fix rounds, not just Luna's codex session.** The
  Opus reviewer built a repo-context picture during round 1; `SendMessage` back to its
  `name` (see "Resume it for fix rounds" under Opus review) verifies targeted fixes in
  minutes instead of paying for another full-cost fresh sweep. Scope the follow-up to
  "verify these N fixes; do not re-review the rest; do not manufacture marginal findings
  to avoid READY."

## Helper

`scripts/codex-task.sh` in this skill wraps the common invocation:

```bash
~/.claude/skills/codex-subagent/scripts/codex-task.sh \
  --dir /repo --mode write --fast --out /tmp/out.txt \
  --plan /tmp/plan.md "Execute the plan on stdin exactly. Reply PLAN_DONE."
```

Also in `scripts/`: `cap-run.sh` (the hard round cap with checkpoint), `run-status.sh` (running/done/gone from the pidfile), `run-detached.sh` (launch a long command in its own session with a
pidfile), `stop-run.sh` (stop exactly that session), and `who-else.sh` (list processes in a
directory, marking yours and flagging everyone else's) — see "Launching and stopping
detached work".

Run it with `--help` for the full flag list. It is a convenience only — the raw
`codex exec` command above is equally fine and easier to tailor. It wraps `codex exec`
specifically: Luna is the default; Sol and bounded Astra design escalation are
also supported. Use `--astra-reason` for the latter (see shared delegation rules).
Astra exit 75 means another wrapper pass holds the lock; exit 124 means its wall
cap was hit. Do not automatically retry. Opus reviewers run through the Agent tool.
