# Throwaway Postgres per run; never the shared :5432.
cmd_db() {
  local action="${1:-}" id="${2:-}"; [ -n "$id" ] || die "usage: factory db up|down|url <id>"
  run_dir "$id" >/dev/null
  local name="factory-$id" port url
  case "$action" in
    up)
      url="$(st "$id" '.db.url // ""')"; if [ -n "$url" ] && docker ps -q -f "name=^$name$" | grep -q .; then echo "$url"; return 0; fi
      for port in $(seq 55432 55499); do lsof -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1 || break; done
      docker run -d --rm --name "$name" -e POSTGRES_USER=factory -e POSTGRES_PASSWORD=factory -e POSTGRES_DB=factory \
        -p "127.0.0.1:$port:5432" postgres:16-alpine >/dev/null || die "docker run failed"
      local i; for i in $(seq 1 60); do docker exec "$name" pg_isready -U factory -q 2>/dev/null && break; sleep 1; done
      url="postgresql://factory:factory@localhost:$port/factory"
      st_set "$id" '.db = {container:$c, port:$p, url:$u}' --arg c "$name" --argjson p "$port" --arg u "$url"
      echo "$url";;
    down) docker rm -f "$name" >/dev/null 2>&1 || true; st_set "$id" '.db = null'; echo "db down";;
    url) st "$id" '.db.url // empty';;
    *) die "usage: factory db up|down|url <id>";;
  esac
}
