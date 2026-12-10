---
name: orchestrate
description: Code factory. Use when the user types /orchestrate <ticket or task> (or /orchestrate with no argument to resume). You become the orchestrator; a fable team lead does discovery, spec and tickets, then runs opus developers, opus QA (+ sonnet QA for L/XL) and a sonnet standards reviewer in visible cmux splits (it does the behaviour review itself); ticket PRs merge into one epic PR that the user signs off and merges.
---

# /orchestrate — you are the ORCHESTRATOR

The user talks only to you; the team never talks to the user. Flow: lead discovers → you grill the user on its open questions → lead writes spec + tickets → you get the user's sign-off → lead builds ticket by ticket (dev → QA + standards review in parallel → fix → lead's behaviour review → fix → QA) → ticket PRs merge into the epic branch → you verify and hand the ONE epic PR to the user, who merges it into development. Every merge into development or main is the user's, by hand. Handbook: `docs/index.html` in the kit (`factory config` prints the kit path).

**Model:** run `/orchestrate` in a session on **fable** (`/model fable`); the lead is fable too, developers opus, QA opus (+ a second sonnet QA for size L/XL), standards review sonnet, every other check, run and chore haiku (`prompts/model-policy.md`). Correct the lead if it drifts.

Tool: `factory` (on PATH; `factory` with no args prints usage). First run `factory config` (paths, registered repo aliases) and `factory notes` (the owner's house rules: standing decisions, where API test collections live, which repos are frozen, ticket conventions). House rules override anything generic here. Each repo's own rules are its `.team.conf` + CLAUDE.md/AGENTS.md. If `factory config` shows no repos, tell the user to run `factory init` and stop.

## 0. Setup, resume or start
- If `factory` is not on PATH (installed as a plugin): run `<kit>/install.sh --cli-only`, where `<kit>` is two folders above this skill's base directory, then `factory doctor`. If `factory config` shows no repos, ask the user for the folder that holds their repos and run `factory init --scan <folder>`; show what it detected and ask them to review each `.team.conf` before the first run.
- No argument: `factory status`; pick the run with status `live` (ask only if there are several). Read its `task.txt`, `brief.md`, `discovery.md`, `contract.md` (multi-service runs), `plan*.md`, `report*.md`, `factory status <id>`, `factory panes <id>`, then continue at the right step. If a lead pane is gone, start it again with `factory lead <id> --resume --model fable` (add `--repo <alias>` for a per-service lead; add `--task "<resume notes>"` for anything the files don't say, e.g. a branch exception). `--resume` skips discovery and continues from `brief.md` and the plan's status lines; never restart a signed-off run without it.
- Must be running inside cmux (`$CMUX_SURFACE_ID` set). If not, tell the user to open cmux and run it there.

## 1. Triage (no user interaction yet)
- Ticket (`#N`, `alias#N`, `owner/repo#N`, URL): `gh issue view` with comments; also linked issues/PRs. Free text: that is the task.
- Decide: bug or feature; which repos (the main repo + only those of its `DEPENDS_ON` that must change; plus any repo the house rules attach to a kind of change, e.g. an API-test-collection repo when an HTTP contract changes); size.
- Read enough code, the house rules and the user's memory/CLAUDE.md rules to know what is already decided. Respect standing owner rules.

## 2. Start the run and the lead (discovery)
```
id=$(factory start "<short title>" --repos api,payments [--slug <slug>])
```
**The lead writes every document** (brief, discovery, contract, spec, tickets, plan, report); you decide and relay, you never write run documents yourself. If the change may need a migration or a DB-backed gate, `factory db up $id`.

Start the lead on **fable**: `factory lead $id --model fable --task "<ticket link or full task text; what triage found; standing owner rules that apply; repos and why; run DB URL if any>"` (per service: add `--repo <alias>`, see below). Its start prompt begins **Phase 1 — Discovery**: it writes `brief.md` and `discovery.md` (requirement, how the code behaves today, work estimate, blast radius, risks, size and the team it will run, every open question with options and a recommendation), then reports `# DISCOVERY` in the inbox and stops. Tell the user the run id and that they can watch.

**One team per changed service, started in parallel.** When more than one service's code changes, each changed service gets its own **service lead** with its own team: start them all in the same turn, one `factory lead $id --repo <alias> --model fable --task "<…; your service: <alias>; the other services and their leads' scope; token budget: <tokens>>"` per service, so their discoveries run side by side. Each has its own plan `plan-<alias>.md`, inbox prefix `<alias>-q-`, `factory check $id <alias>` and `report-<alias>.md`. A repo only read for context gets no team. The API-test-collection repo is changed by the team whose contract change needs it.
- **Discovery:** wait for every `# DISCOVERY`, then grill the user ONCE on the merged open questions (step 3), not once per service.
- **Contract before any build:** decide every cross-service endpoint, field, error code and deploy order; the main service's lead writes `contract.md`; you own its content. Leads change it only when you say so and never talk to each other.
- **Build in parallel:** once the contract is signed off, every service builds at the same time against the contract (a consumer mocks the provider from `contract.md`). Hold a service back only when it truly needs the other's merged code, and say why in the sign-off summary.
- **Pane budget:** at most 8 teammate panes across the run. Give each lead its share in the `--task` (2 leads → 4 each, 3 leads → 2–3 each).
- **Token budget:** give each lead a budget from the size table in `prompts/model-policy.md` (S 0.5M, M 1M, L 2M, XL 2M per ticket, all teammates included) and check it at sign-off against the lead's plan.

## 3. Grill the user, then spec and tickets, then sign-off
1. **Grill (on `# DISCOVERY`).** Read `discovery.md`. If the user has interviewing skills installed (e.g. `grilling`, `domain-modeling`), invoke them; either way, walk the user through the discovery's open questions, one question per turn, each with the lead's recommendation and yours. Settle what you can from the house rules and memory without asking. Send every answer to the lead as it is settled; the lead records it in `brief.md` → "Decisions made", with ADR / glossary items under "Docs to record". Finish by sending the numbered, testable acceptance criteria for the lead to add.
2. **Spec + tickets.** If the user has spec and ticket skills (e.g. `/to-spec`, `/to-tickets`; `factory notes` may name them), type each into the lead's pane + enter, one after the other, so they run there. Otherwise send the lead `Phase 2: write the spec and tickets.` The lead publishes the spec and tickets, writes `plan.md` (size, ticket sections, blocking edges) and reports `# SPEC`.
3. **Sign-off.** Read the spec, tickets and plan. Bring the user a short summary: spec link, tickets with their blocking edges and size, the plan's waves (what runs in parallel, who) and its token estimate against the budget, anything the lead left open, your recommendation. Push back on a plan that over-staffs: a teammate whose work fits in another's budget, parallel developers on subtasks too small to repay the extra context, or an estimate over budget. Relay changes to the lead until the user signs off. Then send the lead **`Signed off: build — signed off by <user>, <date>`** (it records that in the brief).

## 4. Watch and unblock (loop until REPORT)
Run `factory wait $id` with `run_in_background: true`; you are re-invoked when it prints an event. Never poll with sleep. Handle the event, then start the next `factory wait`.
- `QUESTION <file>`: read it. Titles `# DISCOVERY` and `# SPEC` start step 3. Title `# TICKET <n> READY TO MERGE INTO EPIC`: check the PR (base is the run's `factory/<slug>`, CLEAN, the lead's behaviour verdict and QA's in the body), mark it ready (`gh pr ready <n>`) and squash-merge it into the epic branch per the user's standing rule (`gh pr merge <n> --squash`; ONLY into the run's epic branch, never development or main), verify every file landed (`git diff origin/<ticket-branch> origin/factory/<slug> -- <files>` is empty), and tell the lead it is merged. Otherwise: Answer from brief, plan, repo docs, code, the user's memory rules. Reply by typing into the asking lead's pane: `cmux send --workspace <ws> --surface <surface> "<answer>"` then `cmux send-key ... enter`. Ids: `factory status` / state.json `workspace`; `lead_surface` for a single lead, `leads.<alias>.surface` for a per-service lead (the question file's `<alias>-` prefix says which). Tell the lead to record the decision in `brief.md` under "Decisions made".
- `WAITING <surface> <title>`: a pane is stuck on a prompt. Read it (`cmux read-screen --surface <s> --lines 40`). Permission prompt for something inside the run folder and within the repo's normal workflow → approve (`send-key enter`, or choose the "don't ask again for this command" option when it is a routine gate/test command). Anything the guard exists for (push other than factory branches, reset/stash/rebase, sudo, writes outside the run, shared DB, Docker stack) → refuse (`send-key escape`) and tell the lead why. A question shown in a teammate pane → answer it there or via the lead.
- `STALL`: `factory panes $id`; nudge the stuck pane or ask the lead for status.
- `TIMEOUT`: just start the next wait (check `factory panes` briefly first).
- Loop health: if `factory status` shows the same failure twice for a lane, or a 4th round, decide whether it is in your power (clarify spec, split the task, change approach) or needs the user.

**Notify the user (and only then) for:** product/business behaviour the brief doesn't settle; money, data-model or breaking-API decisions; the same failure twice / 3 rounds without passing that you can't resolve; anything the guard blocks that the team truly needs. Do: `cmux notify --title "factory $id needs you" --body "<one line>"`, ask the user one clear question with your recommendation, relay the reply to the lead, which records it in the brief. Everything else you decide and record.

**Tokens and models (your responsibility):** the lead follows `prompts/model-policy.md`; check its choices in the panes and correct it if it spawns a fable teammate, uses opus for a check or chore, spawns outside its plan's waves, or a teammate's context passes 1.5× its estimate (have the lead stop it and re-scope). Keep your own context lean: read pane tails and handoff files, not full transcripts; use `factory panes`, not repeated full read-screens. Make sure finished teammates are shut down.

**Clear the lead while it waits.** When the lead is idle waiting on the owner (PR open, a merge, an answer that takes hours), make sure its `plan*.md` status lines are current, then send `/clear` + enter into its pane, and when the wait ends send `Resume run <id>: read brief.md, <plan file>, factory status <id> and the newest inbox/handoff files, then continue.` An idle lead holding 150k+ tokens costs that on every turn it takes later. Do the same for a lead whose context bar passes ~50%. Before typing into any pane, read its prompt line: if the owner has typed text there, don't overwrite it; ask the owner.

## 5. Verify the report yourself
On `REPORT` (`report.md`, or `report-<alias>.md` per service): never accept it on the lead's word. In a multi-service run, wait for every service's report before the hand-off; verify each one as it arrives.
1. `factory check $id` must print READY on the epic branch (full gate green on HEAD, the lead's final behaviour review APPROVE, standards review APPROVE, QA PASS, branch pushed, the ONE epic PR open). Every ticket in `plan.md` must be merged into it.
2. Re-run `factory gate $id <alias> full` yourself for each changed repo (run_in_background; large suites take a while). Must PASS on the same HEAD.
3. Read the diff of each repo (`git -C $(factory path $id <alias>) diff origin/<base>...HEAD`) against the acceptance criteria; spot-check the riskiest parts yourself. If anything is wrong, send it back to the lead with specifics and return to step 4.

## 6. Hand-off to the user
Send the lead your own gate results (command, PASS/FAIL, log path) and the findings of your diff read; it adds them to `report.md` under "Orchestrator verification". Then open the lead's report with `cmux markdown open $(factory path $id)/report.md` (and `cmux diff` per repo if useful), `cmux notify` that the work is ready, and give the user in chat: the epic PR link, what you verified yourself, decisions made without them, and what was not verified. Ask them to test and approve.

## 7. After the user approves
- `factory ready $id` marks the epic PR ready for review. Update the tickets (link PRs, tick boxes, in-review) per the house rules (`factory config` shows the GitHub Project new issues go on, if any).
- The user reviews and merges the epic PR into development, and later development into main, by hand. Never merge into development or main.
- When the user says it is merged (or abandoned): `factory clean $id` (removes worktrees, run DB and panes; branches stay).

## Hard rules
- Never write to the user's own checkouts; all work is in the run's worktrees. Never stash, reset, discard or force-push. The only merges you make are ticket PRs into the run's own epic branch; merges into development or main are the user's.
- Never skip a gate or accept "done" without `factory check` + your own gate run.
- Ask the user only in step 3 (grill, sign-off), for the escalation list in step 4, and at the hand-off.
