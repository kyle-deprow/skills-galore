# Delegation rules (binding)

The single source for these rules. Every implement/review skill (Claude: impl-review-loop, codex-subagent;
Codex: impl-review-loop, luna-sol-implementation, luna-opus-implementation, codex-worker-delegation) carries the same
short summary and points here. Change the rules here, then the summary if it is affected.

## Tier the process to the step (lessons from the Dec 7 2026 hotfix port)

The run ported 15 field-hotfix commits (about 4.9k lines of C, C++ and Python, with tests) from the branch the drone
flies into the Rust rig, as 16 steps in 4 tracks, alongside another session running its own parity loop on the same
machine and main branch. Owner's question after a few hours: why so slow for what feels like copy-paste?

**What a step cost.** Every step went through the full pipeline: designer (Sol xhigh, 10–20 min), Claude fork
(9–40 min), correctness and simplification reviews in parallel (15–25 min), one fix round (5–20 min), the parent's
suites (10–25 min under load average 10–15, longer with the crash/replay sweep), then a serialized landing. That came to
roughly 1–1.5 h of wall time per step whatever its size: +73 production lines (Pilot focus guard) took about 2 hours.
The one step the parent did directly (a udev rule plus its install line) took about 10 minutes.

**What the pipeline bought.** The correctness review found real defects in 3 of the first 4 implemented steps: a
camera reconnect during a focus lock could still answer "focused", and a failed shutter-button release counted as
success; catch-up scoring was reported as live; a settlement test had been weakened so that it could no longer catch
an RTK delay leaking into GPS-only timing. Keep the correctness review and the crash sweep wherever state, restart or
concurrency is involved. The simplification review mostly trimmed tests; forks ran about 2× over their test budgets on
every step even with the rule quoted, and the correctness review's Bloat section was enough to cut them.

**Why a port is not copy-paste.** The reference was single-process code holding state in globals, files and environment
variables; the target splits one behavior across a per-device driver process, the wire contract, the daemon's IPC, a
deterministic core with durable state and replay, and needs fencing against reconnects and restarts the reference never
had. Several hotfixes were mechanisms working around data the target already had (drone timestamps reconstructed from
arrival times), and every reference fallback (a built-in shutter, a default delay, built-in mounts) hit the owner's
no-fallback rule and needed a decision.

**Rules that follow** (summarised in every skill):
- Tier the process by step type (see the summary bullet): trivial closed steps by the parent, closed reference-backed
  steps without a designer, the full pipeline only for open or stateful steps.
- Merge steps that share a file and stay small; split big stateful steps at design time.
- Port from the branch the field runs; re-diff it per step; port intent where the target has better data; turn reference
  defaults into owner questions.
- Check the device and its data before stating what it does. Here the box's drop-in forced a 1/3000 s shutter and the
  daemon logged applying it, yet the photos' EXIF showed 1/2000, 1/4000 and 1/1600: the owner's "are you sure? remote in"
  was right, and the answer changed the decision (no default shutter at all).
- Verification hygiene: rerun alone every excused flake in a test the diff edited; no fix round while a verification run
  reads the tree; review against the merge-base; edit CRLF/quoted CSV ledgers line by line; land only your own commits.
- Before adding a field to a persisted record that something re-verifies (receipts, digests, sealed facts), trace
  every reader that compares it. Here a new derived ground plane would have made every old flight's receipt mismatch
  and put the whole daemon into fail-closed after upgrade; a "no state migration" rule does not license that. A value
  derived deterministically from sealed data belongs where it is produced (at send time), not in the verified record.
  The fork found this by stopping with BLOCKED and file:line evidence, which is the behavior to ask for.
- Parallel forks share one session scratchpad. A fork's bite-proof helper backed files up to a fixed scratchpad path
  that another fork's helper also used; one restore wrote the other step's file into its tree. Backups and scratch files
  live in the step's own directory.

## Shape and size the work before delegating

