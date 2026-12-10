# Readiness: computed from recorded state and files, never from an agent's word.
verdict_of() { [ -f "$1" ] && head -1 "$1" | tr -d '#*' | awk '{print toupper($NF)}' || echo MISSING; }
cmd_check() {
  local id="$1" only="${2:-}" reasons="" changed=0 a wt base head last v pushed pr
  [ -z "$only" ] || run_aliases "$id" | grep -qx "$only" || die "$only is not a repo of run $id"
  for a in $(run_aliases "$id"); do
    [ -z "$only" ] || [ "$a" = "$only" ] || continue
    wt="$(cmd_path "$id" "$a")"; base="$(st "$id" ".repos[\"$a\"].base")"
    head="$(git -C "$wt" rev-parse HEAD)"
    [ "$(git -C "$wt" rev-list --count "origin/$base..HEAD")" -gt 0 ] || { echo "$a: no commits (not part of the change)"; continue; }
    changed=$((changed+1)); local r=""
    [ -z "$(git -C "$wt" status --porcelain -- . ':!.team.conf' ':!.claude')" ] || r+=" uncommitted-changes"
    last="$(st "$id" ".gates[\"$a\"] | map(select(.kind==\"full\")) | last // {} | \"\(.exit // \"none\") \(.head // \"\")\"")"
    [ "${last%% *}" = 0 ] && [ "${last#* }" = "$head" ] || r+=" full-gate-not-green-on-HEAD"
    v="$(verdict_of "$(run_dir "$id")/handoffs/$a/standards-review.md")"; [ "$v" = APPROVE ] || r+=" standards-review=$v"
    v="$(verdict_of "$(run_dir "$id")/handoffs/$a/behaviour-review.md")"; [ "$v" = APPROVE ] || r+=" behaviour-review=$v"
    v="$(verdict_of "$(run_dir "$id")/handoffs/$a/qa.md")"; [ "$v" = PASS ] || r+=" qa=$v"
    if [ -z "${FACTORY_NO_PUSH:-}" ]; then
      local br; br="$(st "$id" ".repos[\"$a\"].branch")"
      pushed="$(git -C "$wt" ls-remote --heads origin "$br" 2>/dev/null | awk '{print $1}')"
      [ "$pushed" = "$head" ] || r+=" branch-not-pushed-at-HEAD"
      pr="$(cd "$wt" && gh pr list --head "$br" --state open --json url,isDraft -q '.[0] | "\(.url) draft=\(.isDraft)"' 2>/dev/null || true)"
      [ -n "$pr" ] || r+=" no-open-PR"
      [ -n "$pr" ] && st_set "$id" '.repos[$a].pr = $p' --arg a "$a" --arg p "${pr%% *}"
    fi
    if [ -z "$r" ]; then echo "$a: ok ${pr:-}"; else echo "$a:$r"; reasons+=" $a:[${r# }]"; fi
  done
  [ "$changed" -gt 0 ] || reasons+=" no repo has commits"
  if [ -z "$reasons" ]; then echo READY; else echo "NOT READY:$reasons"; return 1; fi
}
cmd_ready() {
  local id="$1" a pr; cmd_check "$id" >/dev/null || die "run is not READY; see factory check $id"
  for a in $(run_aliases "$id"); do pr="$(st "$id" ".repos[\"$a\"].pr // empty")"; [ -n "$pr" ] && gh pr ready "$pr" && echo "ready: $pr"; done
  st_set "$id" '.status = "approved"'
}
cmd_clean() {
  local id="$1" force="${2:-}" a wt src br ws
  ws="$(st "$id" '.workspace // empty')"
  for a in $(run_aliases "$id"); do
    wt="$(cmd_path "$id" "$a")"; src="$(st "$id" ".repos[\"$a\"].src")"; br="$(st "$id" ".repos[\"$a\"].branch")"
    [ -d "$wt" ] || continue
    if [ "$force" != --force ] && [ "$(git -C "$wt" rev-list --count "origin/$(st "$id" ".repos[\"$a\"].base")..HEAD")" -gt 0 ] \
       && [ "$(git -C "$wt" ls-remote --heads origin "$br" | awk '{print $1}')" != "$(git -C "$wt" rev-parse HEAD)" ]; then
      die "$a has commits not on origin/$br; push them or use --force"
    fi
    git -C "$src" worktree remove --force "$wt" && echo "removed worktree $wt (branch $br kept)"
  done
  cmd_db down "$id" >/dev/null
  if [ -n "$ws" ]; then run_surfaces "$id" 2>/dev/null | cut -f1 | while read -r ref; do cmux close-surface --workspace "$ws" --surface "$ref" --force >/dev/null 2>&1 || true; done; fi
  st_set "$id" '.status = "closed"'; echo "run $id closed"
}
