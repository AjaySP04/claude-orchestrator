# Security

Claude Orchestrator runs AI agents that can execute shell commands on your machine.

## What the guard is

`hooks/guard.sh` is a Claude Code `PreToolUse` hook. Before an agent runs a command or edits a file, the hook reads the command text and blocks patterns it recognises: force pushes, pushes outside `factory/*`, `git reset`/`stash`/`rebase`, `sudo`, writes into your repos, merges, migrations against your shared database, and similar.

## What the guard is not

It is not a sandbox. It only sees the text of each command, so it can be bypassed. For example, an agent can write a blocked command into a script inside its run folder and run `bash script.sh`. It catches honest mistakes; it does not stop an agent set on getting around it.

## How to stay safe

- Keep Claude Code's permission prompts on. Don't rely on the guard alone.
- Protect your main branches on GitHub (required reviews, no force push).
- Review every pull request before merging.
- Use it on a machine and repos where a mistake can be undone.

## Reporting

If you find a way around the guard, open a private security advisory on GitHub instead of a public issue. Include the command or tool call and your `factory version`.
