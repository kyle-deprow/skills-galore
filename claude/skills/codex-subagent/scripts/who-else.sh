#!/usr/bin/env bash
# List every process working inside <dir>, marking the ones from runs you recorded.
# usage: who-else.sh <dir> [run-dir-with-pidfiles]
# Anything not marked "mine" may be another agent (another Claude/Codex session, a sibling
# worker, the user's shell): do not launch into, kill, or clean that worktree; tell the user.
set -uo pipefail
dir=$(realpath "${1:?usage: who-else.sh <dir> [run-dir]}")
rundir=${2:-}
declare -A mine=()
if [[ -n $rundir ]]; then
  for f in "$rundir"/*.pid; do [[ -s $f ]] && mine[$(cut -d' ' -f1 "$f")]=$(basename "$f" .pid); done
fi
self_sid=$(ps -o sid= -p $$ | tr -d ' ')
found=0
for p in /proc/[0-9]*; do
  pid=${p#/proc/}
  cwd=$(readlink "$p/cwd" 2>/dev/null) || continue
  [[ $cwd == "$dir" || $cwd == "$dir"/* ]] || continue
  sid=$(ps -o sid= -p "$pid" 2>/dev/null | tr -d ' ') || continue
  [[ $sid == "$self_sid" ]] && continue
  # A sandboxed child may start its own session: walk the parent chain to a recorded session.
  tag=UNKNOWN; q=$pid
  while [[ -n $q && $q != 0 && $q != 1 ]]; do
    qs=$(ps -o sid= -p "$q" 2>/dev/null | tr -d ' ')
    [[ -n $qs && -n ${mine[$qs]:-} ]] && { tag=${mine[$qs]}; break; }
    q=$(ps -o ppid= -p "$q" 2>/dev/null | tr -d ' ')
  done
  printf '%-8s sid=%-8s %-10s %s  [%s]\n' "$pid" "$sid" "$(ps -o etime= -p "$pid" | tr -d ' ')" "$(ps -o comm= -p "$pid")" "$tag"
  found=1
done
[[ $found -eq 0 ]] && echo "no other processes in $dir"
exit 0
