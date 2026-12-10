# Tiny test helpers.
PASSN=0; FAILN=0
ok()   { PASSN=$((PASSN+1)); }
bad()  { FAILN=$((FAILN+1)); echo "  FAIL: $*"; }
eq()   { [ "$1" = "$2" ] && ok || bad "$3: expected [$2] got [$1]"; }
finish() { echo "$(basename "$0"): $PASSN passed, $FAILN failed"; [ "$FAILN" -eq 0 ]; }
