# Token spend: read from Claude Code's own session transcripts (every session and sub-agent whose cwd is the run folder or
# one of its worktrees), never from pane screens or agents' estimates.
# spend = input + cache writes + output + cache reads / 10: cache reads cost about a tenth of fresh input, so this tracks
# what a run really costs. Each message counts once (transcripts repeat a message's usage while it streams).
claude_projects_dir() { echo "${FACTORY_CLAUDE_PROJECTS:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects}"; }
run_transcripts() {
  local root key d
  root="$(claude_projects_dir)"; key="$(printf '%s' "$(run_dir "$1")" | sed 's#[^A-Za-z0-9]#-#g')"
  [ -d "$root" ] || return 0
  for d in "$root/$key" "$root/$key"-*; do [ -d "$d" ] && find "$d" -name '*.jsonl'; done
  return 0
}
spend_rows() {
  local files; files="$(run_transcripts "$1")"
  [ -n "$files" ] || { echo '[]'; return 0; }
  printf '%s\n' "$files" | while IFS= read -r f; do cat "$f"; done \
    | jq -c 'select(.message.usage? and .message.id?) | {id: .message.id, m: (.message.model // "unknown"), u: .message.usage}' 2>/dev/null \
    | jq -s 'unique_by(.id) | group_by(.m) | map({model: .[0].m,
        input: (map(.u.input_tokens // 0) | add), cache_write: (map(.u.cache_creation_input_tokens // 0) | add),
        cache_read: (map(.u.cache_read_input_tokens // 0) | add), output: (map(.u.output_tokens // 0) | add)})
        | map(. + {spend: (.input + .cache_write + .output + ((.cache_read / 10) | floor))})'
}
run_spend() { spend_rows "$1" | jq '[.[].spend] | add // 0'; }
parse_tokens() {
  case "$1" in
    *[mM]) awk -v n="${1%[mM]}" 'BEGIN { printf "%d", n * 1000000 }';;
    *[kK]) awk -v n="${1%[kK]}" 'BEGIN { printf "%d", n * 1000 }';;
    *[!0-9]*|'') die "not a token count: '$1' (e.g. 800k, 1M, 250000)";;
    *) echo "$1";;
  esac
}
human_tokens() { awk -v n="$1" 'BEGIN { if (n >= 1000000) printf "%.2fM", n / 1000000; else if (n >= 1000) printf "%dk", n / 1000; else printf "%d", n }'; }
cmd_budget() {
  [ $# -ge 1 ] || die "usage: factory budget <id> [<tokens>]"
  local id="$1"; run_dir "$id" >/dev/null
  if [ -n "${2:-}" ]; then st_set "$id" '.budget = $b' --argjson b "$(parse_tokens "$2")"; fi
  st "$id" 'if .budget then "budget \(.budget)" else "no budget set" end'
}
cmd_spend() {
  [ $# -eq 1 ] || die "usage: factory spend <id>"
  local id="$1" rows total budget
  run_dir "$id" >/dev/null
  rows="$(spend_rows "$id")"; total="$(printf '%s' "$rows" | jq '[.[].spend] | add // 0')"; budget="$(st "$id" '.budget // 0')"
  printf '%-22s %10s %12s %12s %10s %10s\n' model input cache-write cache-read output spend
  printf '%s' "$rows" | jq -r '.[] | [.model, .input, .cache_write, .cache_read, .output, .spend] | @tsv' \
    | while IFS=$'\t' read -r m i w r o s; do printf '%-22s %10s %12s %12s %10s %10s\n' "$m" "$i" "$w" "$r" "$o" "$s"; done
  if [ "$budget" -gt 0 ]; then
    echo "total $(human_tokens "$total") of budget $(human_tokens "$budget") ($(( total * 100 / budget ))%)"
    [ "$total" -le "$budget" ] || echo "OVER BUDGET"
  else
    echo "total $(human_tokens "$total") (no budget: factory budget $id <tokens>)"
  fi
}
budget_event() {
  local id="$1" seen="$2" budget total pct mark
  budget="$(st "$id" '.budget // 0')"; [ "$budget" -gt 0 ] || return 1
  total="$(run_spend "$id")"; pct=$(( total * 100 / budget ))
  if [ "$pct" -ge 100 ]; then mark=100; elif [ "$pct" -ge 80 ]; then mark=80; else return 1; fi
  grep -qxF "budget:$mark" "$seen" && return 1
  echo "budget:$mark" >> "$seen"; [ "$mark" = 100 ] && echo "budget:80" >> "$seen"
  echo "BUDGET $pct% $(human_tokens "$total") of $(human_tokens "$budget")"
}
