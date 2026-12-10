# Run state: one state.json per run, written only through these helpers.
run_dir() { [ -n "${1:-}" ] || die "run id required"; local d="$RUNS_DIR/$1"; [ -f "$d/state.json" ] || die "no run '$1'"; echo "$d"; }
st() { jq -r "$2" "$(run_dir "$1")/state.json"; }
st_set() {
  local id="$1" filter="$2"; shift 2
  local f; f="$(run_dir "$id")/state.json"
  jq "$@" "$filter" "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
run_aliases() { st "$1" '.repos | keys[]'; }
