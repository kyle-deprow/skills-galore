# Coding skills

Personal Claude Code and Codex coding skills, organized by installation destination. Each skill folder contains its instructions and any supporting files.

## Install

Clone this repository, then run from its root:

```sh
mkdir -p ~/.claude/skills ~/.codex/skills
cp -a claude/skills/. ~/.claude/skills/
cp -a codex/skills/. ~/.codex/skills/
```

These commands merge into existing skill directories and overwrite files with matching names. Review existing skills first if you have local changes. Restart Claude Code or Codex if needed for skills to be discovered.

Install both sets: several Codex skills refer to the Claude `impl-review-loop` rules and `codex-subagent` scripts. The workflows also depend on the relevant Claude Code and Codex CLIs, authentication, model availability, and any other tools described in their instructions. Model names and local environment assumptions may need updating on a new machine.

This repository contains the custom coding skills, not application-managed skills, disabled skills, or unrelated dataset skills.
