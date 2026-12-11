# Setup commands: config, init (repo detection), doctor.

cmd_config() {
  cat <<EOF
version        $(cat "$FACTORY_HOME/VERSION")
kit            $FACTORY_HOME
config dir     $CONFIG_DIR
repos.conf     $REPOS_CONF
runs dir       $RUNS_DIR
repos root     ${REPOS_ROOT:-(not set; every registered repo is still protected)}
gh project     ${GH_PROJECT:-(none; new issues are not added to a project)}
lead model     $LEAD_MODEL${LEAD_EFFORT:+ (effort $LEAD_EFFORT)}
shared DB port $SHARED_DB_PORT
extra guard    ${GUARD_EXTRA_BLOCK:-(none)}
house rules    $( [ -f "$CONFIG_DIR/notes.md" ] && echo "$CONFIG_DIR/notes.md" || echo "(none)")
repos:
EOF
  if [ -f "$REPOS_CONF" ]; then grep -vE '^[[:space:]]*(#|$)' "$REPOS_CONF" | awk '{printf "  %-14s %-40s %s\n", $1, $2, $3}'; else echo "  (none — run: factory init)"; fi
}

default_config() {
  cat <<'EOF'
# code-factory settings (shell syntax). Environment variables FACTORY_* override these.

# Folder holding your checkouts. Agents may never change anything under it (every repo in
# repos.conf is protected too). Optional.
REPOS_ROOT=""

# Where runs (worktrees, logs, state) live.
# RUNS_DIR="$HOME/.local/state/code-factory/runs"

# GitHub Project that new issues are added to, as owner/number (e.g. acme/3). Optional.
GH_PROJECT=""

# Team lead model: opus | sonnet | fable
LEAD_MODEL="opus"

# Team lead effort: low | medium | high | xhigh | max. Empty uses Claude Code's default.
# Raise effort before adding instructions when the lead's work looks shallow.
LEAD_EFFORT=""

# Port of your shared local database. Migrations against it are blocked; runs get their own.
SHARED_DB_PORT="5432"

# Extra commands to block for agents, as one Perl regex. Example: your stack's start script.
# GUARD_EXTRA_BLOCK='(^|[^\w.-])up\.sh(\s|$)'
GUARD_EXTRA_BLOCK=""
EOF
}
default_notes() {
  cat <<'EOF'
# House rules

Standing decisions every run must follow. The orchestrator and team lead read this file.
Write them as plain rules, for example:

- PRs target `development`; never `main`.
- Money is stored as integer minor units, never floats.
- One database migration per PR.
- HTTP API changes also update the request collection in the `api-tests` repo.
- The `legacy-billing` repo is frozen: no new code without the owner's say-so.
EOF
}

