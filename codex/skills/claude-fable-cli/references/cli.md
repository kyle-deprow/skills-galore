# Claude Code CLI execution for the Fable coordinator or broker

These are transport mechanics, not repository policy or permission to deploy.

## Preflight

- Inspect `command -v claude`, `claude --version`, and installed `claude --help`.
  Confirm the selected model and isolation flags are supported; do not silently
  downgrade the model or disable isolation after a failure.
- Check `claude auth status --json`, exposing only logged-in status, authentication
  method, and provider. Do not print credentials or copy auth into worktrees.
- Inspect Git status in the scoped worktrees and preserve unrelated work.
- For a new installation/model, run a small no-tool smoke before repository access.
  Reuse verified installation facts until the installation changes.

## Bounded foreground invocation

Create the prompt with the available patch tool. Pass it on stdin; do not expand
prompt contents into shell arguments. Use the product's managed execution tool,
an explicit wall-clock bound, and a private task log directory.

Example read-only coordinator invocation (adjust paths and limits to the task):

```bash
timeout --signal=TERM --kill-after=5s 240s \
  claude -p --model claude-fable-5-1 --effort high \
  --safe-mode --restricted --disable-slash-commands \
  --strict-mcp-config --mcp-config '{"mcpServers":{}}' \
  --tools 'Read,Glob,Grep' --allowedTools 'Read,Glob,Grep' \
  --permission-mode dontAsk --permission-prompts none \
  --max-turns 16 --max-budget-usd 6 \
  --output-format stream-json --verbose \
  < /absolute/task/brief.md \
  > /absolute/task/events.ndjson 2> /absolute/task/stderr.log
```

Example limits are not user-approved spending ceilings. A turn or dollar limit
does not replace a wall-clock bound, and a final request can overshoot a dollar
threshold. Reported costs may be list-price accounting for subscription usage.

Safe mode skips automatic CLAUDE.md/skills/hooks customization: the brief must
explicitly require applicable repository instructions. Empty strict MCP config
prevents inherited integrations. `--tools` controls available built-ins;
`--allowedTools` alone does not remove tools. Safe/restricted mode is not an OS
sandbox; shell tools can execute code.

For authorized direct file implementation, expose only necessary file tools.
Prefer a native broker for command execution. Do not enable unrestricted shell,
permission bypasses, or Agent/Task tools merely to resolve a denial. Native
Codex workers use the available native delegation interface—not shell
`codex exec`, `codex resume`, or `codex review` substitutes.

Use `--add-dir` only for exact additional directories already in scope. It does
not grant operational authority. Do not use `--bare` with OAuth/subscription auth
unless installed behavior has been checked: it may skip that authentication.

## Monitor and validate

Poll the recorded managed process; keep raw output out of top-level context.
Validate:

- init session UUID, model, tools, MCP servers, and permission mode;
- actual assistant message model, not only advertised defaults/modelUsage;
- terminal result subtype, error flag, permission denials, usage, and process exit;
- the assigned review/test evidence before accepting the phase.

Auxiliary usage accounting is not automatically a model fallback. Missing final
results, timeouts, errors, or blocked permissions are not PASS. A zero exit code
alone does not prove task completion. Do not repeatedly retry an unchanged failure.

Resume with `--resume EXACT_UUID` from the original working directory, repeating
model, effort, isolation, tools, and bounds. Never use ambiguous `--continue` on
a shared machine or run concurrent invocations of the same session. A new session
must receive a verified checkpoint rather than silently losing unfinished work.

For background operation, first inspect installed background command help and
use its supported monitoring/cancellation mechanism. Print mode and `--bg` are
different workflows. Stop only the recorded task/process; never use broad kills,
global daemon stops, project purges, or session deletion as routine cleanup.

Official references: [CLI](https://code.claude.com/docs/en/cli-reference),
[headless operation](https://code.claude.com/docs/en/headless).