Lessons from the PVY field-loop run (Dec 2026). That plan had 14 packages and about 80 worker
rounds; 6 packages were overhead (trims after landing, contract churn), and one package took
7 fix rounds and still did not land. Coordination and rework cost about as much as the code.

**Plan as few outcome steps as possible.**
- Each step is a vertical slice that lands on its own and changes something a user or the next
  step can observe. Do not cut by layer, repo or crate.
- Aim for 3–5 steps per plan, and keep no more than 3 in flight.
- Do not reserve migration numbers, protocol versions or contract versions in advance. Add
  endpoints to the one canonical contract, and take the next free number when you land.
- Before starting a step, check upstream `main` for changes to the contract or schema it
  depends on.

**Name steps so their progress is visible.**
- Format: `<Track> <n>/<N> · <outcome>`, for example `PVY 2/3 · Rig uploads requested
  originals`. The slug is `pvy-2of3-rig-originals`.
- Use the slug for the branch, the worktree, the run-log prefix and the plan heading.
- Start every plan and status page with `Progress: <landed> of <N> landed, <left> left`.
- Never use opaque codes like `WP03b`, `P5` or `T2`, and no letter sub-splits. If a step must
  split, renumber the whole plan, so N grows visibly, and say why.

**Write the size estimate before the first line of code.**
- For each step, give a line budget per component, split into production and test lines.
  Derive it by counting comparable existing code, for example "the existing original-upload
  path is 180 lines, so a targeted variant is about 120". Do not guess.
- Keep the spec to about one page, with an explicit list of what the step does not do. A long
  design yields long code: an 836-line design produced about 3,000 lines against a
  1,600-line budget.
- Prefer the design with the least durable state. If the server already owns a lifecycle and
  its endpoints are safe to call twice, the client polls, acts and reports. It does not keep
  its own copy of the lifecycle: no leases, failure tokens, fairness counters or cancellation
  protocol.
- The implementer reports production and test lines, counted the same way the parent counts
  them.

**The budget is a tripwire, not a gate. Never throw code away for size.**
- After a round, the parent counts the diff, for example with `git diff --numstat`, keeping
  production, tests (including inline `#[cfg(test)]` modules) and checked-in generated code
  separate.
- **Within budget:** the correctness review carries a short `Bloat` section, and nothing more
  is needed.
- **More than 25% over budget:** keep the code and run an **adversarial simplification
  review** of it, in parallel with the correctness review.
  - Use a separate read-only reviewer, so neither review anchors the other.
  - Ask it to find where this implementation can be simpler with the same behavior.
  - It counts production and test lines per file itself. For each simplification it gives
    file:line, what to remove, merge or replace with an existing helper, the estimated lines
    saved, and any behavior risk.
  - A structural finding, such as keeping a copy of a lifecycle the server already owns, comes
    back as a refactor of this code, never as a restart.
  - Give the budget as the reference number. Do not name suspected hotspots, and do not give
    an expected verdict.
- The parent arbitrates both reviews, then sends one combined fix round: the correctness
  must-fix items plus the accepted simplifications. The implementer refactors in place.
  Rejected simplifications are written down with the reason.
- What counts as bloat:
  - duplicate DTO or forwarding layers, or a second helper for the same behavior;
  - old and new paths side by side;
  - speculative options or states, or defensive branches for impossible states;
  - re-implementations of existing helpers;
  - oversized IPC or schema surfaces.
- Simplify before landing, not in a trim wave afterwards. A separate trim wave costs a full
  loop.

**Keep rounds short (binding; lessons from the Rust parity run, Dec 6 2026).**
Two units took 6–8 hours each. The causes were process, not model speed (fast mode was on), and each rule below
removes one of them.
- **Turn the spec into an acceptance list before the first line of code.** When a reference
  implementation, legacy code or written spec exists, a read-only reviewer spends about 15 minutes listing every
  behavior the step must reproduce, with file:line. That list is the plan's "done means" and the review's checklist.
  A plan written from "what is left in an old patch" missed six behaviors that the first full review found three
  rounds in, which forced a re-plan. Each review-and-fix cycle costs about an hour, so finding the gaps up front is
  the biggest single saving.
