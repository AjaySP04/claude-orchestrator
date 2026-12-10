# The run's .claude/settings.local.json: guard hook, union of the repos' allow lists, hard denies.
write_run_settings() {
  local id="$1" dir; dir="$(run_dir "$id")"
  mkdir -p "$dir/.claude"
  local allows="[]" a f
  for a in $(run_aliases "$id"); do
    f="$dir/$a/.claude/settings.local.json"
    [ -f "$f" ] && allows="$(jq -c --argjson acc "$allows" '$acc + (.permissions.allow // [])' "$f")"
  done
  write_guard_env "$dir"
  local guard="FACTORY_RUN_DIR='$dir' '$FACTORY_HOME/hooks/guard.sh'"
  jq -n --argjson allows "$allows" --arg guard "$guard" --arg id "$id" --arg dir "$dir" --arg bin "$FACTORY_HOME/bin" --arg runs "$RUNS_DIR" --arg conf "$REPOS_CONF" --arg root "$REPOS_ROOT" --arg cfg "$CONFIG_DIR" --arg nopush "${FACTORY_NO_PUSH:-}" '{
    env: ({FACTORY_RUN: $id, FACTORY_RUN_DIR: $dir, FACTORY_RUNS_DIR: $runs, FACTORY_REPOS_CONF: $conf, FACTORY_REPOS_ROOT: $root, FACTORY_CONFIG_DIR: $cfg} + (if $nopush != "" then {FACTORY_NO_PUSH: $nopush} else {} end)),
    permissions: {
      allow: ($allows + ["Bash(factory:*)", "Bash(\($bin)/factory:*)", "Bash(cmux:*)", "Bash(git push:*)", "Bash(gh pr create:*)",
                         "Bash(gh pr view:*)", "Bash(gh pr list:*)", "Bash(gh issue:*)", "Bash(gh project:*)",
                         "Bash(git fetch:*)", "Bash(git rev-parse:*)", "Bash(git merge-base:*)", "Bash(ls:*)", "Bash(cat:*)"] | unique),
      deny: ["Bash(sudo:*)", "Bash(git reset:*)", "Bash(git stash:*)", "Bash(git rebase:*)", "Bash(git clean:*)", "Bash(gh pr merge:*)"]
    },
    hooks: {PreToolUse: [
      {matcher: "Bash", hooks: [{type: "command", command: $guard}]},
      {matcher: "Edit|Write|MultiEdit|NotebookEdit", hooks: [{type: "command", command: $guard}]}
    ]}
  }' > "$dir/.claude/settings.local.json"
}

protected_paths() {
  [ -n "$REPOS_ROOT" ] && echo "$REPOS_ROOT"
  [ -f "$REPOS_CONF" ] && grep -vE '^[[:space:]]*(#|$)' "$REPOS_CONF" | awk '{print $3}' | sed "s|^~|$HOME|"
  return 0
}
write_guard_env() {
  local dir="$1"
  { printf 'FACTORY_PROTECT=%q\n' "$(protected_paths)"
    printf 'SHARED_DB_PORT=%q\n' "$SHARED_DB_PORT"
    printf 'GUARD_EXTRA_BLOCK=%q\n' "${GUARD_EXTRA_BLOCK:-}"; } > "$dir/.guard.env"
}
