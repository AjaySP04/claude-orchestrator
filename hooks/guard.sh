#!/usr/bin/env bash
# PreToolUse guard for factory teams. Exit 2 blocks the tool call; the reason goes to the agent.
# Needs FACTORY_RUN_DIR. Reads <run>/.guard.env (written by factory) for:
#   FACTORY_PROTECT       newline-separated paths agents must never change (every registered repo + REPOS_ROOT)
#   SHARED_DB_PORT        the shared local Postgres port migrations must never target (default 5432)
#   GUARD_EXTRA_BLOCK     optional extra Perl regex of commands to block (e.g. your stack's start script)
set -u
RUN="${FACTORY_RUN_DIR:?}"
[ -f "$RUN/.guard.env" ] && . "$RUN/.guard.env"
PROTECT="${FACTORY_PROTECT:-}"; DBPORT="${SHARED_DB_PORT:-5432}"; EXTRA="${GUARD_EXTRA_BLOCK:-}"
input="$(cat)"
tool="$(printf '%s' "$input" | jq -r '.tool_name // ""')"
cwd="$(printf '%s' "$input" | jq -r '.cwd // ""')"
block() { echo "factory guard: blocked — $1. Ask the team lead; the orchestrator decides." >&2; exit 2; }
under() { case "$1/" in "$2"/*) return 0;; esac; return 1; }
abspath() {
  local p="$1"
  case "$p" in "~"*) p="$HOME${p#\~}";; /*) ;; *) p="${cwd:-$PWD}/$p";; esac
  python3 -c 'import os,sys; print(os.path.normpath(sys.argv[1]))' "$p"
}
tmp_ok() { under "$1" /tmp || under "$1" /private/tmp || { [ -n "${TMPDIR:-}" ] && under "$1" "${TMPDIR%/}"; }; }

if [ "$tool" != Bash ]; then
  f="$(printf '%s' "$input" | jq -r '.tool_input.file_path // .tool_input.notebook_path // ""')"
  [ -z "$f" ] && exit 0
  p="$(abspath "$f")"
  under "$p" "$RUN" || tmp_ok "$p" || block "$tool outside the run folder ($p); the team only writes inside $RUN"
  exit 0
fi

c="$(printf '%s' "$input" | jq -r '.tool_input.command // ""')"
m() { perl -e 'my $t = shift; exit($t =~ /$ARGV[0]/ ? 0 : 1)' "$1" "$2"; }
has() { m "$c" "$1"; }

has '(^|[;&|(`[:space:]])sudo([[:space:]]|$)' && block "sudo"
has '\bgit\b[^;&|]*[[:space:]](reset|stash|rebase|clean|filter-branch|filter-repo|update-ref)\b' && block "git reset/stash/rebase/clean"
has '\bgit\b[^;&|]*[[:space:]]branch\b[^;&|]*[[:space:]](-D|--delete[[:space:]]+--force|-f)\b' && block "force-deleting branches"
has '\bgit\b[^;&|]*[[:space:]]worktree[[:space:]]+(remove|prune)' && block "removing worktrees (the orchestrator cleans up)"
has '\bgh[[:space:]]+pr[[:space:]]+(merge|ready|close)\b' && block "merging, closing or readying PRs (the user merges; the orchestrator readies)"
has '\bgh[[:space:]]+repo[[:space:]]+(delete|edit|rename|archive)\b' && block "changing the GitHub repo"
has '\bgh[[:space:]]+api\b.*(-X|--method)[[:space:]]*(DELETE|delete)' && block "gh api DELETE"
if has '\bgh[[:space:]]+pr[[:space:]]+create\b' && ! has '--draft\b'; then block "PRs must be opened with --draft"; fi
has '(^|[^[:alnum:]_.-])docker-compose\b|\bdocker[[:space:]]+(compose|rm|stop|kill|restart|system|volume|network|run|start)\b' && block "touching the local Docker stack (the orchestrator owns it)"
[ -n "$EXTRA" ] && has "$EXTRA" && block "a command your config blocks (GUARD_EXTRA_BLOCK)"
if has '\b(alembic|migrate|prisma[[:space:]]+migrate|flyway|goose|liquibase)\b' && has ":$DBPORT\\b"; then block "migrations against the shared database on :$DBPORT (use the run DB: factory db url)"; fi

while IFS= read -r seg; do
  m "$seg" '\bgit\b.*[[:space:]]push\b' || continue
  m "$seg" '(^|[[:space:]])(-f|--force|--force-with-lease|--mirror|--all|--tags|--delete|-d|--prune)\b|[[:space:]]\+' && block "force/mirror/delete push"
  m "$seg" '[[:space:]]push([[:space:]]+(-u|--set-upstream|-q|--quiet))*[[:space:]]+origin[[:space:]]+(HEAD:)?(refs/heads/)?factory/[A-Za-z0-9._/-]+[[:space:]]*$' \
    || block "push other than 'git push -u origin factory/<slug>'"
done < <(printf '%s\n' "$c" | perl -pe 's/(&&|\|\||;|\|)/\n/g')

while IFS= read -r seg; do
  m "$seg" '(^|[[:space:]])rm[[:space:]]' || continue
  m "$seg" '[[:space:]](-[a-zA-Z]*[rR][a-zA-Z]*|--recursive)\b' || continue
  args="$(printf '%s' "$seg" | sed -E 's/.*(^|[[:space:]])rm[[:space:]]+//')"
  for t in $args; do
    t="${t//\"/}"; t="${t//\'/}"
    case "$t" in -*) continue;; esac
    case "$t" in *..*|'*'|'/'|'~'|'$'*) block "rm -r on '$t'";; esac
    p="$(abspath "$t")"
    { under "$p" "$RUN" && [ "$p" != "$RUN" ]; } || tmp_ok "$p" || block "rm -r outside the run folder ($p)"
  done
done < <(printf '%s\n' "$c" | perl -pe 's/(&&|\|\||;|\|)/\n/g')

writes='\bgit\b[^;&|]*[[:space:]](commit|add|checkout|switch|merge|restore|push|pull|cherry-pick|am|apply|tag|rm|mv)\b|(?<![0-9&])>(?!&|[[:space:]]*/dev/null)|\bsed[[:space:]]+-i|\b(mv|cp|rm|tee|touch|mkdir|chmod|ln|truncate)\b|\buv[[:space:]]+(add|remove|sync|lock)\b|\b(npm|pnpm|yarn)\b|\bmake\b|\bgo[[:space:]]+(mod|generate|build|test|run)\b'
while IFS= read -r P; do
  [ -n "$P" ] || continue
  P="${P%/}"; under "$RUN" "$P" && continue
  if [[ "$c" == *"$P"* ]] || [[ "$c" == *"~${P#$HOME}"* ]] || { [ -n "$cwd" ] && under "$(abspath "$cwd")" "$P"; }; then
    has "$writes" && block "changing a protected checkout ($P); work only in your run worktree under $RUN"
  fi
done <<< "$PROTECT"
exit 0