- **Hard 30-minute cap per round, enforced by tooling rather than judgment.** Implementing and fix rounds both get
  30 minutes. If Luna cannot implement a plan in 30 minutes, the plan is too complicated: size steps so that one round
  finishes them. At the cap the watcher kills the round and checkpoints the worktree, untracked files included
  (`git stash create` alone drops untracked files, i.e. new source files; `cap-run.sh` below commits a temporary
  index instead). The parent runs its full verification on that checkpoint, then starts a
  smaller round with an explicit remaining list. Never extend a round because it "is making real progress": every
  135–213-minute round in that run was extended that way. A round that hits the cap twice is mis-scoped: split it.
  Tool: start `~/.claude/skills/codex-subagent/scripts/cap-run.sh <prefix> <worktree> 30` detached next to every
  implementing round (`run-detached.sh <prefix>.cap <worktree> cap-run.sh <prefix> <worktree> 30`). At the cap it
  stops exactly that run (`stop-run.sh`), checkpoints tracked and untracked changes to `refs/caps/<run>` through a
  temporary index (the real index is untouched), and appends `CODEX_EXIT:CAP checkpoint=<ref>` to `<prefix>.log`.
- **Check size at 10 minutes; finish checks before the cap.** At about 10 minutes the parent counts the round's
  handwritten lines (`git add -N . && git diff --numstat`); over 1.3x the round budget with tests still to come, stop
  it and resume with an explicit cut list rather than paying for a simplification round afterwards. Every round
  prompt says: stop editing at 25 minutes and spend the rest on the listed checks, so the cap never lands mid-check
  (PVY 4/7: two rounds capped mid-check and each needed a full parent re-verification).
- **Claude loop: forks of the parent implement; one review; fixes stay with the context (owner, Dec 7 2026).** The
  owner asked whether the parent should implement itself because the Luna implement → Sol review → Luna fix loop was too
  slow, and to switch the skills over if measurements showed it was faster, better or cheaper. They did:
  - **Measured** (parity run, Dec 7 2026, `.archive/parity/metrics.py` in acreatlas-edge-rig): 10 Luna-loop steps vs
    the first 13 Claude-loop steps, same designer, same Sol review, same plan. Luna: 2.7 implementer rounds and
    about 1.25M Codex tokens per step, about 70k parent output tokens per step, 10 steps landed in about 2.3 h. Claude loop:
    one implementation pass of 20–40 minutes per step (a fork), about 0.1M Codex tokens (Sol only), about 130k Claude
    output tokens per step, 11 steps through implementation in 2 h. Sol found must-fix items in nearly every first
    review in both loops; test budgets overran in both (the test rule below still applies).
  - **How:** from Claude Code, each designed step goes to a fork of the parent (Agent `subagent_type: "fork"`) in its
    own worktree with its own build cache; independent steps run in parallel. The parent implements a tiny step itself.
    The fork prompt names the design file, the worktree, the targeted test commands and quotes these rules: tests only
    for the design's rows, no compat paths, never change a test to pass, never mock the changed component, bite proof
    for each new test, no commit, 30-minute target, report `loc.py` and end with DONE. Forks added compat encodings
    until the rule was quoted in the prompt.
  - **Review once, fix with the context.** Sol reviews each step once (plus the simplification review when over the
    tripwire), alongside the parent's verification. The parent arbitrates, then fixes small findings itself or resumes
    the same fork with the arbitrated list (SendMessage to its agent id); the fork may reject a finding with a reason.
    No fix rounds by a fresh model; should-fix leftovers and untestable races go to the follow-up list.
  - **Verification guard:** a targeted-verify script that excuses known flaky tests must never excuse a test the
    step's own diff adds or changes; rerun such a failure alone before landing.
  - Luna remains the implementer from Codex skills (no Claude fork there) and for bulk mechanical work when the Claude
    budget is the constraint.
  - **Full-day verdict (Dec 7 2026, 34+ fork steps against 10 Luna steps).** Forks stay the default implementer.
    - Codex cost per step: about 0.16M (Sol only), against about 1.25M with Luna.
    - Claude output cost per step: about 330k, against about 70k parent tokens with Luna.
    - Throughput: about 3 landed per hour; equal on easy steps.
    - Where forks win is follow-through on arbitrated fixes and cut lists, and finding real production bugs while
      writing proofs. Two examples: an airborne New-flight crash and a late-focus owner shutdown.
    - Luna is for Codex-side work, bulk mechanical edits, or when the Claude budget runs short.
    - Hard steps (+300 to +600 production lines in restart, teardown or persistence paths) took 3–6 rounds in either
      loop. Split them at design time.
    - A fork that reports BLOCKED with evidence of a design gap triggers a focused Sol-xhigh v2 design; the fork does
      not improvise.
    - The landing hygiene and fork-prompt rules are in SKILL.md under "Who implements".
