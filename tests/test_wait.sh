#!/usr/bin/env bash
# factory wait over a stubbed cmux: a leftover `cat` pane seen for the first time does not crash the wait,
# it is closed once it has sat unchanged, a named teammate is never closed, and the wait ends on TIMEOUT.
cd "$(dirname "$0")/.."; . tests/lib.sh
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export FACTORY_CONFIG_DIR="$T/cfg" FACTORY_RUNS_DIR="$T/runs" FACTORY_REPOS_CONF="$T/repos.conf" FACTORY_REPOS_ROOT="$T/src" FACTORY_NO_PUSH=1
F="$PWD/bin/factory"
git init -q --bare -b development "$T/o.git"; git clone -q "$T/o.git" "$T/src/demo" 2>/dev/null
( cd "$T/src/demo" && git checkout -q -b development && echo x > a.py && git add a.py && git -c user.email=t@t -c user.name=t commit -qm init && git push -q origin development )
printf 'BASE_BRANCH="development"\nLINT_CMD="true"\nTEST_CMD="true"\n' > "$T/src/demo/.team.conf"
echo "demo  me/demo  $T/src/demo" > "$T/repos.conf"
id="$("$F" start "Wait test" --repos demo)"
S="$FACTORY_RUNS_DIR/$id/state.json"; jq '.workspace="workspace:1" | .orchestrator_surface="surface:9"' "$S" > "$S.t" && mv "$S.t" "$S"
mkdir -p "$T/bin"; cat > "$T/bin/cmux" <<'C'
#!/usr/bin/env bash
case "$1" in
  tree) echo '{"surfaces":[{"ref":"surface:2","title":"cat"},{"ref":"surface:3","title":"demo-dev-1"}]}';;
  read-screen) case "$*" in *surface:2*) printf 'Last login: x\n❯ cat\n';; *) printf '⏺ Done.\n❯ \n';; esac;;
  close-surface) echo "$*" >> "$CMUX_LOG";;
esac
C
chmod +x "$T/bin/cmux"
out="$(CMUX_LOG="$T/closed.log" PLACEHOLDER_MIN_AGE=0 PATH="$T/bin:$PATH" "$F" wait "$id" --timeout 12)"; ec=$?
eq "$ec" 0 "wait exits cleanly with a cat pane present"
eq "$out" TIMEOUT "wait ends on TIMEOUT"
grep -q "surface:2" "$T/closed.log" 2>/dev/null && ok || bad "leftover cat pane closed"
grep -q "surface:3" "$T/closed.log" 2>/dev/null && bad "named teammate must not be closed" || ok
grep -q -- "--force" "$T/closed.log" 2>/dev/null && ok || bad "cat pane closed with --force"
out="$(CMUX_LOG="$T/closed2.log" PATH="$T/bin:$PATH" "$F" close-pane "$id" demo-dev-1)"
echo "$out" | grep -q "closed surface:3" && ok || bad "close-pane closes the named teammate: $out"
grep -q -- "surface:3.*--force\|--force.*surface:3" "$T/closed2.log" && ok || bad "close-pane forces the close"
PATH="$T/bin:$PATH" "$F" close-pane "$id" "x lead" >/dev/null 2>&1; eq "$?" 1 "close-pane refuses a lead pane"
finish
