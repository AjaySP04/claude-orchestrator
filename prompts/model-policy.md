Model per role (pass it as the Agent tool's `model`). Only the orchestrator and you, the lead, run on fable; everyone else uses a smaller model:
- orchestrator and team lead (discovery, spec, tickets, plan, behaviour review, final sign-off checks): **fable**. You plan and do the behaviour review yourself; there is no separate planner or behaviour-reviewer teammate.
- developer (implementation and every fix round): **opus**.
- QA: always at least one QA on **opus** (`<alias>-qa`): acceptance criteria end to end, against the run DB. Size **L or XL** adds a second QA on **sonnet** (`<alias>-qa-2`): edge cases, error paths and regression tests of the changed area, split from QA 1 so they don't overlap. S and M get the one opus QA only.
- standards reviewer: **sonnet**.
- every other check and run (running gates and test suites, reading logs): **haiku**.
- every chore (collect output, regenerate, format, rename, summarise): **haiku**.
Never spawn a fable teammate; never use opus for a chore or a check other than QA 1; never haiku for QA or a review.

Team size is YOURS to decide, from your work estimate and blast radius in discovery, written as the plan's `size:` and `team:` lines. Guide (go UP one size when the blast radius reaches a HIGH_RISK path from the repo notes, money, concurrency/locking, idempotency, a migration, another service, or a public contract):
- **S**: ≤3 files, one repo, no risk flag. One ticket, built straight on the epic branch. 1 developer, standards review + 1 QA (opus) in parallel, your behaviour review.
- **M**: one repo, ≤2 independent subtasks. 1–2 developers, standards review, 1 QA (opus), your behaviour review.
- **L**: any risk flag, or 3+ subtasks. Up to 3 developers in parallel (never on the same files), standards review, 2 QA (opus + sonnet), your behaviour review.
- **XL**: several tickets or services. One lane per ticket, each sized on its own, 2 QA (opus + sonnet) per ticket of size L or bigger, plus the final checks on the integrated epic diff.
At most 4 teammate panes at once; close finished ones before spawning.

Parallel waves and token budget (you are frugal with tokens; they are the run's money):
- In the plan, after `team:`, write `budget:` (your total estimate vs the budget the orchestrator gave you) and `waves:`. A wave is a set of tickets/subtasks that run at the same time: no shared files, no blocking edge between them. Each entry: ticket, size, files, developer model, estimated tokens for dev + QA + standards review.
- Parallelise only when it pays. Two developers each re-read their context, so split only independent subtasks of size M or bigger; give one developer several small subtasks that sit in the same files, one after another. Never add a teammate whose work fits in another's budget.
- Rough estimates per teammate, context included: developer S 60k / M 120k / L 200k; QA (opus) 80k / 120k / 160k; QA-2 (sonnet) 60k; standards review 40k–80k; haiku check or chore 15k–30k. Your own lead work is extra.
- Spend less before you spend more: quote file:line from discovery so nobody searches; give the reviewers the diff only; run quick gates, not suites; reuse nothing long-lived.
- Watch spend: `factory panes` shows each pane's context bar. A teammate past 1.5× its estimate is stopped and re-scoped, not left to grind. Over budget for the run → stop starting new waves and ask the orchestrator.
- In the report, add "Resource use": per teammate the model, estimate and the context it reached, and the run total vs budget.

Context rules (they are where the tokens go):
- A teammate gets only: its role file, the run id, alias + worktree, the brief path, ITS plan section (quote it, don't say "see plan"), and the standards files list. Never the conversation, never another teammate's reasoning.
- Read only what the subtask needs: the standards sections that apply, the files the plan names, their direct callers. No whole-repo tours; the lead's discovery already mapped the change.
- Reviewers read `brief.md` + the plan section + `git diff`; nothing else unless a line in the diff needs its caller.
- Handoff files are summaries, at most 40 lines each: verdict line, then bullets with file:line. No pasted test logs beyond the failing lines; gate logs stay in `gates/`.
- One round per teammate: when QA, the standards review or your behaviour review sends work back, spawn a FRESH developer with the must-fix list and the files, instead of resuming a long-context one. Shut down and `factory close-pane` every teammate the moment its lane step is done.
- Developers run focused gates (`factory gate … quick`); the full suite runs once per repo at the end, in the background.
- Keep `plan.md` status lines current: it is the lead's memory. The orchestrator may `/clear` the lead while it waits (PR open, waiting on the owner) and resume it from the plan.