- **The parent makes small fixes itself.** An arbitrated finding whose fix is under about 50 lines is fixed by the
  parent with a red/green test, not sent back for a 25–30-minute round (PVY 4/7's last finding: about 15 minutes
  direct). Bulk work stays delegated, in separate worktrees, so steps run in parallel and the parent's context stays
  small: it reads diffs and targeted ranges, never whole multi-thousand-line files.
- **Diff against the branch base, never a moving `origin/main`.** Remote-tracking refs are shared by every worktree, so
  another session's fetch moves `origin/main` under a running step; a diff against it then shows that session's commits
  reversed (PVY 5/7: reviews counted another track's removed card-fallback code as this step's, and size counts were
  inflated). Record the base commit when the branch starts and use it for diffs, line counts and review inputs; rebase
  only at landing.
- **Name every race before code, and overlap phases.** The designer lists each race next to its single fence,
  reusing existing fences. PVY 3/7 and 4/7 landed at 2–3x budget because review discovered owner-side races one or
  two per pass (3/7 redesigned once; 4/7 took three passes). Design the next step while the current one is in its
  final gate, run the parent's verification and the review together, and run the slowest full suite once, at
  landing. Each step's state lives on disk (plan progress line, design doc, run directory, saved refs), so a
  summarized parent context resumes from files.
- **Size steps by risk, not lines.** Luna writes 350 lines well inside 30 minutes; in the parity run it wrote
  390 lines with passing tests in 20 minutes when it had a finished reference to follow, and 151 lines in 213 minutes
  when the work fought a model checker and a crash/restore harness. What makes a round run long is an incomplete spec
  and the number of invariants a step must keep (state machines, replay or crash harnesses, reference models). Keep each
  step to one such invariant area, and give a new harness invariant a step of its own.
- **The implementer runs targeted tests only.** While iterating it runs only the tests covering what it touched, plus
  lint and format once at the end. Exhaustive, property, crash/replay and whole-workspace suites run once, in the
  parent's verification after DONE. Worker-reported results are not evidence anyway. One unit spent 73 minutes in
  259 test runs inside its rounds.
- **Pre-flight every launch.** The launcher refuses a missing or empty prompt or fix file, and resumes read a file
  named after the round id, so check that name. It also creates the build cache and target directories before the
  worker starts: sandbox write paths are fixed when the session starts, so a missing directory stays read-only all
  round. One cache or target directory per worktree.
