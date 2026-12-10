# Gates: the factory runs each repo's own checks itself and records exit code + failure signature.
changed_tests() {
  local wt="$1" files="$2"
  if [ -f "$wt/go.mod" ]; then
    printf '%s\n' $files | { grep -E '\.go$' || true; } | while read -r f; do d="$(dirname "$f")"; [ -d "$wt/$d" ] && { [ "$d" = . ] && echo "." || echo "./$d"; }; done | sort -u | tr '\n' ' '
  else
    printf '%s\n' $files | { grep -E '(^|/)test_[^/]*\.py$|_test\.py$|\.(test|spec)\.[cm]?[jt]sx?$|(^|/)__tests__/' || true; } | while read -r f; do [ -f "$wt/$f" ] && echo "$f"; done | tr '\n' ' '
  fi
}
failure_sig() {
  local log="$1" lines
  lines="$( { grep -E 'FAILED |--- FAIL|^E   |Error|error:|FAIL:' "$log" || true; } | sed -E 's/0x[0-9a-fA-F]+//g; s/[0-9]+(\.[0-9]+)?s\b//g; s/[0-9]+//g' | sort -u)"
  [ -n "$lines" ] || lines="$(tail -20 "$log" | sed -E 's/[0-9]+//g')"
  printf '%s' "$lines" | shasum | cut -c1-8
}
db_url_for_repo() {
  if [ -n "${DB_URL_SCHEME:-}" ]; then echo "$DB_URL_SCHEME://${1#*://}"; else echo "$1"; fi
}
cmd_gate() {
  [ $# -eq 3 ] || die "usage: factory gate <id> <alias> quick|full"
  local id="$1" alias="$2" kind="$3" dir wt base mb n log cmd ec sig prev
  case "$kind" in quick|full) ;; *) die "kind must be quick or full";; esac
  dir="$(run_dir "$id")"; wt="$(cmd_path "$id" "$alias")"; base="$(st "$id" ".repos[\"$alias\"].base")"
  load_team_conf "$wt"
  mb="$(git -C "$wt" merge-base HEAD "origin/$base")"
  CHANGED_FILES="$( { git -C "$wt" diff --name-only "$mb"; git -C "$wt" ls-files --others --exclude-standard; } | { grep -vE '^\.(team\.conf|claude/)' || true; } | sort -u | tr '\n' ' ')"
  CHANGED_TESTS="$(changed_tests "$wt" "$CHANGED_FILES")"
  export CHANGED_FILES CHANGED_TESTS
  local dburl; dburl="$(st "$id" '.db.url // ""')"; [ -n "$dburl" ] && export POSTGRES_DB_URL="$(db_url_for_repo "$dburl")"
  n=$(( $(st "$id" ".gates[\"$alias\"] | length") + 1 ))
  log="$dir/gates/$alias/$n-$kind.log"
  if [ "$kind" = quick ]; then
    if [ -n "$FOCUS_TEST_CMD" ] && [ -z "${CHANGED_TESTS// /}" ] && printf '%s' "$FOCUS_TEST_CMD" | grep -q 'CHANGED_TESTS'; then
      echo "NO_FOCUSED_TESTS: no changed test files in $alias (every change needs a test)" > "$log"; ec=1
    else
      cmd="${LINT_CMD:-true}${FOCUS_TEST_CMD:+ && $FOCUS_TEST_CMD}"
    fi
  else
    cmd="${DONE_CMD:-${LINT_CMD:-true} && ${TEST_CMD:-true}}"
  fi
  if [ -z "${ec:-}" ]; then
    { echo "\$ $cmd"; echo "CHANGED_TESTS=$CHANGED_TESTS"; } > "$log"
    set +e; (cd "$wt" && bash -c "$cmd") >> "$log" 2>&1; ec=$?; set -e
  fi
  local head; head="$(git -C "$wt" rev-parse HEAD)"
  local dirty=false; [ -n "$(git -C "$wt" status --porcelain -- . ':!.team.conf' ':!.claude' 2>/dev/null)" ] && dirty=true
  if [ "$ec" -eq 0 ]; then sig=""; else
    if grep -q '^NO_FOCUSED_TESTS' "$log"; then sig=NO_FOCUSED_TESTS; else sig="$(failure_sig "$log")"; fi
  fi
  prev="$(st "$id" ".gates[\"$alias\"] | map(select(.exit != 0 and .sig == \"$sig\" and .kind == \"$kind\")) | first | .n // empty")"
  st_set "$id" '.gates[$a] += [{n:$n, kind:$k, exit:$e, sig:$s, head:$h, dirty:$d, log:$l, at:(now|todate)}]' \
    --arg a "$alias" --argjson n "$n" --arg k "$kind" --argjson e "$ec" --arg s "$sig" --arg h "$head" --argjson d "$dirty" --arg l "$log"
  if [ "$ec" -eq 0 ]; then echo "PASS $alias $kind (log $log)"; return 0; fi
  if [ -n "$prev" ] && [ "$sig" != "" ]; then echo "FAIL SAME_FAILURE sig=$sig (also gate $prev) $alias $kind — escalate (log $log)"
  else echo "FAIL sig=$sig $alias $kind (log $log)"; fi
  tail -25 "$log"; return 1
}