gh_slug_of() {
  git -C "$1" remote get-url origin 2>/dev/null | sed -E 's#^(git@|ssh://git@|https?://)([^/:]+)[/:]##; s#\.git$##' | grep -E '^[^/]+/[^/]+$' || echo "unknown/$(basename "$1")"
}
base_of() {
  local r="$1" b
  for b in development develop; do git -C "$r" show-ref -q --verify "refs/remotes/origin/$b" && { echo "$b"; return; }; done
  b="$(git -C "$r" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null)"; [ -n "$b" ] && { echo "${b#origin/}"; return; }
  echo main
}
detect_team_conf() {
  local r="$1" run="" lint="" test="" focus="" done="" docs="" notes="" f pm
  if [ -f "$r/go.mod" ]; then
    lint='test -z "$(gofmt -l .)" && go vet ./...'
    { [ -f "$r/.golangci.yml" ] || [ -f "$r/.golangci.yaml" ]; } && lint="$lint && golangci-lint run"
    test='go test ./... -race -count=1'; focus='go test -race -count=1 $CHANGED_TESTS'
    notes='Go service: Effective Go, gofmt, errors wrapped with context, context.Context first.'
  elif [ -f "$r/pyproject.toml" ] || [ -f "$r/setup.py" ] || [ -f "$r/requirements.txt" ]; then
    if [ -f "$r/uv.lock" ]; then run="uv run --frozen "; elif [ -f "$r/poetry.lock" ]; then run="poetry run "; else run="python -m "; fi
    local py; py="$(cat "$r/pyproject.toml" "$r/setup.cfg" 2>/dev/null || true)"
    printf '%s' "$py" | grep -q 'ruff' && lint="${lint:+$lint && }${run}ruff check ."
    printf '%s' "$py" | grep -q 'black' && lint="${lint:+$lint && }${run}black --check ."
    { [ -f "$r/.flake8" ] || printf '%s' "$py" | grep -q '\[flake8\]'; } && lint="${lint:+$lint && }${run}flake8 ."
    printf '%s' "$py" | grep -qE '\[tool\.mypy\]|mypy' && lint="${lint:+$lint && }${run}mypy ."
    test="${run}pytest -q"; focus="${run}pytest -q \$CHANGED_TESTS"
  elif [ -f "$r/package.json" ]; then
    pm=npm; [ -f "$r/pnpm-lock.yaml" ] && pm=pnpm; [ -f "$r/yarn.lock" ] && pm=yarn
    jq -e '.scripts.lint' "$r/package.json" >/dev/null 2>&1 && lint="$pm run lint"
    jq -e '.scripts.typecheck' "$r/package.json" >/dev/null 2>&1 && lint="${lint:+$lint && }$pm run typecheck"
    jq -e '.scripts.test' "$r/package.json" >/dev/null 2>&1 && { test="$pm test"; focus="$pm test"; }
  fi
  [ -f "$r/Makefile" ] && grep -qE '^ci:' "$r/Makefile" && done="make ci"
  for f in CLAUDE.md AGENTS.md CONTRIBUTING.md ARCHITECTURE.md docs/CODING_STANDARDS.md docs/principles.md; do [ -f "$r/$f" ] && docs="${docs:+$docs }$f"; done
  sq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
  printf '# code-factory settings for this repo (local only; keep out of git)\n'
  printf 'BASE_BRANCH=%s\n' "$(sq "$(base_of "$r")")"
  printf 'LINT_CMD=%s\n' "$(sq "$lint")"
  printf 'FOCUS_TEST_CMD=%s\n' "$(sq "$focus")"
  printf 'TEST_CMD=%s\n' "$(sq "$test")"
  printf 'DONE_CMD=%s\n' "$(sq "$done")"
  printf 'STANDARDS_DOCS=%s\n' "$(sq "$docs")"
  grep -qs asyncpg "$r/pyproject.toml" && printf "DB_URL_SCHEME='postgresql+asyncpg'\n"
  printf 'REPO_NOTES=%s\n' "$(sq "$notes")"
  printf 'DEPENDS_ON=""\n'
  [ -n "$lint$test" ] || printf '# Could not detect this stack: fill in LINT_CMD and TEST_CMD.\n'
}

