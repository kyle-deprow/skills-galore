#!/usr/bin/env bash
# Launch a narrow-scope Codex CLI worker (Luna by default).
# See ~/.claude/skills/codex-subagent/SKILL.md for scoping guidance.
set -euo pipefail

MODEL="gpt-6-luna"
EFFORT=""   # resolved after model selection
DIR="$PWD"
SANDBOX="read-only"
OUT=""
PLAN=""
SCHEMA=""
FAST=""   # default: on for Luna, off otherwise (resolved after arg parsing)
ASTRA_REASON=""
JSON=0
SEARCH=0
NETWORK=0
EXTRA=()

usage() {
  cat <<'EOF'
Usage: codex-task.sh [options] "<task prompt>"

Options:
  --dir <path>       Working root (default: cwd)
  --mode <m>         read | write | full   (read-only | workspace-write | danger-full-access)
                     default: read
  --effort <e>       none|minimal|low|medium|high|xhigh|max   (default: xhigh; Astra: high)
  --model <m>        Model id (default: gpt-6-luna)
  --fast             Use the "Fast" service tier (service_tier=priority, ~1.5x speed,
                     higher usage). DEFAULT for gpt-6-luna; off for other models.
  --no-fast          Force Standard (opt out of Luna's fast default).
  --astra-reason <r>  Required for Astra: one unresolved decision and why escalation is warranted.
                     Astra is read-only, Standard, single-flight and capped at 10 minutes.
  --out <file>       Write the final message here (recommended)
  --plan <file>      Pipe this file to stdin; it is appended to the prompt
  --schema <file>    JSON Schema constraining the final message
  --json             Emit the JSONL event stream on stdout
  --search           Enable live web search
  --network          Allow network access in workspace-write mode (needed for local
                     databases, test servers, localhost sockets)
  --add-dir <path>   Extra writable directory (repeatable)
  -h, --help         This text

Everything after the options is the task prompt.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)     DIR="$2"; shift 2 ;;
    --mode)
      case "$2" in
        read)  SANDBOX="read-only" ;;
        write) SANDBOX="workspace-write" ;;
        full)  SANDBOX="danger-full-access" ;;
        *) echo "unknown --mode: $2 (read|write|full)" >&2; exit 2 ;;
      esac
      shift 2 ;;
    --effort)  EFFORT="$2"; shift 2 ;;
    --model)   MODEL="$2"; shift 2 ;;
    --astra-reason) ASTRA_REASON="$2"; shift 2 ;;
    --fast)    FAST=1; shift ;;
    --no-fast) FAST=0; shift ;;
    --out)     OUT="$2"; shift 2 ;;
    --plan)    PLAN="$2"; shift 2 ;;
    --schema)  SCHEMA="$2"; shift 2 ;;
    --json)    JSON=1; shift ;;
    --search)  SEARCH=1; shift ;;
    --network) NETWORK=1; shift ;;
    --add-dir) EXTRA+=(--add-dir "$2"); shift 2 ;;
    -h|--help) usage; exit 0 ;;
    --) shift; break ;;
    -*) echo "unknown option: $1" >&2; usage >&2; exit 2 ;;
    *) break ;;
  esac
done

if [[ $# -lt 1 ]]; then
  echo "error: no task prompt given" >&2
  usage >&2
  exit 2
fi
PROMPT="$*"

DIR="$(cd "$DIR" && pwd)"

# Astra is a bounded escalation, not a routine worker.
ASTRA=0
case "$MODEL" in
  *-astra|*-astra-*) ASTRA=1 ;;
esac
if [[ $ASTRA -eq 1 ]]; then
  [[ -n "${ASTRA_REASON//[[:space:]]/}" ]] || {
    echo "PREFLIGHT: Astra requires --astra-reason (a named unresolved decision); use Sol for routine design." >&2
    exit 64
  }
  [[ "$SANDBOX" == "read-only" && "$FAST" != 1 ]] || {
    echo "PREFLIGHT: automated Astra escalation must be read-only and Standard (no --fast)." >&2
    exit 64
  }
  FAST=0
  EFFORT="${EFFORT:-high}"
else
  [[ -z "$ASTRA_REASON" ]] || { echo "PREFLIGHT: --astra-reason requires an Astra model" >&2; exit 64; }
  EFFORT="${EFFORT:-xhigh}"
fi

# Luna remains Fast by default. Other models opt in with --fast.
if [[ -z "$FAST" ]]; then
  case "$MODEL" in
    *-luna*) FAST=1 ;;
    *)             FAST=0 ;;
  esac
fi

ARGS=(exec -m "$MODEL" -c "model_reasoning_effort=$EFFORT" -C "$DIR" -s "$SANDBOX"
      --skip-git-repo-check)
if [[ $FAST -eq 1 ]]; then
  ARGS+=(-c 'service_tier="priority"')
else
  ARGS+=(-c 'service_tier="default"')
fi
[[ $JSON   -eq 1 ]] && ARGS+=(--json)
[[ $NETWORK -eq 1 ]] && ARGS+=(-c 'sandbox_workspace_write.network_access=true')
# --search is a top-level codex flag: it must come before the exec subcommand.
[[ $SEARCH -eq 1 ]] && ARGS=(--search "${ARGS[@]}")
[[ -n "$OUT"    ]] && ARGS+=(-o "$OUT")
[[ -n "$SCHEMA" ]] && ARGS+=(--output-schema "$SCHEMA")
[[ ${#EXTRA[@]} -gt 0 ]] && ARGS+=("${EXTRA[@]}")
ARGS+=("$PROMPT")

RUN=(codex)
if [[ $ASTRA -eq 1 ]]; then
  LOCK_DIR="$HOME/.cache/codex-subagent"
  mkdir -p "$LOCK_DIR"
  echo "Astra escalation: $ASTRA_REASON (Standard, $EFFORT, 10-minute wall cap)" >&2
  # Non-waiting lock shares the budget across all wrapper launches on this account.
  # Exit 75 means another Astra pass is in flight; 124 is the wall cap. Do not retry automatically.
  RUN=(flock -n -E 75 "$LOCK_DIR/astra.lock" timeout --signal=TERM --kill-after=10s 10m codex)
fi

if [[ -n "$PLAN" ]]; then
  "${RUN[@]}" "${ARGS[@]}" < "$PLAN"
else
  "${RUN[@]}" "${ARGS[@]}" < /dev/null
fi
