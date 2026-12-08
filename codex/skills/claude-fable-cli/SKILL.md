---
name: claude-fable-cli
description: Hand requirements, product specs, and implementation plans to Claude Code Fable for execution and multi-agent coordination. Use when the user requests Fable delegation or orchestration, with Codex providing occasional high-level oversight rather than managing every implementation detail. Does not change the application's agent runtime.
---

# Fable requirements and plan handoff

Use this global, repository-independent workflow to transfer detailed execution
to Claude Fable. Default model: `claude-fable-5-1`, high effort; preserve any
explicit user-selected worker/reviewer models. Never silently substitute models.

## Division of responsibility

- **Fable owns execution:** inspect the relevant code/specs, sequence phases,
  prepare bounded assignments, coordinate implementation/review/verification,
  resolve routine findings, and maintain the execution checkpoint.
- **Codex provides occasional high-level oversight:** confirm progress and scope,
  resolve significant tradeoffs or escalations, communicate milestones, and
  assess final completion from evidence. Do not independently reread every diff,
  rerun every test, rewrite every brief, or adjudicate every review nit.
- **Workers own their assigned slices:** code, review, or run verification using
  the user's selected agents. Keep independent review/verification where required.

For a simple task, Fable can execute one bounded assignment directly. For a
multi-agent task, use the requested loop. If Fable cannot call native Codex
subagents, delegate a **thin native broker** to dispatch them, invoke the CLI,
collect results, and monitor progress. Fable makes phase decisions; the broker
handles mechanics. Do not create a second reasoning-heavy orchestrator or add
an application integration just to bridge this tool boundary.

Verify a native broker's delegation access before handing it the loop: require
a direct collaboration-tool call and one bounded child task with a returned
result. In environments with `functions.exec`, collaboration tools are direct
calls, not entries in `tools` or `ALL_TOOLS`; absence there proves nothing.
Keep Claude CLI tools separate from the native broker's tools. If direct tools
are genuinely missing, try a fresh broker and report the observed limitation.
Do not silently stall: the top-level agent may relay Fable's prepared assignments
mechanically, without taking back detailed planning or review decisions.
When the top-level agent is the required relay, keep its turn active and use
the native wait mechanism to receive results and dispatch the next phase.
Completion-message delivery is not proof that an ended turn will restart.
Do not promise unattended continuation unless an actual supported wake mechanism
has been verified; if the turn must end, state that coordination will pause.

## Hand off once

Give Fable a concise brief referencing the existing authoritative artifacts.
Do not duplicate large specs into the top-level context or invent missing policy.

Include:

1. **Outcome:** what the user wants and observable completion criteria.
2. **Inputs:** exact requirements, product/technical specs, plan, and relevant
   repository-instruction paths; identify approved requirements versus proposals.
3. **Scope:** owned repositories/worktrees, protected changes/data, allowed
   mutations, and operations requiring escalation. A plan is not blanket authority.
4. **Execution loop:** selected models/roles, phase dependencies, review criteria,
   verification requirements, and any explicit time/spending limits.
5. **Current checkpoint:** accepted work, active assignments, known failures,
   unresolved choices, and evidence locations. Preserve work already in flight.
6. **Reporting:** carry routine work forward; return short milestone updates and
   explicit questions/concerns rather than requesting approval for each step.

Require Fable and workers to read applicable repository instructions themselves.
When delegating coding loops that use Codex workers, give the coordinator the shared
[delegation rules](../../../.claude/skills/impl-review-loop/references/delegation-rules.md)
(at `~/.claude/skills/impl-review-loop/references/delegation-rules.md`), especially
Astra escalation, compact design packets, single-flight and cumulative quota caps.
Keep Luna Fast; do not authorize routine Astra design or review stages. Require the
coordinator to record per-phase usage and compare quota per landed step, quality,
and cycle time at batch completion using the shared measurement rule.
State: "You are not alone; preserve changes made by others." Allocate disjoint
write ownership; do not review or verify a slice while another agent mutates it.

## Carry the loop forward

Fable dispatches a bounded phase, obtains the assigned review and verification,
then accepts it, requests a concrete correction, or advances the plan. The broker
executes these decisions without routine top-level reapproval. Keep source
acceptance, deployment readiness, and actual runtime verification distinct.

Top-level Codex normally reads only a compact report:

`phase | status | accepted evidence | next action | questions/concerns`

Keep full diffs, logs, transcripts, and detailed reasoning in referenced artifacts.
Use occasional spot checks, and inspect deeply only for stalls, contradictory
evidence, material scope/architecture changes, destructive operations, missing
authority, or final acceptance. Delegation reduces duplicated work, not rigor.

Missing prerequisites or unknown external state must remain explicit. Never
fabricate approval, model execution, test results, or completion. Pause only the
affected work when a decision is needed; continue safe, independent in-scope work.

## CLI execution and continuation

The agent actually launching Fable must read [references/cli.md](references/cli.md)
before its first invocation. The top-level agent need not reload these mechanics
when an already-briefed broker owns them.

Record exact session UUIDs and process handles. Resume the intended session only
after its prior process exits. If context becomes bloated or repeatedly exhausts
limits, have the coordinator write a compact verified checkpoint and explicitly
transfer it to a fresh Fable session, recording both UUIDs and unresolved gates.
Do not repeatedly pull the entire coordinator history into Codex's context.

At handoff/completion, report the result, verification, remaining limitations, and
any decisions needed. Do not leave an unmonitored process and imply ongoing work
will continue without a supported monitoring mechanism.
