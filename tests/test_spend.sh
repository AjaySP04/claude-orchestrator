#!/usr/bin/env bash
# Token spend from Claude Code transcripts: per-model sums, each message once, the run's worktrees included and other runs
# excluded; budget from start --budget and factory budget; status line; wait's BUDGET event at 80% and 100%; lead --effort.
cd "$(dirname "$0")/.."; . tests/lib.sh
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export FACTORY_CONFIG_DIR="$T/cfg" FACTORY_RUNS_DIR="$T/runs" FACTORY_REPOS_CONF="$T/repos.conf" FACTORY_REPOS_ROOT="$T/src" FACTORY_NO_PUSH=1
export FACTORY_CLAUDE_PROJECTS="$T/projects"
F="$PWD/bin/factory"
git init -q --bare -b main "$T/origin.git"
git clone -q "$T/origin.git" "$T/src/demo" 2>/dev/null
( cd "$T/src/demo" && git checkout -q -b main && echo x > a.txt && git add a.txt && git -c user.email=t@t -c user.name=t commit -qm init && git push -q origin main )
printf 'BASE_BRANCH="main"\n' > "$T/src/demo/.team.conf"
echo "demo  me/demo  $T/src/demo" > "$T/repos.conf"

"$F" start "Spend demo" --repos demo --budget 2x >/dev/null 2>&1; eq "$?" 1 "bad budget refused"
id="$("$F" start "Spend demo" --repos demo --budget 10k)"; eq "$?" 0 "start with budget"
eq "$("$F" budget "$id")" "budget 10000" "budget stored from start"
eq "$("$F" budget "$id" 1.5M)" "budget 1500000" "budget set with M suffix"
"$F" budget "$id" 20k >/dev/null

out="$("$F" spend "$id")"; echo "$out" | grep -q "^total 0 of budget 20k" && ok || bad "no transcripts → zero: $out"

key="$(printf '%s' "$FACTORY_RUNS_DIR/$id" | sed 's#[^A-Za-z0-9]#-#g')"
msg() { printf '{"message":{"id":"%s","model":"%s","usage":{"input_tokens":%s,"cache_creation_input_tokens":%s,"cache_read_input_tokens":%s,"output_tokens":%s}}}\n' "$@"; }
mkdir -p "$T/projects/$key/s1/subagents" "$T/projects/$key-demo" "$T/projects/${key}0"
{ msg m1 fable 10 1000 5000 200; msg m1 fable 10 1000 5000 200; echo '{"type":"user"}'; msg m2 fable 5 0 10000 100; } > "$T/projects/$key/s1.jsonl"
msg m3 haiku 1 300 0 50 > "$T/projects/$key/s1/subagents/agent-a.jsonl"
msg m4 opus 2 500 1000 400 > "$T/projects/$key-demo/s2.jsonl"
msg m5 opus 999 999999 0 999 > "$T/projects/${key}0/other.jsonl"
out="$("$F" spend "$id")"
echo "$out" | grep -qE '^fable +15 +1000 +15000 +300 +2815$' && ok || bad "fable row: each message once, cache reads at a tenth: $out"
echo "$out" | grep -qE '^haiku +1 +300 +0 +50 +351$' && ok || bad "sub-agent transcript counted: $out"
echo "$out" | grep -qE '^opus +2 +500 +1000 +400 +1002$' && ok || bad "worktree session counted, other run excluded: $out"
echo "$out" | grep -q "^total 4k of budget 20k (20%)" && ok || bad "total vs budget: $out"
echo "$("$F" status "$id")" | grep -q "^spend: 4k of 20k (20%)" && ok || bad "status shows spend"

out="$("$F" wait "$id" --timeout 1 2>/dev/null)"; echo "$out" | grep -q "^BUDGET" && bad "no budget event under 80%: $out" || ok
"$F" budget "$id" 5k >/dev/null
out="$("$F" wait "$id" --timeout 1 2>/dev/null)"; echo "$out" | grep -q "^BUDGET 83% 4k of 5k" && ok || bad "BUDGET at 80%: $out"
"$F" budget "$id" 4k >/dev/null
out="$("$F" wait "$id" --timeout 1 2>/dev/null)"; echo "$out" | grep -q "^BUDGET 104%" && ok || bad "BUDGET at 100%: $out"
out="$("$F" spend "$id")"; echo "$out" | grep -q "^OVER BUDGET" && ok || bad "spend says over budget"

printf '# brief\n' > "$FACTORY_RUNS_DIR/$id/brief.md"
out="$("$F" lead "$id" --effort low --dry-run)"; echo "$out" | grep -q "^LAUNCH: cmux claude-teams --model opus --effort low$" && ok || bad "lead launch carries effort: $(echo "$out" | tail -1)"
out="$("$F" lead "$id" --dry-run)"; echo "$out" | grep -q "^LAUNCH: cmux claude-teams --model opus$" && ok || bad "no effort flag by default"
"$F" lead "$id" --effort huge --dry-run >/dev/null 2>&1; eq "$?" 1 "unknown effort refused"
finish
