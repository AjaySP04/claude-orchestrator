# Claude Orchestrator

Give Claude Code a ticket. A small team of AI agents works on it in front of you and hands you a pull request to test and merge.

```
/orchestrate "Refund button shows the wrong total for split bills"
```

> **Early, version 0.2.** Its author uses it on real work, but it is new and has rough edges. Read every pull request before you merge it.

## What happens

1. **A team lead looks at the code** and lists what it doesn't know.
2. **You answer those questions**, all in one go.
3. **The lead writes a plan.** You approve it before any code is written.
4. **The lead builds it, ticket by ticket**, bringing in developers only for large, separable pieces; then QA and a reviewer check the finished change once. Each agent has its own terminal pane in [cmux](https://cmux.com), so you can watch or type to any of them.
5. **You get one draft pull request**, a report and steps to test it. You decide whether to merge.

If several services need changes, each gets its own lead, and they work at the same time.

## What it can and can't do

**It does:**
- Work in separate git worktrees, so your own checkout isn't touched.
- Run your repo's own lint and test commands, and record the results.
- Stop retrying when the same test fails twice, and ask you instead.
- Keep the team small and measure every token it spends against a budget you set.

**Be aware:**
- **The guard is a safety net, not a sandbox.** A hook checks each command before it runs and blocks risky ones (force push, `git reset`, `sudo`, writing into your repos, merging into your main branch). It works by reading the command text. A script that hides a blocked command can get past it. Keep Claude Code's permission prompts on, protect your main branch on GitHub, and don't run it on a machine where a mistake would be costly.
- **Most of the process is instructions to the AI.** Things like "ask before building" or "stay within the token budget" are rules the agents are told to follow. They usually do, but nothing forces them to. The parts enforced by code are the guard, the test gates and the final readiness check.
- **Token budgets are measured, not enforced.** `factory spend` reads real usage from Claude Code's transcripts and the orchestrator is alerted at 80% and 100%, but nothing stops an agent mid-turn.
- **It costs tokens.** Budgets default to 0.3M for a small task, 0.6M for a medium one and 1M for a large one, across all agents.
- **It needs cmux and macOS or Linux.** Claude Code's agent teams feature is still experimental.

## Install

You need: Claude Code, [cmux](https://cmux.com), git, the [GitHub CLI](https://cli.github.com) (signed in), jq, perl and python3. Docker is optional.

**As a Claude Code plugin:**

```
/plugin marketplace add AjaySP04/claude-orchestrator
/plugin install claude-orchestrator@claude-orchestrator
```

**Or from a clone:**

```bash
git clone https://github.com/AjaySP04/claude-orchestrator
cd claude-orchestrator && ./install.sh
```

**Then tell it where your repos are:**

```bash
factory init --scan ~/code    # finds your repos and guesses their test commands
factory doctor                # checks everything is ready
```

Check the `.team.conf` file it writes in each repo; the guessed commands may need fixing.

## Use

Open cmux, start `claude`, and type:

```
/orchestrate owner/repo#123      # a GitHub issue
/orchestrate "describe the task"  # or plain text
/orchestrate                      # continue an unfinished run
```

## Learn more

- [Handbook](docs/index.html): the full flow, config, commands and troubleshooting.
- [CONTRIBUTING.md](CONTRIBUTING.md): how to help and how releases work.
- [SECURITY.md](SECURITY.md): the guard's limits and how to report a way around it.

## License

[MIT](LICENSE)
