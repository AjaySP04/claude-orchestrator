# Team lead launch and pane watching (cmux).
classify_screen() {
  local t; t="$(cat)"
  if printf '%s' "$t" | tail -25 | grep -Eqi 'Do you want to|❯ *1\. *Yes|\(y/n\)|trust this folder|Allow .*\?|Press Enter to continue|Would you like to'; then echo WAITING
  elif printf '%s' "$t" | tail -8 | grep -Eqi 'esc to interrupt|Running…|thinking'; then echo WORKING
  else echo IDLE; fi
}
PLACEHOLDER_MIN_AGE="${PLACEHOLDER_MIN_AGE:-60}"
is_placeholder_pane() {
  local title="$1" t; t="$(cat)"
  [ "$title" = cat ] || return 1
  printf '%s' "$t" | grep -Eq '(^|❯ *)cat[[:space:]]*$' || return 1
  ! printf '%s' "$t" | grep -Eq '⏺|✻|✶|esc to interrupt|Claude Code|bypass permissions|auto mode|@[A-Za-z0-9-]+ ─'
}
close_placeholder() {
  local id="$1" ws="$2" ref="$3"
  cmux close-surface --workspace "$ws" --surface "$ref" --force >/dev/null 2>&1 || return 1
  echo "$(date +%s) $ref" >> "$(run_dir "$id")/.swept"
}
cmd_close_pane() {
  local id="$1" name="${2:-}" ws ref title n=0
  [ -n "$name" ] || die "usage: factory close-pane <id> <teammate-name>"
  ws="$(st "$id" '.workspace // empty')"; [ -n "$ws" ] || die "no lead started for $id yet"
  case "$name" in *lead*) die "refusing to close a lead pane";; esac
  while IFS=$'\t' read -r ref title; do
    [ "$title" = "$name" ] || continue
    cmux close-surface --workspace "$ws" --surface "$ref" --force >/dev/null 2>&1 && { echo "closed $ref ($name)"; n=$((n+1)); }
  done < <(run_surfaces "$id")
  [ "$n" -gt 0 ] || echo "no pane titled $name"
}
cmd_sweep() {
  local id="$1" ws ref title n=0
  ws="$(st "$id" '.workspace // empty')"; [ -n "$ws" ] || die "no lead started for $id yet"
  while IFS=$'\t' read -r ref title; do
    if cmux read-screen --workspace "$ws" --surface "$ref" --lines 40 2>/dev/null | is_placeholder_pane "$title"; then
      close_placeholder "$id" "$ws" "$ref" && { echo "closed $ref (idle shell running cat)"; n=$((n+1)); }
    fi
  done < <(run_surfaces "$id")
  echo "swept $n pane(s)"
}
run_surfaces() {
  local id="$1" ws me
  ws="$(st "$id" '.workspace // empty')"; [ -n "$ws" ] || die "no lead started for $id yet"
  me="$(st "$id" '.orchestrator_surface // ""')"
  cmux tree --workspace "$ws" --json | jq -r --arg me "$me" '[.. | objects | select((.ref? // "") | tostring | startswith("surface:"))] | .[] | select(.ref != $me) | "\(.ref)\t\(.title)"'
}
cmd_panes() {
  local id="$1" ws ref title scr
  ws="$(st "$id" .workspace)"
  run_surfaces "$id" | while IFS=$'\t' read -r ref title; do
    scr="$(cmux read-screen --workspace "$ws" --surface "$ref" --lines 40 2>/dev/null || true)"
    echo "== $ref  [$(printf '%s' "$scr" | classify_screen)]  $title"
    printf '%s\n' "$scr" | grep -v '^[[:space:]]*$' | grep -vE '^[─━]+$' | tail -6 | sed 's/^/   /'
  done
}
lead_files() {
  local scope="$1"
  if [ -n "$scope" ]; then echo "plan-$scope.md report-$scope.md $scope-q-"; else echo "plan.md report.md q-"; fi
}
scope_note() {
  local id="$1" scope="$2" dir others
  [ -n "$scope" ] || return 0
  dir="$(run_dir "$id")"; others="$(run_aliases "$id" | grep -vx "$scope" | tr '\n' ' ')"
  cat <<N
## Your scope: the $scope service only
This run changes several services, and each one has its own lead and its own team: developers, reviewers and QA. You lead the **$scope** team. The other services in this run (${others:-none}) have their own leads in other panes.
- Plan, staff, gate, review, QA and ship $scope only. Never edit, gate or push another service's worktree. Never spawn teammates for another service.
- The contract between the services is $dir/contract.md (endpoints, fields, codes, which service deploys first). The ORCHESTRATOR decides its content; the lead it names writes the file. Build $scope exactly to it. Change it only when the orchestrator tells you to, and never message another lead. If $scope needs a contract change, or something in another service blocks you, write an inbox question.
- When the orchestrator tells you contract.md changed, re-read it and re-plan the affected tasks.
- Readiness is \`factory check $id $scope\`. In your PR body, link the other services' PRs once they exist (\`factory status $id\`).
N
}
render_prompt() {
  local id="$1" file="$2" scope="${3:-}" dir repos brief policy aliases
  dir="$(run_dir "$id")"
  if [ -n "$scope" ]; then aliases="$scope"; else aliases="$(run_aliases "$id")"; fi
  set -- $(lead_files "$scope")
  local plan_f="$1" report_f="$2" q_prefix="$3"
  repos="$(for a in $aliases; do
    wt="$(cmd_path "$id" "$a")"; load_team_conf "$wt"
    printf -- '- %s (%s) worktree %s, branch %s, base %s\n  standards: %s\n  repo notes: %s\n  gates: factory gate %s %s quick|full\n' \
      "$a" "$(st "$id" ".repos[\"$a\"].slug")" "$wt" "$(st "$id" ".repos[\"$a\"].branch")" "$BASE_BRANCH" "${STANDARDS_DOCS:-CLAUDE.md}" "${REPO_NOTES:-none}" "$id" "$a"
  done)"
  T_RUN_ID="$id" T_RUN_DIR="$dir" T_REPOS="$repos" T_PROMPTS="$FACTORY_HOME/prompts" T_SLUG="$(st "$id" .slug)" \
    T_POLICY="$(cat "$FACTORY_HOME/prompts/model-policy.md")" T_ALIASES="$(all_aliases | tr '\n' ' ')" \
    T_ISSUE="$(issue_step)" T_NOTES="$(house_notes)" \
    T_PLAN="$plan_f" T_REPORT="$report_f" T_QP="$q_prefix" T_SCOPE="$(scope_note "$id" "$scope")" T_CHECK="factory check $id${scope:+ $scope}" \
    perl -pe 's/\{\{RUN_ID\}\}/$ENV{T_RUN_ID}/g; s/\{\{RUN_DIR\}\}/$ENV{T_RUN_DIR}/g; s/\{\{REPOS\}\}/$ENV{T_REPOS}/g; s/\{\{PROMPTS_DIR\}\}/$ENV{T_PROMPTS}/g; s/\{\{SLUG\}\}/$ENV{T_SLUG}/g; s/\{\{MODEL_POLICY\}\}/$ENV{T_POLICY}/g; s/\{\{ALIASES\}\}/$ENV{T_ALIASES}/g; s/\{\{ISSUE_STEP\}\}/$ENV{T_ISSUE}/g; s/\{\{HOUSE_NOTES\}\}/$ENV{T_NOTES}/g; s/\{\{PLAN_FILE\}\}/$ENV{T_PLAN}/g; s/\{\{REPORT_FILE\}\}/$ENV{T_REPORT}/g; s/\{\{Q_PREFIX\}\}/$ENV{T_QP}/g; s/\{\{SCOPE\}\}/$ENV{T_SCOPE}/g; s/\{\{CHECK\}\}/$ENV{T_CHECK}/g' "$file"
}
start_prompt_unsent() { grep -Eq '^❯ +Start run '; }
submit_start_prompt() {
  local ws="$1" ref="$2" i
  for i in 1 2 3 4 5; do
    sleep 1
    cmux read-screen --workspace "$ws" --surface "$ref" --lines 30 2>/dev/null | start_prompt_unsent || return 0
    cmux send-key --workspace "$ws" --surface "$ref" enter >/dev/null
  done
  echo "warning: the start prompt may still be unsent in $ref; press enter there" >&2
}
cmd_lead() {
  local id="${1:-}"; shift || true; local model="$LEAD_MODEL" effort="${LEAD_EFFORT:-}" dry=0 scope="" task="" resume=0
  while [ $# -gt 0 ]; do case "$1" in --model) model="$2"; shift 2;; --effort) effort="$2"; shift 2;; --repo) scope="$2"; shift 2;; --task) task="$2"; shift 2;; --resume) resume=1; shift;; --dry-run) dry=1; shift;; *) die "unknown option $1";; esac; done
  local dir; dir="$(run_dir "$id")"
  if [ "$resume" = 1 ]; then
    [ -f "$dir/brief.md" ] || die "--resume needs $dir/brief.md (nothing to resume; start without --resume)"
  else
    [ -f "$dir/brief.md" ] || [ -n "$task" ] || die "pass --task \"<ticket link or task text + what triage found>\" (the lead writes brief.md)"
  fi
  [ -n "$task" ] && printf '%s\n' "$task" > "$dir/task.txt"
  if [ -n "$scope" ]; then
    run_aliases "$id" | grep -qx "$scope" || die "$scope is not a repo of run $id"
  fi
  local tag="lead${scope:+ $scope}" pfile="$dir/lead${scope:+-$scope}.prompt"
  set -- $(lead_files "$scope"); local plan_f="$1"
  render_prompt "$id" "$FACTORY_HOME/prompts/lead.md" "$scope" > "$pfile"
  local start
  if [ "$resume" = 1 ]; then
    start="Start run $id${scope:+ for the $scope service} (RESUME): do not redo discovery and do not rewrite brief.md or discovery.md (append to them only). Read $dir/brief.md, $dir/discovery.md if it exists, $dir/$plan_f${scope:+, $dir/contract.md if it exists}, ${task:+$dir/task.txt (resume notes), }factory status $id and the newest inbox and handoff files. Continue at the phase and ticket the plan's status lines show; if the owner already signed off, that is Phase 3 or later."
  else
    start="Start run $id${scope:+ for the $scope service}: Phase 1, Discovery. The task is in $dir/task.txt (and $dir/brief.md if it exists${scope:+; $dir/contract.md if it exists}). Write brief.md and discovery.md, report # DISCOVERY in the inbox and stop."
  fi
  case "$effort" in ''|low|medium|high|xhigh|max) ;; *) die "--effort must be low, medium, high, xhigh or max";; esac
  local flags="--model $model${effort:+ --effort $effort}"
  if [ "$dry" = 1 ]; then cat "$pfile"; printf '\nSTART: %s\nLAUNCH: cmux claude-teams %s\n' "$start" "$flags"; return 0; fi
  [ -n "${CMUX_SURFACE_ID:-}" ] || die "run inside cmux"
  local launch="cd '$dir' && export PATH='$FACTORY_HOME/bin':\$PATH FACTORY_RUN='$id' && printf '\\033]0;$id $tag\\007' && cmux claude-teams $flags --append-system-prompt \"\$(cat '$pfile')\""
  local out ref ws
  out="$(cmux new-split right --command "$launch")"
  ref="$(printf '%s' "$out" | grep -oE 'surface:[0-9]+' | head -1)"; ws="$(printf '%s' "$out" | grep -oE 'workspace:[0-9]+' | head -1)"
  [ -n "$ref" ] || die "could not start the lead split: $out"
  local me; me="$(cmux tree --json | jq -r '.caller.surface_ref')"
  if [ -n "$scope" ]; then
    st_set "$id" '.leads[$s]={surface:$r, model:$mo} | .workspace=$w | .orchestrator_surface=(.orchestrator_surface // $m)' --arg s "$scope" --arg r "$ref" --arg w "$ws" --arg m "$me" --arg mo "$model"
  else
    st_set "$id" '.lead_surface=$r | .workspace=$w | .orchestrator_surface=$m | .lead_model=$mo' --arg r "$ref" --arg w "$ws" --arg m "$me" --arg mo "$model"
  fi
  local i scr ready=0
  for i in $(seq 1 45); do
    sleep 2; scr="$(cmux read-screen --workspace "$ws" --surface "$ref" --lines 30 2>/dev/null || true)"
    if printf '%s' "$scr" | grep -qi 'trust this folder'; then
      if printf '%s' "$scr" | grep -E '❯' | grep -qi 'yes'; then cmux send-key --workspace "$ws" --surface "$ref" enter >/dev/null
      else cmux send-key --workspace "$ws" --surface "$ref" up >/dev/null; fi
      continue
    fi
    printf '%s' "$scr" | grep -Eq '^❯|^> ' && { ready=1; break; }
    printf '%s' "$scr" | grep -q '⏵⏵\|? for shortcuts' && { ready=1; break; }
  done
  [ "$ready" = 1 ] || echo "warning: lead prompt not detected yet; check pane $ref" >&2
  cmux send --workspace "$ws" --surface "$ref" "$start" >/dev/null
  sleep 0.5; cmux send-key --workspace "$ws" --surface "$ref" enter >/dev/null
  submit_start_prompt "$ws" "$ref"
  cmux rename-tab --surface "$ref" "$id $tag" >/dev/null 2>&1 || true
  local verb=started; [ "$resume" = 1 ] && verb=resumed
  echo "$tag $verb in $ref ($ws), model $model${effort:+, effort $effort}"
}
cmd_wait() {
  local id="$1"; shift; local timeout=1500
  while [ $# -gt 0 ]; do case "$1" in --timeout) timeout="$2"; shift 2;; *) die "unknown option $1";; esac; done
  local dir ws start now f ref title scr h seen="$(run_dir "$id")/.seen"
  dir="$(run_dir "$id")"; ws="$(st "$id" .workspace)"; touch "$seen"
  local hashes="$dir/.hashes"; : > "$hashes.new"; [ -f "$hashes" ] || : > "$hashes"
  start=$(date +%s); local last_change=$start last_budget=0
  while :; do
    if [ $(( $(date +%s) - last_budget )) -ge 60 ]; then last_budget=$(date +%s); budget_event "$id" "$seen" && return 0; fi
    for f in "$dir"/inbox/*q-*.md; do [ -f "$f" ] || continue; grep -qxF "$f" "$seen" || { echo "$f" >> "$seen"; echo "QUESTION $f"; return 0; }; done
    for f in "$dir"/report*.md; do [ -f "$f" ] || continue; local rm; rm="report:$(basename "$f"):$(shasum "$f" | cut -c1-12)"; grep -qxF "$rm" "$seen" || { echo "$rm" >> "$seen"; echo "REPORT $f"; return 0; }; done
    while IFS=$'\t' read -r ref title; do
      scr="$(cmux read-screen --workspace "$ws" --surface "$ref" --lines 40 2>/dev/null || true)"
      h="$(printf '%s' "$scr" | shasum | cut -c1-12)"
      if printf '%s' "$scr" | is_placeholder_pane "$title"; then
        local born; born="$(grep "^$ref " "$hashes" | awk '{print $3}' || true)"
        if [ -n "$born" ] && grep -qx "$ref $h.*" "$hashes" && [ $(( $(date +%s) - born )) -ge "$PLACEHOLDER_MIN_AGE" ]; then
          close_placeholder "$id" "$ws" "$ref" || true; continue
        fi
      fi
      if ! grep -qx "$ref $h.*" "$hashes"; then
        grep -v "^$ref " "$hashes" > "$hashes.new" || true; echo "$ref $h $(date +%s)" >> "$hashes.new"; mv "$hashes.new" "$hashes"; last_change=$(date +%s)
      elif [ "$(printf '%s' "$scr" | classify_screen)" = WAITING ]; then
        local since; since="$(grep "^$ref " "$hashes" | awk '{print $3}' || true)"
        if [ $(( $(date +%s) - since )) -ge 20 ] && ! grep -qxF "wait:$ref:$h" "$seen"; then
          echo "wait:$ref:$h" >> "$seen"; echo "WAITING $ref $title"; printf '%s\n' "$scr" | grep -v '^[[:space:]]*$' | tail -15; return 0
        fi
      fi
    done < <(run_surfaces "$id")
    now=$(date +%s)
    [ $((now - last_change)) -ge 900 ] && { echo "STALL no pane changed for 15 min"; return 0; }
    [ $((now - start)) -ge "$timeout" ] && { echo "TIMEOUT"; return 0; }
    sleep 5
  done
}

all_aliases() { [ -f "$REPOS_CONF" ] && grep -vE '^[[:space:]]*(#|$)' "$REPOS_CONF" | awk '{print $1}'; return 0; }
issue_step() {
  if [ -n "$GH_PROJECT" ]; then echo "\`gh issue create\`, then \`gh project item-add ${GH_PROJECT#*/} --owner ${GH_PROJECT%%/*} --url <issue>\`"
  else echo "\`gh issue create\`"; fi
}
house_notes() { [ -f "$CONFIG_DIR/notes.md" ] && cat "$CONFIG_DIR/notes.md" || echo "(none)"; }