- **Design first only for open questions (the owner's decision, Dec 6–7 2026).** State ownership, restore
  and lifecycle reconciliation need a concrete design before implementation. A closed, reference-backed step
  does not need a separate design model: its acceptance list is enough. The parent arbitrates decisions, and
  reuses an accepted design for related steps; a revision addresses only the question that changed.
  - From Claude Code skills: **Sol at xhigh, Standard** (read-only), e.g.
    `codex exec -m gpt-6.2-sol -s read-only -c approval_policy=never -c model_reasoning_effort=xhigh
    -c service_tier=default --skip-git-repo-check -o <design.txt> - < <prompt.md>`.
    For detached launches use `run-detached.sh --stdin <prompt.md> <prefix> <dir> codex exec … -o <prefix>.txt -`.
    The non-interactive approval flag and detached stdin handling are required.
  - From Codex skills: **Fable**, `claude -p --model claude-fable-5-2 --effort xhigh` with read-only tools.
  - The design names the functions changed, the owner of each piece of state, the harness rows and tests affected,
    what is deleted, and an ordered list of implementation slices each sized for one 30-minute Luna round. The
    designer decides open questions itself, citing the reference or legacy source.
  - **The designer aims for the cleanest, smallest design in the fewest rounds** that meets the acceptance list, not
    the most thorough one. Say this in the designer prompt, with the target: ideally one 30-minute round per plan
    step, and a whole step in at most two. The prompt asks it to:
    - start from the least durable state and the smallest IPC/API surface; reuse existing paths before adding any;
    - justify every element by an acceptance-list row or a contract clause, and list what it chose not to build;
    - add no new durable state, protocol message or harness unless a named row forces it;
    - give a total round count and production/test estimate, derived from comparable existing code.
  - A design that comes back needing more than two rounds for a step, or well over the step's budget, is not accepted as
    is: run an adversarial simplification review of the design (read-only, before any code) and re-cut the steps.
    Renumbering a large design into more steps does not make it smaller. (PVY fetch-and-post, Dec 6 2026: a thorough
    design came back as nine rounds, ~850 production and ~1,200 test lines, including new durable state the server
    already made unnecessary.)
  - The implementer (a Claude fork from Claude Code, Luna from Codex) implements exactly the design. Luna is fast and accurate on reference-backed ports, routes and mechanical
    work; it is not given design questions.
- **Astra escalation (binding; quota audit, Dec 7 2026).** Keep Luna xhigh/Fast (priority) for implementation. Astra
  is not the default designer, planner, review model, simplifier or fixer. Use it only when explicitly requested
  or when the normal Sol/Fable designer leaves a consequential architecture decision unresolved (e.g. conflicting
  invariants, irreversible migration or cross-component ownership); record the concrete question, stakes, what
  the normal designer tried, and why another bounded pass there would not help. A complex-looking step alone
  is not a reason to escalate. Prefer one Astra decision shared by all affected steps, not a premium design per slice.
  - **Why:** the Dec 6–7 local quota audit found 66 Astra sessions (about 63 designers), 1,934 model responses,
    median 26 responses and 2.75M raw tokens per session. The median session averaged 102K input tokens per
    response; 95.6% of Astra input was cached, but repeated large contexts still cost quota. A 13-minute design
    consumed 9.24M tokens; the largest accumulated 22.46M tokens over 165 responses. At the published Standard
    credit rates, Astra accounted for about 72% of estimated usage vs Luna's 11%, before speed multipliers.
    Astra's input/cached/output rates are 4x Sol's, and Astra Fast doubles included usage. These are estimates,
    not itemized subscription charges. See https://learn.chatgpt.com/docs/pricing for current rates.
  - **Prepare first, spend second.** Use the parent or Luna for deterministic discovery: frozen base SHA, accepted
    design/acceptance rows, relevant signatures and short source/test excerpts with file:line, existing invariants,
    candidate solutions, tradeoffs, and exactly one remaining decision. Keep the packet roughly <=8K tokens; include
    links/paths for targeted follow-up, not full repo trees, transcripts, giant diffs/test files or build logs.
    Request a fresh read-only context (no parent-history fork), targeted ranges only, answer in <=1 page plus citations.
    No code edits, general repo rediscovery, tests, polling, or second design stage. Limit each tool result to what
    is necessary (roughly <=2K tokens). Batch independent reads; retain only relevant excerpts and stop once the
    decision is justified. A designer returning incomplete evidence must state what is missing, not keep exploring.
  - **Controls:** Standard (`service_tier=default`), high reasoning by default; xhigh only for a specific justified
    difficulty or an explicit user choice. No Fast/Ultrafast for automatic Astra. One active Astra design across this
    machine, one pass per decision. Cap at 10 minutes elapsed, 20 completed model responses, or 1M aggregate
    input tokens (cached included), whichever is reached first; target a peak context <=50K input tokens.
    These are starting budgets, not targets to exhaust. A large input request or response may cross the threshold
    before a monitor sees it. Lower the cap for simpler questions. Do not extend or auto-resume when capped:
    use the best supported partial answer, delegate evidence gathering to Luna, or re-scope/arbitrate with the normal
    designer. A further Astra pass requires a newly documented decision and explicit user authorization.
  - **Claude CLI:** use `~/.claude/skills/codex-subagent/scripts/codex-task.sh --model gpt-6.2-astra
    --astra-reason "<recorded decision>" --mode read --no-fast --effort high --dir <worktree>
    --plan <packet.md> --out <answer.md> "Answer only the decision in the packet."`.
    The wrapper enforces read-only, Standard, a non-waiting shared single-flight lock and a 10-minute wall cap;
    use the supported detached handle if backgrounded. Never bypass it with raw Astra commands or resume.
    Native Codex: when Astra is explicitly available/authorized, use a fresh bounded native worker with Standard
    speed and high effort, and interrupt only that worker at the cap. If Standard or live usage cannot be confirmed,
    use the normal designer rather than automatic native Astra escalation.
    Before native launch check for other active Astra runs; the CLI lock only covers wrapper launches.
  - **Meter without spending model turns.** Use a shell timer/watcher or native usage telemetry; track the
    recorded session ID and incremental distinct `event_msg/token_count` snapshots in its own local rollout.
    Count responses and sum `info.last_token_usage.input_tokens` (not cumulative totals; skip duplicate snapshots).
    Use `~/.claude/skills/codex-subagent/scripts/astra-usage.py <session-id>` to do this locally without inference:
    it prints JSON counts, returns 3 on either budget, 4 if telemetry is unavailable, 0 otherwise. For a detached
    Astra run, start a shell watcher that samples it every 5–10 seconds and invokes `stop-run.sh <owned-prefix>`
    on exit 3; record the final counts. Get the session ID from that run's CLI header or thread.started event.
    The wall cap is enforced by the launcher, the response/token cap by this watcher (not the launcher alone).
    If available track peak input and output too. Stop only your own handle when a cap hits; if live token telemetry
    is unavailable, use the wall cap and the tool-call count as a rough proxy. Do not poll the model to watch quota.
    Log model, speed, effort, elapsed, calls, input/cached/output and outcome in the step's run record, even if capped.
  - **Shared quota and cumulative budget:** before any premium batch, check the latest known weekly usage from
    the Codex usage dashboard or recent local rate-limit snapshots; record timestamp and do not invent a live value
    from stale telemetry. At >=70% use normal designers only unless the user requests Astra; at >=85% do not
    automatically launch Astra; at quota exhaustion stop launching Codex.
    Honor an explicit model choice, but report the projected impact and seek a decision before exceeding agreed
    budgets. Across all parallel workers, design/review/fix passes and resumes count toward the same step budget;
    never reset it by naming a new round. At most 2 fix rounds and 2 implementation rounds hitting time cap before
    re-scoping, not just retrying. Use at most three independent steps in flight per plan and check other orchestrators
    before launching a batch. Read test results once using a blocking shell wait; no short model-driven poll loops.
  - **Measure the next batch and close the feedback loop.** The parent records actual usage at launch/completion
    in the existing run directory; no new model calls just to measure and no extra premium runs for benchmarking.
    One row per attempt (or per session delta for resumes), with:
    `step | phase | session/agent id | model | effort | speed | elapsed | responses | input | cached input |
    output | peak input | outcome (accepted/capped/rejected) | tests/review result | rework | landed SHA`.
    Record the explicit escalation reason and which decision Astra uniquely resolved, if any. For Codex CLI
    get counts from its local rollout via `astra-usage.py <session-id>` (the counts are valid for any Codex model;
    its exit 3 only signals the Astra-default threshold). For native/Claude workers use available session telemetry;
    record unknowns honestly. For resumed sessions take the difference from the previous recorded cumulative
    sample, never count prior turns again. Record starting and ending weekly quota with timestamps if available;
    other concurrent sessions share that quota, so a dashboard delta is not a per-project charge.
    At batch completion report landed steps, acceptance/verification results, elapsed and fix rounds per step,
    model calls and token usage by role/model, rate-weighted estimate per landed step (use current published rates
    and speed, label as estimate), and any remaining blockers. Also track Claude-side spend/time so moving work
    off Codex is not mistaken for a total efficiency gain. Compare like-for-like steps, not a tiny mechanical edit
    against an architecture redesign. Compare Astra with the Dec 7 baseline: 66 sessions, 26 median responses,
    2.75M median total tokens, 102K median mean input per response, and 72% estimated Standard-rate share.
    Prefer a lower-cost workflow only if it retains acceptance coverage, review quality and turnaround.
    If Astra routinely changes nothing or needs repeated escalation, tighten packet/scope or use the normal
    designer. If a specific difficult choice consistently reduces downstream rework, preserve that bounded use.
    Report measured improvements and any recommended tuning; do not claim savings without comparable evidence.
- **Tests prove the acceptance list, nothing more (owner, Dec 7 2026).** Test volume was the most common overrun in
  the parity run: Counts 1/4 stood at +9 production and +213 test lines four minutes into a round whose design named
  two tests (about 100 lines); the saved SSD-health work was +524 production and +883 test lines. Many such tests
  re-prove what another test already proves.
  - The design names every new or extended test and the acceptance row it proves. The implementer writes those and no
    others; a test it believes is missing goes in its report, not in the code.
  - Extend an existing test or fixture before adding one. Boundary values (below, at, above a threshold) go in one
    table-driven test, not one test per value. No new builders or helpers when an existing fixture serves.
  - Every test must fail if the behavior it names regressed. No tests of private helpers already exercised through the
    behavior, no re-asserting one fact at several layers, no tests of constructors, accessors or serde round-trips
    unless that is the behavior.
  - Designers budget tests from the rows: normally no more than the production lines, except steps that mostly delete
    code or add a crash/replay proof.
  - The reviewer's Bloat section lists tests that duplicate another test's proof or would not fail on a regression,
    with file:line; the fix round cuts them.
- **Two hard rules in every implementer prompt:** never change a test, harness, comparator, fixture or expected value to
  make a failing test pass (stop and report instead); never mock the component being changed (test against the real one;
  the parent provides databases and fixtures). Both failure modes passed tests while hiding defects and cost a review
  cycle each.
  The first rule protects tests that existed before the round and the behavior they assert. A test the implementer
  wrote in the same round is its own unfinished work: it fixes that test's own bugs (setup, teardown, a handle
  awaited twice) and continues, but never weakens what it asserts about the product to make it pass. Saying so in
  the prompt matters: without it implementers stop on their own fixture bugs and the round is lost.
