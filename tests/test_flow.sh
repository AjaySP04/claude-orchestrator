#!/usr/bin/env bash
# start → gate quick/full (PASS, NO_FOCUSED_TESTS, SAME_FAILURE) → check → clean, on a throwaway repo.
cd "$(dirname "$0")/.."; . tests/lib.sh
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export FACTORY_CONFIG_DIR="$T/cfg" FACTORY_RUNS_DIR="$T/runs" FACTORY_REPOS_CONF="$T/repos.conf" FACTORY_REPOS_ROOT="$T/src" FACTORY_NO_PUSH=1
F="$PWD/bin/factory"
git init -q --bare -b development "$T/origin.git"
git clone -q "$T/origin.git" "$T/src/demo" 2>/dev/null
( cd "$T/src/demo" && git checkout -q -b development && echo 'x' > a.py && git add a.py && git -c user.email=t@t -c user.name=t commit -qm init && git push -q origin development )
cat > "$T/src/demo/.team.conf" <<'C'
BASE_BRANCH="development"
LINT_CMD="true"
TEST_CMD="test ! -f fail.txt || { cat fail.txt; exit 1; }"
FOCUS_TEST_CMD="echo running \$CHANGED_TESTS; test ! -f fail.txt || { cat fail.txt; exit 1; }"
C
mkdir -p "$T/src/demo/.claude"; echo '{"permissions":{"allow":["Bash(uv run:*)"]}}' > "$T/src/demo/.claude/settings.local.json"
echo "demo  me/demo  $T/src/demo" > "$T/repos.conf"
echo "user wip" > "$T/src/demo/wip.txt"

id="$("$F" start "Add hello function" --repos demo)"; eq "$?" 0 "start"
wt="$("$F" path "$id" demo)"
eq "$(git -C "$wt" branch --show-current)" "factory/add-hello-function" "branch"
eq "$(test -f "$wt/.team.conf" && echo y)" y ".team.conf copied"
eq "$(git -C "$T/src/demo" branch --show-current)" development "source branch untouched"
eq "$(cat "$T/src/demo/wip.txt")" "user wip" "source wip untouched"
eq "$(jq -r '.permissions.allow | index("Bash(uv run:*)") != null' "$FACTORY_RUNS_DIR/$id/.claude/settings.local.json")" true "allow list merged"
eq "$(jq -r '.hooks.PreToolUse | length' "$FACTORY_RUNS_DIR/$id/.claude/settings.local.json")" 2 "guard hooks installed"
printf '# brief\n' > "$FACTORY_RUNS_DIR/$id/brief.md"
lp="$("$F" lead "$id" --dry-run)"; eq "$(printf '%s' "$lp" | grep -c '{{')" 0 "lead prompt fully rendered"
printf '%s' "$lp" | grep -q "factory gate $id demo quick" && ok || bad "lead prompt lists the repo's gates"
"$F" start "again" --repos demo >/dev/null 2>&1; eq "$?" 1 "second run on busy repo refused"

out="$("$F" gate "$id" demo quick)"; eq "$(echo "$out" | head -1 | cut -d' ' -f1-2)" "FAIL sig=NO_FOCUSED_TESTS" "no focused tests"
mkdir -p "$wt/tests" && echo 'def test_hello(): pass' > "$wt/tests/test_hello.py"
out="$("$F" gate "$id" demo quick)"; eq "${out%% *}" PASS "quick pass"
grep -q "running tests/test_hello.py" "$FACTORY_RUNS_DIR/$id/gates/demo/2-quick.log" && ok || bad "CHANGED_TESTS exported"
echo "FAILED tests/test_hello.py::test_hello - assert 1 == 2 (0.12s)" > "$wt/fail.txt"
out="$("$F" gate "$id" demo quick)"; eq "$(echo "$out" | head -1 | cut -d' ' -f1)" FAIL "fail"
echo "FAILED tests/test_hello.py::test_hello - assert 1 == 2 (0.31s)" > "$wt/fail.txt"
out="$("$F" gate "$id" demo quick)"; eq "$(echo "$out" | head -1 | cut -d' ' -f2)" SAME_FAILURE "same failure detected"
rm "$wt/fail.txt"
( cd "$wt" && git add tests/test_hello.py && git -c user.email=t@t -c user.name=t commit -qm "feat: hello" )
out="$("$F" check "$id")"; eq "$(echo "$out" | tail -1 | cut -d: -f1)" "NOT READY" "not ready before gates/reviews"
"$F" gate "$id" demo full >/dev/null; eq "$?" 0 "full gate"
H="$FACTORY_RUNS_DIR/$id/handoffs/demo"
printf 'APPROVE\n' > "$H/standards-review.md"; printf '**APPROVE**\n' > "$H/behaviour-review.md"; printf 'FAIL\n' > "$H/qa.md"
out="$("$F" check "$id")"; echo "$out" | grep -q 'qa=FAIL' && ok || bad "qa fail reported: $out"
printf 'PASS\n' > "$H/qa.md"
out="$("$F" check "$id")"; eq "$(echo "$out" | tail -1)" READY "ready"
echo "more" >> "$wt/a.py"; ( cd "$wt" && git -c user.email=t@t -c user.name=t commit -qam "fix" )
out="$("$F" check "$id")"; echo "$out" | grep -q 'full-gate-not-green-on-HEAD' && ok || bad "stale gate detected: $out"
"$F" clean "$id" --force >/dev/null; eq "$?" 0 "clean"
eq "$(test -d "$wt" && echo y || echo n)" n "worktree removed"
eq "$("$F" status | cut -f2)" closed "run closed"
finish
