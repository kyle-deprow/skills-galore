#!/usr/bin/env bash
# Hard time cap for one run started by run-detached.sh (binding 30-minute rule; enforced by tooling, not judgment).
# usage: cap-run.sh <run-prefix> <worktree> [minutes=30]
# Launch it detached next to the run:  run-detached.sh <prefix>.cap <worktree> cap-run.sh <prefix> <worktree> 30
# If the run finishes first, exits quietly. At the cap: stops the run with stop-run.sh, checkpoints the
# worktree (tracked + untracked, via a temporary index so the real index is untouched) as
# refs/caps/<run-name>, and appends "CODEX_EXIT:CAP checkpoint=<ref>" to <prefix>.log.
set -uo pipefail
pre=${1:?usage: cap-run.sh <run-prefix> <worktree> [minutes]}; wt=${2:?worktree}; min=${3:-30}
here=$(dirname "$(readlink -f "$0")"); name=$(basename "$pre")
deadline=$(( $(date +%s) + min * 60 ))
while [ "$(date +%s)" -lt "$deadline" ]; do
  # Completion comes from the pidfile (removed by run-detached.sh when the run ends), never from log text.
  if [ ! -s "$pre.pid" ]; then
    tail -n 1 "$pre.log" 2>/dev/null | grep -q '^CODEX_EXIT:' || echo "CODEX_EXIT:GONE (no exit marker; process gone)" >> "$pre.log"
    exit 0
  fi
  sleep 15
done
"$here/stop-run.sh" "$pre"
cd "$wt" || exit 1
idx=$(mktemp); cp "$(git rev-parse --git-path index)" "$idx"
GIT_INDEX_FILE=$idx git add -A && tree=$(GIT_INDEX_FILE=$idx git write-tree)
rm -f "$idx"
ref=refs/caps/$name
sha=$(git commit-tree "$tree" -p HEAD -m "$name stopped at its ${min}-minute cap") && git update-ref "$ref" "$sha"
echo "CODEX_EXIT:CAP checkpoint=$ref ($(git rev-parse --short "$ref"))" >> "$pre.log"
