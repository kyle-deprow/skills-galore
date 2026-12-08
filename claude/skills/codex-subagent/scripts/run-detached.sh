#!/usr/bin/env bash
# Launch a long command detached, in its own session, and record how to stop exactly it.
# usage: run-detached.sh [--stdin <file>] <run-prefix> <dir> <command> [args...]
#   the command's stdin is /dev/null unless --stdin names a file (e.g. a prompt for `codex exec ... -`);
#   redirecting run-detached.sh's own stdin does NOT reach the command.
#   writes <run-prefix>.pid  ("<session-id> <start-time-ticks> <dir>"), removed when the run ends
#   writes <run-prefix>.log  (stdout+stderr, ends with CODEX_EXIT:<rc>)
# Stop it with stop-run.sh <run-prefix>. Never stop it by matching command-line text.
set -euo pipefail
[[ $# -ge 3 ]] || { echo "usage: $0 <run-prefix> <dir> <command> [args...]" >&2; exit 2; }
in=/dev/null
if [[ $1 == --stdin ]]; then in=$(readlink -f "$2"); [[ -s $in ]] || { echo "PREFLIGHT: missing or empty stdin file $2" >&2; exit 90; }; shift 2; fi
[[ $# -ge 3 ]] || { echo "usage: $0 [--stdin <file>] <run-prefix> <dir> <command> [args...]" >&2; exit 2; }
pre=$1; dir=$2; shift 2
cd "$dir"
setsid bash -c '
  pre=$1; in=$2; shift 2
  start=$(sed "s/.*) //" /proc/$$/stat | cut -d" " -f20)
  echo "$$ $start $PWD" > "$pre.pid"
  "$@" < "$in" > "$pre.log" 2>&1
  rc=$?
  echo "CODEX_EXIT:$rc" >> "$pre.log"
  rm -f "$pre.pid"
' run-detached "$pre" "$in" "$@" > /dev/null 2>&1 &
disown
for _ in $(seq 50); do [[ -s "$pre.pid" ]] || grep -q '^CODEX_EXIT:' "$pre.log" 2>/dev/null && break; sleep 0.1; done
if [[ -s "$pre.pid" ]]; then echo "started $pre (session $(cut -d' ' -f1 "$pre.pid"))"
elif grep -q '^CODEX_EXIT:' "$pre.log" 2>/dev/null; then echo "started and already finished: $pre ($(grep '^CODEX_EXIT:' "$pre.log" | tail -1))"
else echo "failed to start $pre" >&2; exit 1; fi