cmd_init() {
  local scan="" dry=0
  while [ $# -gt 0 ]; do case "$1" in --scan) scan="$2"; shift 2;; --dry-run) dry=1; shift;; *) die "usage: factory init [--scan DIR] [--dry-run]";; esac; done
  scan="${scan:-${REPOS_ROOT:-$PWD}}"; scan="${scan/#\~/$HOME}"
  [ -d "$scan" ] || die "no such folder: $scan"
  local act=""; [ "$dry" = 1 ] && act="(dry run) "
  echo "${act}config: $CONFIG_DIR"
  if [ "$dry" = 0 ]; then
    mkdir -p "$CONFIG_DIR" "$RUNS_DIR"
    [ -f "$CONFIG_DIR/config" ] || { default_config > "$CONFIG_DIR/config"; echo "  wrote config"; }
    [ -f "$CONFIG_DIR/notes.md" ] || { default_notes > "$CONFIG_DIR/notes.md"; echo "  wrote notes.md (your house rules; edit it)"; }
    [ -f "$REPOS_CONF" ] || { printf '# alias   owner/name   local path\n' > "$REPOS_CONF"; echo "  wrote repos.conf"; }
  fi
  echo "${act}scanning $scan for git repos"
  local r alias n=0
  while IFS= read -r r; do
    r="$(dirname "$r")"
    if [ -f "$REPOS_CONF" ] && awk '{print $3}' "$REPOS_CONF" | sed "s|^~|$HOME|" | grep -qxF "$r"; then echo "  = $(basename "$r") already registered"; continue; fi
    alias="$(basename "$r" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g')"
    while [ -f "$REPOS_CONF" ] && awk '{print $1}' "$REPOS_CONF" | grep -qxF "$alias"; do alias="$alias-2"; done
    n=$((n+1))
    echo "  + $alias  $(gh_slug_of "$r")  $r"
    if [ "$dry" = 0 ]; then
      printf '%-14s %-40s %s\n' "$alias" "$(gh_slug_of "$r")" "${r/#$HOME/~}" >> "$REPOS_CONF"
      if [ ! -f "$r/.team.conf" ]; then detect_team_conf "$r" > "$r/.team.conf"; echo "      wrote $r/.team.conf (review it)"; else echo "      kept existing .team.conf"; fi
      local ex; ex="$(git -C "$r" rev-parse --git-path info/exclude)"; case "$ex" in /*) ;; *) ex="$r/$ex";; esac
      mkdir -p "$(dirname "$ex")"; grep -qxF '.team.conf' "$ex" 2>/dev/null || echo '.team.conf' >> "$ex"
    else
      detect_team_conf "$r" | sed 's/^/      /'
    fi
  done < <(find "$scan" -maxdepth 4 -name .git -not -path '*/node_modules/*' -not -path '*/.venv/*' 2>/dev/null | sort)
  echo "${act}$n new repo(s). Next: edit each .team.conf (set DEPENDS_ON), fill $CONFIG_DIR/notes.md, then: factory doctor"
}

cmd_doctor() {
  local bad=0 warn=0
  okm()  { printf '  ok    %s\n' "$*"; }
  badm() { printf '  FAIL  %s\n' "$*"; bad=$((bad+1)); }
  wrnm() { printf '  warn  %s\n' "$*"; warn=$((warn+1)); }
  echo "tools"
  local t; for t in git jq perl python3 gh cmux claude; do command -v "$t" >/dev/null && okm "$t" || badm "$t not found"; done
  command -v docker >/dev/null && { docker info >/dev/null 2>&1 && okm "docker (running)" || wrnm "docker installed but not running (only needed for factory db)"; } || wrnm "docker not found (only needed for factory db)"
  command -v gh >/dev/null && { gh auth status >/dev/null 2>&1 && okm "gh signed in" || badm "gh not signed in: gh auth login"; }
  [ -n "$GH_PROJECT" ] && command -v gh >/dev/null && { gh auth status 2>&1 | grep -q "'project'" && okm "gh token has project scope" || wrnm "GH_PROJECT is set but the gh token lacks project scope: gh auth refresh -s project"; }
  command -v cmux >/dev/null && { cmux ping >/dev/null 2>&1 && okm "cmux responds" || wrnm "cmux not reachable (run inside cmux)"; }
  local v; v="$(git --version | awk '{print $3}')"; [ "$(printf '%s\n2.30\n' "$v" | sort -V | head -1)" = 2.30 ] && okm "git $v" || badm "git $v is older than 2.30"
  echo "install"
  { [ -e "$HOME/.claude/skills/orchestrate" ] || ls -d "$HOME"/.claude/plugins/cache/*/claude-orchestrator >/dev/null 2>&1; } && okm "/orchestrate skill installed" || badm "/orchestrate skill missing: install the plugin or run install.sh"
  command -v factory >/dev/null && okm "factory on PATH" || wrnm "factory not on PATH (add the install's bin dir to PATH)"
  echo "config"
  [ -f "$CONFIG_DIR/config" ] && okm "config $CONFIG_DIR/config" || wrnm "no config file: factory init"
  [ -f "$CONFIG_DIR/notes.md" ] && okm "house rules $CONFIG_DIR/notes.md" || wrnm "no house rules (optional): factory init"
  mkdir -p "$RUNS_DIR" 2>/dev/null && [ -w "$RUNS_DIR" ] && okm "runs dir $RUNS_DIR" || badm "runs dir not writable: $RUNS_DIR"
  local p; while IFS= read -r p; do [ -n "$p" ] && case "$RUNS_DIR/" in "$p"/*) badm "runs dir is inside protected $p; agents could not work";; esac; done < <(protected_paths)
  echo "repos ($REPOS_CONF)"
  if [ ! -f "$REPOS_CONF" ]; then badm "no repos.conf: factory init --scan <folder with your repos>"; else
    local alias slug path any=0
    while read -r alias slug path _; do
      case "$alias" in ''|\#*) continue;; esac; any=1; path="${path/#\~/$HOME}"
      if ! git -C "$path" rev-parse --git-dir >/dev/null 2>&1; then badm "$alias: not a git repo at $path"; continue; fi
      git -C "$path" remote get-url origin >/dev/null 2>&1 || { badm "$alias: no origin remote"; continue; }
      if [ ! -f "$path/.team.conf" ]; then wrnm "$alias: no .team.conf (factory init writes one)"; continue; fi
      ( load_team_conf "$path"
        git -C "$path" show-ref -q --verify "refs/remotes/origin/$BASE_BRANCH" || { echo "  FAIL  $alias: origin/$BASE_BRANCH not found (git fetch, or fix BASE_BRANCH)"; exit 1; }
        [ -n "$LINT_CMD$TEST_CMD$DONE_CMD" ] || { echo "  FAIL  $alias: no LINT_CMD/TEST_CMD/DONE_CMD"; exit 1; }
        local m=""; [ -n "$FOCUS_TEST_CMD" ] || m=" (no FOCUS_TEST_CMD: quick gate runs lint only)"
        echo "  ok    $alias → $BASE_BRANCH$m" ) || bad=$((bad+1))
    done < "$REPOS_CONF"
    [ "$any" = 1 ] || badm "repos.conf has no repos"
  fi
  echo; [ "$bad" -eq 0 ] && echo "doctor: ready ($warn warning(s))" || { echo "doctor: $bad problem(s), $warn warning(s)"; return 1; }
}