- **Never review or verify a moving tree.** Start the reviewer and the parent's checks only after the implementer has
  exited, or stop it first; otherwise both must be redone.
- **Check data files mechanically before landing.** Workers' CSV and JSON writers requote rows and convert line
  endings. Before committing, check column counts, line endings and that only the intended rows changed.
- **Shared tooling is shared.** Other sessions may use the same launcher, watcher and active list. Kill only runs you
  hold a handle for (a `run-detached.sh` pidfile via `stop-run.sh`, or your own task id), never by a command-line or
  cwd pattern, bracketed or not: worker prompts and other agents' shells contain the same words. Make destructive automation
  such as a cap kill opt-in per entry.

**No fallbacks, defaults, legacy or compat paths (owner rule, Dec 6 2026).**
The owner wants each behavior implemented once, the way it is meant to work. In the Core 8/8 run the parent wrote
"a check flight with no check bundle uses the scan bundle" into the plan, presented it to the designer as an owner
decision, and the design then added more defaults (missing plan kind means scan, an old manifest format silently
gets the scan role, capture without a plan means scan, old activation rows are carried into the new schema). The
owner had asked for none of them; a round was stopped and redone.
- A missing or unknown required input is an explicit error or a visible state (rejected, not loaded, "no model",
  a fault the operator sees). It is never silently replaced by another value, role, mode or model.
