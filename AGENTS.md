# Rules for AI coding agents

Copy this file into your repo as `AGENTS.md` (Codex and most agents) and/or `CLAUDE.md` (Claude Code).
Edit the commands in brackets to match your project.

## The repo is the only truth
- Every change goes into a commit. Never fix something by hand on a test or production machine.
- If you did change a machine by hand (installed a package, edited a config, created a file), put the same change into the repo (packages list, install script, config) before you report the task as done, and list what you did by hand in your report.
- Every new dependency goes into the declared list (`[example/packages.txt]`, requirements, package.json). If it is not declared, it does not exist.

## Done means the clean room is green
- Before you say "done", run `[./clean-room.sh . HEAD~1]` and include its last lines in your report.
- Red is not done. Do not weaken, skip or delete a check to make it pass; fix the cause or report it.

## Secrets
- Never commit API keys, SSH keys, tokens, passwords or `.env` files. Read them from environment variables.
- If a secret was committed, stop and tell a human: it must be rotated. Deleting it in a new commit is not enough, because it stays in the history.

## Keep changes reviewable
- One fix per commit, with a message that says what changed and why.
- Do not touch files unrelated to the task.
- Do not run commands against production systems unless the human asked for that exact command.
