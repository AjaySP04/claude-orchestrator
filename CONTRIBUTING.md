# Contributing

Thanks for helping. This project improves by real runs: if a run went wrong, an issue with `factory doctor` output and the relevant run files (redacted) is the most useful thing you can send.

## Set up

```bash
git clone https://github.com/AjaySP04/claude-orchestrator && cd claude-orchestrator
./install.sh --link              # `factory` and /orchestrate run straight from your clone
```

## Layout

| Path | What |
| --- | --- |
| `skills/orchestrate/SKILL.md` | The orchestrator: the flow, when to ask the user, verification |
| `prompts/` | Team lead, developer, standards reviewer, behaviour checklist, QA, model policy |
| `bin/factory`, `lib/*.sh` | The deterministic half: worktrees, state, gates, DB, panes, readiness, setup |
| `hooks/guard.sh` | The safety guard every agent runs under |
| `tests/` | Plain bash tests, one file per area |
| `docs/index.html` | The handbook |
| `.claude-plugin/` | Plugin and marketplace manifests |

**The one design rule:** judgment lives in prompts and the skill; anything that must always hold lives in `factory` or the guard. If you find yourself writing "always" or "never" in a prompt for something code can check, put it in code.

## Tests

```bash
for t in tests/test_*.sh; do bash "$t"; done
```

- Every guard rule added or loosened needs a blocked and an allowed case in `tests/test_guard.sh`.
- New `factory` commands get a test that runs them on a throwaway repo (see `tests/test_flow.sh`).
- `tests/test_db.sh` needs Docker; CI skips it.

## Pull requests

- One change per PR; update `CHANGELOG.md` under `## Unreleased`.
- Update the handbook (`docs/index.html`) and README in the same PR when behaviour, commands or config change.
- Keep examples generic (`acme/orders-api`); never commit names, paths or tickets from a private codebase.

## Releasing (maintainers)

Versions follow [SemVer](https://semver.org): breaking changes to config, commands or the flow bump the minor version while we are below 1.0.

1. `scripts/bump-version.sh X.Y.Z` (VERSION, plugin.json, marketplace.json).
2. Rename `## Unreleased` in `CHANGELOG.md` to `## X.Y.Z — YYYY-MM-DD`.
3. `scripts/package.sh` locally to check the build (put names that must never ship in `.private-names`).
4. Commit, then `git tag vX.Y.Z && git push --tags`. The release workflow runs the tests, builds the zip with its SHA-256 and publishes the GitHub release with the changelog section as notes. Plugin users get it with `/plugin update`.
