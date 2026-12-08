#!/usr/bin/env python3
"""Read one Codex rollout locally; exit 3 on the Astra response/input budget.

No API calls. Use from a shell watcher with an owned run handle; this script
never signals a process. Exit 4 means telemetry is not yet available.
"""
import argparse
import json
import os
from pathlib import Path
import uuid


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("session_id", type=uuid.UUID)
    parser.add_argument("--max-calls", type=int, default=20)
    parser.add_argument("--max-input", type=int, default=1_000_000)
    args = parser.parse_args()
    if args.max_calls <= 0 or args.max_input <= 0:
        parser.error("budgets must be positive")
    root = Path(os.environ.get("CODEX_HOME", str(Path.home() / ".codex"))) / "sessions"
    files = list(root.glob(f"*/*/*/rollout-*-{args.session_id}.jsonl"))
    if len(files) != 1:
        print(json.dumps({"status": "telemetry_unavailable", "matches": len(files)}))
        return 4
    stats = dict(status="ok", responses=0, input_tokens=0, cached_input_tokens=0,
                 output_tokens=0, peak_input_tokens=0)
    previous = None
    with files[0].open("rb") as stream:
        for line in stream:
            if b'"token_count"' not in line:
                continue
            try:
                event = json.loads(line)
                payload = event.get("payload") or {}
                if event.get("type") != "event_msg" or payload.get("type") != "token_count":
                    continue
                info = payload.get("info") or {}
                total = info.get("total_token_usage")
                last = info.get("last_token_usage")
                if total is None or last is None or total == previous:
                    continue
                previous = total
                stats["responses"] += 1
                for field in ("input_tokens", "cached_input_tokens", "output_tokens"):
                    stats[field] += last.get(field, 0)
                stats["peak_input_tokens"] = max(stats["peak_input_tokens"], last.get("input_tokens", 0))
            except (ValueError, TypeError, AttributeError):
                # Ignore a partially written final line; the next sample sees it.
                continue
    if not stats["responses"]:
        stats["status"] = "telemetry_unavailable"
        print(json.dumps(stats))
        return 4
    if stats["responses"] >= args.max_calls or stats["input_tokens"] >= args.max_input:
        stats["status"] = "budget_reached"
    print(json.dumps(stats))
    return 3 if stats["status"] == "budget_reached" else 0


if __name__ == "__main__":
    raise SystemExit(main())
