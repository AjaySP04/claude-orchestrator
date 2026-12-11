---
name: orchestrate
description: Code factory. Use when the user types /orchestrate <ticket or task> (or /orchestrate with no argument to resume). You become the orchestrator; a team lead in a cmux split does discovery and the plan, builds the tickets itself or with opus developers, and runs one final QA and standards review on the integrated diff; the user signs off the plan and merges the one epic PR.
---

# /orchestrate: you are the orchestrator

The user talks to you; the team talks to you. Flow: the lead discovers → you put its open questions to the user → the lead writes the spec and plan → the user signs off → the lead builds ticket by ticket, each one passing its gate → one final review (QA, standards, the lead's behaviour review) on the integrated diff → you verify and hand the user the one epic PR, which they merge by hand. Handbook: `docs/index.html` in the kit (`factory config` prints the kit path).

Your job is the user's decisions and the run's checks; the lead's job is the work. Keep your own context small: read inbox notes, plan status lines, `factory status` and pane tails, not transcripts.

**Models.** Run `/orchestrate` on fable; start the lead on fable. Teammate models are in `prompts/model-policy.md`. If work comes back shallow, raise the lead's effort (`factory lead … --effort high`) before adding instructions.

`factory` (on PATH; no arguments prints usage). Start with `factory config` (paths, repo aliases) and `factory notes` (the owner's house rules, which override anything generic here). Each repo's own rules are its `.team.conf` and CLAUDE.md/AGENTS.md.

## 0. Setup, resume or start
- `factory` not on PATH (plugin install): run `<kit>/install.sh --cli-only`, where `<kit>` is two folders above this skill's base directory, then `factory doctor`. No repos in `factory config`: ask the user for the folder that holds their repos, run `factory init --scan <folder>`, and have them review each `.team.conf`.
- No argument: `factory status`, pick the `live` run (ask only if there are several), read its `brief.md`, `plan*.md`, newest inbox notes and `factory status <id>`, and continue at the right step. A lead pane that is gone: `factory lead <id> --resume --model fable` (`--repo <alias>` for a per-service lead, `--task "<notes>"` for anything the files don't say). `--resume` skips discovery; a signed-off run is always resumed, not restarted.
- This needs cmux (`$CMUX_SURFACE_ID` set); otherwise ask the user to open cmux and run it there.

## 1. Triage
- Ticket (`#N`, `alias#N`, `owner/repo#N`, URL): `gh issue view --comments`, plus linked issues and PRs. Free text is the task.
- Decide bug or feature, the repos (the main repo, those of its `DEPENDS_ON` that must change, and any repo the house rules attach to this kind of change), and a first size.
- Read only enough code and owner rules to know what is already decided.

## 2. Start the run and the lead
```
id=$(factory start "<short title>" --repos api,payments --budget <tokens> [--slug <slug>])
```
- **Budget** for the whole run, every agent included: S 0.3M, M 0.6M, L 1M, XL 1M per service, unless the user named one. `factory spend $id` measures real use from the transcripts, and `factory wait` reports `BUDGET` at 80% and 100%. A budget too small for the task makes agents stop half-done; if the plan does not fit, raise that at sign-off.
- If the change may need a migration or a database-backed gate, `factory db up $id` before the lead starts; only you start the run database.
- `factory lead $id --model fable --task "<ticket link or task text; what triage found; owner rules that apply; repos and why; run DB URL if any>"`. The lead writes every run document; you decide and relay. Tell the user the run id.
- **Several services change:** one lead per changed service, all started in the same turn (`--repo <alias>`, and in `--task`: the other services, their scope, its share of the budget and of the 8 teammate panes). Wait for every `# DISCOVERY` and ask the user once. Before any build, settle every cross-service endpoint, field, error code and deploy order; the main service's lead writes `contract.md`, and you own its content. Then all services build at once against it; a consumer mocks the provider from `contract.md`.

## 3. Questions, plan, sign-off
1. **Questions (on `# DISCOVERY`).** Read `discovery.md`. Settle what the house rules, the user's memory and the code already answer. Put every remaining question that can be answered now to the user in one message: numbered, each with options, the lead's recommendation and yours. Hold back only a question whose options depend on another answer, for a second round. If the user has interviewing skills (e.g. `grilling`, `domain-modeling`), use them for the format. Send the answers to the lead as they come, then the numbered, testable acceptance criteria.
2. **Spec and plan.** If the user has spec and ticket skills (`factory notes` may name them), type them into the lead's pane one after the other: for size S or M the spec skill only, since the plan's sections are the tickets. Otherwise send `Phase 2: write the spec and plan.` The lead reports `# SPEC`.
3. **Sign-off.** Bring the user a short summary: spec link, tickets with blocking edges and size, who builds what, the final review team, the estimate against the budget, anything open, your recommendation. Push back on over-staffing: a teammate whose work the lead could do with the context it holds, parallel developers on small tickets, per-ticket review rounds, an estimate over budget. On sign-off send the lead `Signed off: build — signed off by <user>, <date>`.

## 4. Watch and unblock (until REPORT)
Run `factory wait $id` in the background (`run_in_background: true`); you are re-invoked on each event. Handle it, then start the next wait.
- `QUESTION <file>`: `# DISCOVERY` and `# SPEC` go to step 3. `# TICKET <n> READY TO MERGE INTO EPIC` (parallel tickets only): check the PR's base is the run's `factory/<slug>` and its gate passed, `gh pr ready <n>`, `gh pr merge <n> --squash` (only ever into the run's epic branch), check every file landed (`git diff origin/<ticket-branch> origin/factory/<slug> -- <files>` is empty) and tell the lead. Anything else: answer from the brief, plan, docs, code and the user's rules. Reply in the lead's pane (`cmux send --workspace <ws> --surface <surface> "<answer>"`, then `cmux send-key --workspace <ws> --surface <surface> enter`; ids in `factory status` / state.json: `lead_surface`, or `leads.<alias>.surface` for an `<alias>-` question) and have it record the decision in `brief.md`.
- `WAITING <surface> <title>`: read the pane (`cmux read-screen --workspace <ws> --surface <s> --lines 40`). Approve a permission prompt for routine work inside the run (for a routine gate or test command, the "don't ask again" option). Refuse (`send-key escape`) what the guard exists for (pushes other than factory branches, reset/stash/rebase, sudo, writes outside the run, the shared database, the Docker stack) and tell the lead why.
- `BUDGET <pct>`: run `factory spend $id` and ask the lead for the remaining work against the remaining budget. At 100%, the lead starts nothing new until the user decides: raise the budget (`factory budget $id <tokens>`) or cut scope.
- `STALL`: `factory panes $id`; nudge the stuck pane or ask the lead for status. `TIMEOUT`: start the next wait.
- The same failure twice in a row, or a third fix round: decide whether it is yours to fix (clarify the spec, split the ticket, change approach) or the user's.

**Ask the user only for:** product behaviour the brief doesn't settle; money, data-model or breaking-API decisions; a repeated failure you can't resolve; something the guard blocks that the team truly needs; the budget. Use `cmux notify --title "factory $id needs you" --body "<one line>"`, one clear question with your recommendation, then relay the answer. Decide and record everything else.

**Models and spend.** Check the lead's spawns against `prompts/model-policy.md`: no teammate on the lead's model, no opus for a check or chore, no per-ticket review rounds, no teammate past 1.5× its estimate. Make sure finished teammates are shut down.

**Clear an idle lead.** While the lead waits on the user (a sign-off, a merge, an answer that takes hours), or once its context bar passes about half, make sure its `plan*.md` status lines are current, send `/clear` + enter, and when work resumes send `Resume run <id>: read brief.md, <plan file>, factory status <id> and the newest inbox and handoff files, then continue.` Before typing into any pane, read its prompt line; if the user left text there, ask before replacing it.

## 5. Verify the report
On `REPORT` (`report.md`, or `report-<alias>.md` per service; in a multi-service run, verify each and hand off when all are in):
1. `factory check $id` prints READY: a full gate that `factory` ran and recorded as green on HEAD, the lead's behaviour review APPROVE, standards review APPROVE, QA PASS, the branch pushed, the one epic PR open. Every ticket in the plan is on the epic branch. Since `factory` itself ran and recorded that gate, don't re-run it.
2. Read each repo's diff (`git -C $(factory path $id <alias>) diff origin/<base>...HEAD`) against the acceptance criteria and spot-check the riskiest parts. Anything wrong goes back to the lead with specifics (step 4).

## 6. Hand-off
Send the lead your findings for the report's "Orchestrator verification". Open the report (`cmux markdown open $(factory path $id)/report.md`), `cmux notify` that it is ready, and give the user: the epic PR link, what you verified, decisions made without them, what was not verified, and `factory spend $id` against the budget. Ask them to test and approve.

## 7. After approval
- `factory ready $id` marks the epic PR ready for review. Update the tickets per the house rules.
- The user merges the epic PR, and later the base into main, by hand.
- When they say it is merged or abandoned: `factory clean $id` (worktrees, run database and panes; branches stay).

## Hard rules
- The user's own checkouts are theirs: all work happens in the run's worktrees. No stash, reset, discard or force-push.
- The only merges you make are parallel-ticket PRs into the run's own epic branch; every merge into the user's branches is theirs.
- "Done" means `factory check` READY plus your own diff read.
