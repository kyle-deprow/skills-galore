#!/usr/bin/env bash
# Stop exactly one run started by run-detached.sh: its recorded session, nothing else.
# usage: stop-run.sh <run-prefix>
# Kills by numeric session id after checking the leader's start time (guards against PID reuse).
# Never falls back to matching command-line text or working directory.
set -uo pipefail
pre=${1:?usage: stop-run.sh <run-prefix>}
pidfile="$pre.pid"
if [[ ! -s $pidfile ]]; then
  echo "no pidfile for $pre: the run finished, or was not started by run-detached.sh — nothing killed"
  exit 0
fi
read -r sid start dir < "$pidfile"
now=$(sed "s/.*) //" /proc/"$sid"/stat 2>/dev/null | cut -d" " -f20)
if [[ -z $now || $now != "$start" ]]; then
  echo "session $sid is gone or its PID was reused — nothing killed; removing stale $pidfile"
  rm -f "$pidfile"; exit 0
fi
# Owned = in the session, or descended from it (sandboxed children may setsid away).
# Collected before signalling, because killed parents re-parent their children to init.
owned() {
  local -a todo=($(pgrep -s "$sid")) out=(); local p c
  while ((${#todo[@]})); do
    p=${todo[0]}; todo=("${todo[@]:1}"); out+=("$p")
    for c in $(pgrep -P "$p"); do [[ " ${out[*]} ${todo[*]} " == *" $c "* ]] || todo+=("$c"); done
  done
  echo "${out[@]}"
}
pids=($(owned))
echo "stopping $pre: session $sid in $dir"
ps -o pid=,sid=,etime=,comm= -p "$(IFS=,; echo "${pids[*]}")" | sed 's/^/  /'
alive() { local p; for p in "${pids[@]}"; do kill -0 "$p" 2>/dev/null && return 0; done; return 1; }
kill -TERM "${pids[@]}" 2>/dev/null
for _ in $(seq 20); do alive || break; sleep 0.5; done
if alive; then echo "still running after 10 s; sending KILL"; kill -KILL "${pids[@]}" 2>/dev/null; sleep 1; fi
if alive; then echo "WARNING: owned processes remain: ${pids[*]}"; exit 1; fi
# Containers belong to the docker daemon, not this session: stop the ones the run labelled
# (`docker run --label claude.run=<prefix> ...`).
if command -v docker >/dev/null; then
  for c in $(docker ps -q --filter "label=claude.run=$pre"); do echo "stopping container $c (label claude.run=$pre)"; docker stop "$c" >/dev/null; done
fi
rm -f "$pidfile"
echo "stopped; check $pre.log and the worktree diff before resuming"
