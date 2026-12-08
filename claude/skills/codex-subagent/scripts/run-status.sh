#!/usr/bin/env bash
# Status of runs started by run-detached.sh, from the pidfile (never from log text: workers print logs and files that
# contain the same marker words). usage: run-status.sh <prefix>...  ->  "<name> running|done:<rc>|gone" per prefix
# done = pidfile removed by the wrapper and the log's LAST line is the wrapper's CODEX_EXIT marker; gone = pidfile
# missing without that marker (killed). Also: a pidfile whose session leader is gone or reused counts as gone.
for pre in "$@"; do
  name=$(basename "$pre")
  if [[ -s $pre.pid ]]; then
    read -r sid start _ < "$pre.pid"
    now=$(sed "s/.*) //" /proc/"$sid"/stat 2>/dev/null | cut -d" " -f20)
    [[ -n $now && $now == "$start" ]] && { echo "$name running"; continue; }
    echo "$name gone"; continue
  fi
  last=$(tail -n 1 "$pre.log" 2>/dev/null)
  if [[ $last =~ ^CODEX_EXIT:(.*)$ ]]; then echo "$name done:${BASH_REMATCH[1]}"; else echo "$name gone"; fi
done