- Old formats and old rows are rejected or removed, not mapped onto new semantics, unless the owner asks for a
  migration of that data.
- Only the owner's own words are owner decisions. Quote them in the plan. The parent and designers never invent a
  fallback "for robustness" and never attribute one to the owner.
- Before every design or implementing launch, grep the plan, the design answer and the prompt for "fall back",
  "fallback", "default", "otherwise", "if missing", "treat as", "legacy", "compat"; remove each or ask the owner.
- Reviewers report every fallback, default-on-missing, legacy or compat branch as Must-Fix unless the plan quotes the
  owner for it.
- Deletions and test consolidations a design asks for are done in that round. Test growth counts as bloat; do not
  defer a design's consolidation to the end-of-step review.

**Land first, review in batches** (owner, Dec 8 2026: "prioritize landing your work asap, only use review rounds for
work that warrants it ... landing your work on origin/main and then running a comprehensive review round of several
packages and then iteratively fixing those directly on main"; and "we are spending too much of our quota for codex").
- Landing gate: the step's targeted tests, the parent's fast verification against a known-failure baseline, clippy and
  fmt, plus the crash/replay sweep when persisted or restart state changed. Green: rebase on fresh `main`, land, update
  the plan's progress line in the same commit. Integration fixes (test stubs, frozen route lists) are part of landing.
- Record the failing-test baseline on clean `main` once, so known failures are not re-investigated. A step that changes
  a test on that baseline re-runs it explicitly instead of excusing it.
- Pre-landing review only when the step warrants it: new persistence, restart, teardown or concurrency state without a
  reviewed design, or a safety-critical path. Then one round; the parent arbitrates, the implementer fixes, the parent
  verifies the fixes itself. No round 2.
- Closed, reference-backed steps land on the gate alone.
- Batch review: after about 4-8 landed steps or a finished track, one read-only reviewer reads the commit range on
  `origin/main` with every step's design or acceptance list. The parent arbitrates and the findings are fixed directly
  on `main` in small commits, each through the same gate. A follow-up batch review checks only the listed items.
- Findings already in hand for an unlanded step: fix the real defects (each with a bite) and land; should-fix items,
  cuts and simplifications go to the batch review. Per-step simplification reviews only above 2x budget.
- Still not converging after one fix round means the step is mis-scoped: split or redesign it, then land.

Why (measured, Dec 7-8 2026, rig hotfix port, Sol reviewer): stateful steps took 3-5 review rounds each (Geotag 2/5 four,
Geotag 4/5 five, Focus 3/6+4/6 three plus a redesign). Every round also re-ran the full verification and crash sweep
(about 30-45 minutes) and a high-effort Sol pass. Most late-round findings were test strength, test cuts and
simplifications, which a batch review on `main` handles in one pass across several steps.

- **When Codex is unavailable** (usage limit or outage), the parent does not wait. Designs and reviews go to Claude Opus
  `Plan` agents (read-only by construction), with the same prompt files Sol would get. Save the agent's final text verbatim
  as the design or review file. Switch back to Sol when Codex returns. Seen on Dec 7, 2026: Opus designs and reviews
  kept the loop moving.
