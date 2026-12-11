# Changelog

## Unreleased
Leaner runs: fewer agents, one review, measured tokens.
- **Review once, at the end.** Per ticket, the recorded quick gate is the check; QA, the standards review and the lead's behaviour review run once, in parallel, on the integrated diff, with at most two fix rounds and only the objecting reviewer re-checking. The orchestrator no longer re-runs the full gate that `factory check` already requires on `HEAD`.
- **The lead builds.** It writes the tickets it holds the context for and spawns a developer only for large, separable work; tickets land on the epic branch one after another, and ticket PRs are used only for tickets built in parallel. QA 2 only for L/XL with a risk flag.
- **Measured spend.** `factory spend <run>` reads every session's usage (lead, teammates, sub-agents, worktree sessions) from Claude Code's transcripts, each message once, cache reads at a tenth. `factory start --budget` / `factory budget <run> <tokens>` set the run's budget; `factory status` shows spend; `factory wait` emits `BUDGET` at 80% and 100%. New default budgets cover the whole run: S 0.3M, M 0.6M, L 1M, XL 1M per service.
- **Effort, not boosters.** `factory lead --effort` and `LEAD_EFFORT` set the lead's effort level. Prompts and the skill are about 30% shorter, with no capitalised MUST/NEVER/ALWAYS; they give goals, reasons and completion criteria instead of fixed steps.
- The orchestrator asks all open questions in one message (a dependent question waits for a second round) instead of one per turn. S and M runs keep their tickets in `plan.md` instead of separate issues.

## 0.2.0 — 2026-12-09
First open-source release.
- Packaged as a Claude Code plugin (`.claude-plugin/`); `install.sh --cli-only` sets up the `factory` command for plugin installs, and `/orchestrate` does it on first use. `scripts/bump-version.sh`, CI tests and a tag-driven release workflow.
- Parallel service leads: when several services change, the orchestrator starts one lead per service in the same turn, grills the user once on the merged questions, fixes `contract.md`, then every service builds in parallel against it. Teammate panes are shared across leads (8 in all).
- Parallel waves and token budgets: each lead gets a budget by size, plans `waves:` of work that can run at the same time, parallelises only subtasks big enough to repay the extra context, stops teammates past 1.5× their estimate, and reports estimated vs actual use per teammate.
- Spec/ticket and interviewing skills are optional: the flow uses them when installed and falls back to the lead writing the spec and tickets.
- New flow. The user talks only to the orchestrator. The lead (fable) runs discovery and reports every open question; the orchestrator grills the user one question at a time; the lead writes spec and tickets; the user signs off; then build.
- Per ticket: opus developer(s) → QA + standards review (sonnet) in parallel → fresh developer fixes → the lead's own behaviour review → fresh developer fixes → QA again → ticket PR (draft) into the epic branch, which the orchestrator readies and `factory/<slug>`. The orchestrator squash-merges ticket PRs into the epic branch only and checks that every file landed. The ONE epic PR is the lead's deliverable; the user merges it into development, and every development/main merge stays manual.
- Models: orchestrator and lead fable (the lead does discovery, spec, tickets, behaviour review and final checks); developers opus; QA opus (a second QA on sonnet for size L/XL); standards review sonnet; every other check, run and chore haiku. Team size from the plan's `size:` line; at most 4 teammate panes.
- The lead writes every run document (brief, discovery, contract, spec, tickets, plan, report = hand-off); the orchestrator decides and relays. `factory lead --task "…"` hands it the task; `brief.md`/`contract.md` are no longer required up front.
- The lead sets the team itself from a work estimate and a blast-radius analysis in discovery (`size:` + `team:` lines in the plan).
- `factory lead <id> --resume`: restarts a lead without discovery; it continues from `brief.md`, `discovery.md` and the plan's status lines, never rewriting the brief. `--task` adds resume notes. `--dry-run` now also prints the start line.
- Context rules: teammates get only their plan section and the diff; handoff files ≤40 lines; a fresh developer per fix round; the orchestrator `/clear`s an idle lead and resumes it from `plan.md`, and never types over text the owner left in a pane.

### Earlier in 0.2.0 (2026-11-30)
- One team per changed service: `factory lead <id> --repo <alias>` starts a lead scoped to one service, with its own plan, inbox prefix, report and `factory check <id> <alias>`. It needs the orchestrator-owned `contract.md`. `/orchestrate` starts one lead per changed service.
- Idle panes left running `cat` are closed: `factory wait` sweeps them after 60 s unchanged; `factory sweep <id>` does it on demand; `factory clean` force-closes panes.
- `DB_URL_SCHEME` in `.team.conf` (e.g. `postgresql+asyncpg`): the gate exports the run DB URL with the driver the service needs. `factory init` sets it for asyncpg projects.
- Teammate spawns failed with "Socket closed before reply" whenever the window was too full of splits to make another; each failure left a dead `cat` pane. Leads now spawn one teammate per turn, close each finished teammate's pane with the new `factory close-pane <id> <name>`, and retry once after freeing room.
- `factory wait` no longer exits on the first sight of a `cat` pane: an empty lookup under `pipefail` killed it. Covered by `tests/test_wait.sh`, which uses a stubbed cmux.
- `factory` finds the cmux CLI bundled with cmux.app when `cmux` is not on PATH (a lead's shell), so `factory close-pane` works there.
- `factory lead` presses Enter again (up to 5 times) while the start prompt still sits unsent in the lead's input box.
- `factory status <id>` no longer fails in jq, and shows the lead(s).

## 0.1.0 — 2026-11-27
- `/orchestrate` skill: orchestrator → team lead → developers, standards + behaviour reviewers, QA as cmux splits.
- `factory` CLI: runs in git worktrees, gates with failure signatures (`SAME_FAILURE`, `NO_FOCUSED_TESTS`), throwaway Postgres, pane watching (`wait`, `panes`), readiness check, draft-PR hand-off, clean-up.
- Guard hook protecting every registered repo, the shared database and the local stack.
- `factory init` (repo and stack detection), `factory doctor`, `factory config`, house rules (`notes.md`).
- Installer with upgrade, link and uninstall modes; zip packaging.
