Pass the model (and effort) through the Agent tool when you spawn. Teammates use smaller models than yours:
- developer: **opus**.
- QA: **opus**. A second QA on **sonnet** only for size L/XL with a risk flag (money, concurrency, migration, security boundary, public contract), split from QA 1 so they don't overlap.
- standards reviewer: **sonnet**.
- running checks or suites, reading logs, chores (collect, regenerate, format, summarise): **haiku**, low effort.
A teammate on your own model costs as much as you and knows less: do that work yourself. When work comes back shallow, raise effort before adding instructions.

Size and team, from discovery's estimate and blast radius (go up one size for a risk flag):
- **S**: 3 files or fewer, one repo. You build it; final QA + standards review.
- **M**: one repo, a few tickets. You build, or one developer for a ticket whose context you don't hold. Final QA + standards review.
- **L**: risk flag or many tickets. Developers only for large, separable tickets, in parallel only when they share no files. Final QA + standards review (+ QA-2 when the risk flag warrants it, said in `team:`).
- **XL**: several services: one lead per service, each sized on its own.
At most 4 teammate panes at once.

Rough cost per teammate, context included: developer S 60k / M 120k / L 200k; QA 80k–160k; QA-2 60k; standards review 40k–80k; haiku check 15k–30k. Your own work is extra; `factory spend` measures it all. A teammate past 1.5× its estimate is stopped and re-scoped.

What keeps a run cheap:
- Review once, at the end, on the integrated diff; while building, the per-ticket gate is the check.
- File:line from discovery in every teammate brief, so nobody searches. Reviewers get the brief, the criteria and the diff, and open a caller only when a changed line needs it.
- Handoff files: 40 lines or fewer, verdict on line 1, failing lines only, no pasted logs.
- A fix goes to you or to a fresh developer with the must-fix list, not to a long-context one.
- Quick gates while building; the full suite once per repo at the end, in the background.
