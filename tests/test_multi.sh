#!/usr/bin/env bash
# A run over two services: one lead per service, each scoped to its repo; per-service check; status renders.
cd "$(dirname "$0")/.."; . tests/lib.sh
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export FACTORY_CONFIG_DIR="$T/cfg" FACTORY_RUNS_DIR="$T/runs" FACTORY_REPOS_CONF="$T/repos.conf" FACTORY_REPOS_ROOT="$T/src" FACTORY_NO_PUSH=1
F="$PWD/bin/factory"
: > "$T/repos.conf"
for r in api pay; do
  git init -q --bare -b development "$T/$r.git"; git clone -q "$T/$r.git" "$T/src/$r" 2>/dev/null
  ( cd "$T/src/$r" && git checkout -q -b development && echo x > a.py && git add a.py && git -c user.email=t@t -c user.name=t commit -qm init && git push -q origin development )
  printf 'BASE_BRANCH="development"\nLINT_CMD="true"\nTEST_CMD="true"\nFOCUS_TEST_CMD="true"\n' > "$T/src/$r/.team.conf"
  echo "$r  me/$r  $T/src/$r" >> "$T/repos.conf"
done
id="$("$F" start "Pay by link" --repos api,pay)"; eq "$?" 0 "start two repos"
D="$FACTORY_RUNS_DIR/$id"
"$F" lead "$id" --repo api --dry-run >/dev/null 2>&1; eq "$?" 1 "lead refused without a task or brief"
"$F" lead "$id" --repo api --task "ticket #1" --dry-run >/dev/null 2>&1; eq "$?" 0 "per-service lead starts without contract.md (the lead writes it)"
eq "$(cat "$D/task.txt")" "ticket #1" "task handed to the lead"
"$F" lead "$id" --resume --dry-run >/dev/null 2>&1; eq "$?" 1 "--resume refused without brief.md"
printf '# brief\n' > "$D/brief.md"; printf '# contract\n' > "$D/contract.md"
rp="$("$F" lead "$id" --resume --dry-run)"
printf '%s' "$rp" | grep -q '^START: Start run .*(RESUME): do not redo discovery' && ok || bad "resume start line skips discovery"
printf '%s' "$rp" | grep -q 'plan.md' && ok || bad "resume start line names the plan"
sp="$("$F" lead "$id" --dry-run)"
printf '%s' "$sp" | grep -q '^START: Start run .*Phase 1, Discovery' && ok || bad "a fresh start begins with discovery"
"$F" lead "$id" --repo nope --dry-run >/dev/null 2>&1; eq "$?" 1 "unknown service refused"
lp="$("$F" lead "$id" --repo api --dry-run)"
eq "$(printf '%s' "$lp" | grep -c '{{')" 0 "scoped prompt fully rendered"
printf '%s' "$lp" | grep -q "factory gate $id api quick" && ok || bad "scoped prompt lists its own gates"
printf '%s' "$lp" | grep -q "factory gate $id pay" && bad "scoped prompt must not list the other service's gates" || ok
printf '%s' "$lp" | grep -q "plan-api.md" && ok || bad "scoped plan file"
printf '%s' "$lp" | grep -q "report-api.md" && ok || bad "scoped report file"
printf '%s' "$lp" | grep -q "inbox/api-q-" && ok || bad "scoped question prefix"
printf '%s' "$lp" | grep -q "factory check $id api" && ok || bad "scoped readiness check"
printf '%s' "$lp" | grep -q "contract.md" && ok || bad "prompt names the contract"
test -f "$D/lead-api.prompt" && ok || bad "prompt written per service"
lp1="$("$F" lead "$id" --dry-run)"
printf '%s' "$lp1" | grep -q "Your scope" && bad "single lead has no scope section" || ok
printf '%s' "$lp1" | grep -q "plan.md" && ok || bad "single lead keeps plan.md"
wa="$("$F" path "$id" api)"; ( cd "$wa" && echo y > b.py && git add b.py && git -c user.email=t@t -c user.name=t commit -qm "feat: b" )
out="$("$F" check "$id" pay)"; echo "$out" | grep -q "^api" && bad "scoped check must not report api: $out" || ok
out="$("$F" check "$id" api)"; echo "$out" | grep -q "^api:" && ok || bad "scoped check reports api: $out"
"$F" check "$id" nope >/dev/null 2>&1; eq "$?" 1 "scoped check on unknown service refused"
out="$("$F" status "$id" 2>&1)"; echo "$out" | grep -q "jq: error" && bad "status renders: $out" || ok
out="$("$F" status "$id")"; echo "$out" | grep -q "^lead: not started" && ok || bad "status shows the lead line: $out"
. lib/gate.sh
eq "$(DB_URL_SCHEME=postgresql+asyncpg db_url_for_repo postgresql://f:f@localhost:55432/f)" "postgresql+asyncpg://f:f@localhost:55432/f" "driver scheme applied"
eq "$(DB_URL_SCHEME= db_url_for_repo postgresql://f:f@h:1/f)" "postgresql://f:f@h:1/f" "url unchanged without a scheme"
"$F" clean "$id" --force >/dev/null; eq "$?" 0 "clean"
finish
