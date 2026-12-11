# Repo aliases (repos.conf), per-repo .team.conf, worktrees.
repo_field() {
  local alias="$1" col="$2" line
  line="$(grep -E "^[[:space:]]*$alias[[:space:]]" "$REPOS_CONF" | head -1)" || true
  [ -n "$line" ] || die "unknown repo alias '$alias' (see $REPOS_CONF)"
  echo "$line" | awk -v c="$col" '{print $c}' | sed "s|^~|$HOME|"
}
load_team_conf() {
  BASE_BRANCH=development; TEST_CMD=""; LINT_CMD=""; FOCUS_TEST_CMD=""; DONE_CMD=""; STANDARDS_DOCS=""; REPO_NOTES=""; DEPENDS_ON=""
  [ -f "$1/.team.conf" ] && . "$1/.team.conf"
  return 0
}
slugify() { echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | cut -c1-40 | sed -E 's/-+$//'; }
repo_busy() {
  local alias="$1" f
  for f in "$RUNS_DIR"/*/state.json; do
    [ -f "$f" ] || continue
    jq -e --arg a "$alias" '.status != "closed" and (.repos | has($a))' "$f" >/dev/null && { jq -r .id "$f"; return 0; }
  done
  return 1
}

cmd_start() {
  local task="${1:-}"; [ -n "$task" ] || die 'usage: factory start "<task>" --repos a,b [--slug s]'; shift
  local slug="" repos="" budget=""
  while [ $# -gt 0 ]; do case "$1" in --slug) slug="$2"; shift 2;; --repos) repos="$2"; shift 2;; --budget) budget="$(parse_tokens "$2")"; shift 2;; *) die "unknown option $1";; esac; done
  [ -n "$repos" ] || die "--repos is required"
  slug="$(slugify "${slug:-$task}")"; [ -n "$slug" ] || die "empty slug"
  local a busy
  for a in $(echo "$repos" | tr ',' ' '); do repo_field "$a" 3 >/dev/null; busy="$(repo_busy "$a")" && die "repo busy: $a is in live run $busy"; done
  local id; id="$(date +%Y%m%d-%H%M)-$slug"
  local dir="$RUNS_DIR/$id"; [ -e "$dir" ] && die "run $id exists"
  mkdir -p "$dir/handoffs" "$dir/inbox" "$dir/gates"
  jq -n --arg id "$id" --arg slug "$slug" --arg task "$task" --arg dir "$dir" \
    '{id:$id, slug:$slug, task:$task, dir:$dir, status:"live", created:(now|todate), repos:{}, gates:{}, db:null}' > "$dir/state.json"
  [ -n "$budget" ] && st_set "$id" '.budget = $b' --argjson b "$budget"
  for a in $(echo "$repos" | tr ',' ' '); do add_repo "$id" "$a"; done
  write_run_settings "$id"
  echo "$id"
}

add_repo() {
  local id="$1" alias="$2" dir src slug base dst branch
  dir="$(run_dir "$id")"; slug="$(st "$id" .slug)"
  [ "$(st "$id" ".repos | has(\"$alias\")")" = true ] && return 0
  src="$(repo_field "$alias" 3)"; [ -d "$src/.git" ] || [ -f "$src/.git" ] || die "$alias: no git checkout at $src"
  load_team_conf "$src"; base="$BASE_BRANCH"
  branch="factory/$slug"; dst="$dir/$alias"
  git -C "$src" rev-parse --verify -q "refs/heads/$branch" >/dev/null && die "$alias: branch $branch already exists"
  git -C "$src" fetch -q origin "$base" || die "$alias: fetch origin $base failed"
  git -C "$src" worktree add -q -b "$branch" "$dst" "origin/$base" >/dev/null 2>&1 || die "$alias: worktree add failed"
  git -C "$dst" branch -q --unset-upstream 2>/dev/null || true
  [ -f "$src/.team.conf" ] && cp "$src/.team.conf" "$dst/.team.conf"
  if [ -f "$src/.claude/settings.local.json" ]; then mkdir -p "$dst/.claude"; cp "$src/.claude/settings.local.json" "$dst/.claude/settings.local.json"; fi
  mkdir -p "$dir/handoffs/$alias" "$dir/gates/$alias"
  st_set "$id" '.repos[$a] = {src:$src, worktree:$dst, branch:$b, base:$base, slug:$gh} | .gates[$a] = []' \
    --arg a "$alias" --arg src "$src" --arg dst "$dst" --arg b "$branch" --arg base "$base" --arg gh "$(repo_field "$alias" 2)"
}

cmd_add_repo() { [ $# -eq 2 ] || die "usage: factory add-repo <id> <alias>"; local b; b="$(repo_busy "$2")" && [ "$b" != "$1" ] && die "repo busy: $2 is in live run $b"; add_repo "$1" "$2"; write_run_settings "$1"; cmd_path "$1" "$2"; }
cmd_path() { if [ -n "${2:-}" ]; then st "$1" ".repos[\"$2\"].worktree // error(\"no repo $2 in run\")"; else run_dir "$1"; fi; }

cmd_status() {
  if [ -z "${1:-}" ]; then
    local f; for f in "$RUNS_DIR"/*/state.json; do [ -f "$f" ] && jq -r '"\(.id)\t\(.status)\t\(.repos|keys|join(","))\t\(.task|.[0:70])"' "$f"; done; return 0
  fi
  local id="$1"
  st "$id" '"run \(.id) [\(.status)]\ntask: \(.task)\ndb: \(.db.url // "none")"'
  local spent budget; spent="$(run_spend "$id")"; budget="$(st "$id" '.budget // 0')"
  if [ "$budget" -gt 0 ]; then echo "spend: $(human_tokens "$spent") of $(human_tokens "$budget") ($(( spent * 100 / budget ))%)"; else echo "spend: $(human_tokens "$spent") (no budget)"; fi
  st "$id" 'if (.leads // {}) == {} then "lead: \(.lead_surface // "not started")" else "leads: \(.leads | to_entries | map("\(.key)=\(.value.surface)") | join("  "))" end'
  local a; for a in $(run_aliases "$id"); do
    st "$id" ".gates[\"$a\"] as \$g | \"  $a  branch \(.repos[\"$a\"].branch)  gates: \((\$g|length)) run, last: \((\$g|last) // {} | \"\(.kind // \"-\") \(if .exit == 0 then \"PASS\" elif .exit == null then \"-\" else \"FAIL\" end)\")\""
  done
}
