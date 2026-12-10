#!/usr/bin/env bash
# factory init: finds repos, detects stacks, never overwrites, excludes .team.conf from git.
cd "$(dirname "$0")/.."; . tests/lib.sh
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export FACTORY_CONFIG_DIR="$T/cfg" FACTORY_RUNS_DIR="$T/runs"
F="$PWD/bin/factory"
mk() { mkdir -p "$T/code/$1" && git -C "$T/code/$1" init -q && git -C "$T/code/$1" remote add origin "git@github.com:acme/$1.git"; }
mk orders-api; touch "$T/code/orders-api/uv.lock"; printf '[tool.black]\nline-length=100\n[tool.ruff]\n' > "$T/code/orders-api/pyproject.toml"; touch "$T/code/orders-api/CLAUDE.md"
mk payments; printf 'module p\n' > "$T/code/payments/go.mod"
mk web; echo '{"scripts":{"lint":"eslint .","test":"vitest"}}' > "$T/code/web/package.json"; touch "$T/code/web/pnpm-lock.yaml"
mk keep; echo 'TEST_CMD="mine"' > "$T/code/keep/.team.conf"

"$F" init --scan "$T/code" --dry-run >/dev/null; eq "$(test -e "$T/cfg" && echo y || echo n)" n "dry run writes nothing"
"$F" init --scan "$T/code" >/dev/null; eq "$?" 0 "init"
eq "$(grep -c . <(grep -vE '^#' "$T/cfg/repos.conf"))" 4 "4 repos registered"
grep -qE '^orders-api +acme/orders-api ' "$T/cfg/repos.conf" && ok || bad "gh slug parsed"
val() { ( . "$T/code/$1/.team.conf"; eval "printf '%s' \"\$$2\"" ); }
eq "$(val orders-api LINT_CMD)" "uv run --frozen ruff check . && uv run --frozen black --check ." "python lint"
eq "$(val orders-api FOCUS_TEST_CMD)" 'uv run --frozen pytest -q $CHANGED_TESTS' "python focus"
eq "$(val orders-api STANDARDS_DOCS)" "CLAUDE.md" "docs"
eq "$(val payments TEST_CMD)" "go test ./... -race -count=1" "go test"
eq "$(val web LINT_CMD)" "pnpm run lint" "node lint"
eq "$(val web TEST_CMD)" "pnpm test" "node test"
eq "$(cat "$T/code/keep/.team.conf")" 'TEST_CMD="mine"' "existing .team.conf kept"
grep -qx '.team.conf' "$T/code/web/.git/info/exclude" && ok || bad ".team.conf git-excluded"
eq "$(git -C "$T/code/web" status --porcelain | grep -c team.conf)" 0 ".team.conf not shown as untracked"
"$F" init --scan "$T/code" >/dev/null; eq "$(grep -c . <(grep -vE '^#' "$T/cfg/repos.conf"))" 4 "re-run adds nothing"
test -f "$T/cfg/config" && test -f "$T/cfg/notes.md" && ok || bad "config + notes written"
"$F" config | grep -q "payments" && ok || bad "config lists repos"
finish
