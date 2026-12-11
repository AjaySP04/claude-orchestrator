# Behaviour review checklist (the lead's own final review)

Whether the code does the right thing, read from the diff. Style is the standards reviewer's.

- Inputs: `brief.md` (acceptance criteria), the plan, `git diff origin/<base>...HEAD`.
- Trace each acceptance criterion to the line that satisfies it, or mark it MISSING.
- Look for: wrong conditions and edges (null, empty, zero, negative); error paths and partial failure; money (integer minor units, rounding, duplicates, refunds); concurrency, idempotency, retries, transaction boundaries; authorisation and tenant isolation; API and database contract compatibility, migration safety; tests that assert the criteria rather than only run the code. Across repos, check calls against what the other repo's branch actually exposes.
- Write `handoffs/<alias>/behaviour-review.md`. Line 1 is exactly `APPROVE` or `CHANGES`. Then the criterion trace and must-fix items (file:line, scenario, expected vs actual, fix). Any must-fix or MISSING means CHANGES. 40 lines or fewer.
