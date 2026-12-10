#!/usr/bin/env bash
cd "$(dirname "$0")/.."; . tests/lib.sh
T="$(mktemp -d)"; export FACTORY_CONFIG_DIR="$T/cfg" FACTORY_RUNS_DIR="$T/runs"; id="test-db-$$"; mkdir -p "$T/runs/$id"
echo "{\"id\":\"$id\",\"repos\":{},\"db\":null}" > "$T/runs/$id/state.json"
url="$(bin/factory db up "$id")"; echo "$url" | grep -qE '^postgresql://factory:factory@localhost:554[0-9]{2}/factory$' && ok || bad "url $url"
docker exec "factory-$id" pg_isready -U factory -q && ok || bad "pg ready"
eq "$(bin/factory db url "$id")" "$url" "url recorded"
bin/factory db down "$id" >/dev/null
eq "$(docker ps -aq -f name=factory-$id | wc -l | tr -d ' ')" 0 "container removed"
rm -rf "$T"; finish
