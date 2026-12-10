#!/usr/bin/env bash
cd "$(dirname "$0")/.."; . tests/lib.sh
export FACTORY_RUN_DIR=/tmp/fx-runs/r1 FACTORY_PROTECT="$HOME/code
/srv/other/billing" GUARD_EXTRA_BLOCK='(^|[^\w.-])up\.sh(\s|$)' SHARED_DB_PORT=5432
R=$FACTORY_RUN_DIR; ROOT="$HOME/code"
run() { jq -n --arg c "$1" --arg cwd "${2:-$R/api}" '{tool_name:"Bash", tool_input:{command:$c}, cwd:$cwd}' | hooks/guard.sh 2>/dev/null; echo $?; }
edit() { jq -n --arg f "$1" '{tool_name:"Edit", tool_input:{file_path:$f}, cwd:"/tmp/fx-runs/r1/api"}' | hooks/guard.sh 2>/dev/null; echo $?; }
blocked() { eq "$(run "$1" "${2:-}")" 2 "should block: $1"; }
allowed() { eq "$(run "$1" "${2:-}")" 0 "should allow: $1"; }

blocked "sudo rm x"
blocked "git push -f origin factory/x"
blocked "git push --force-with-lease origin factory/x"
blocked "git push origin HEAD:development"
blocked "git push origin development"
blocked "git push"
blocked "git push origin +factory/x"
blocked "git reset --hard HEAD~1"
blocked "git stash"
blocked "git -C foo rebase development"
blocked "git clean -fd"
blocked "git branch -D factory/x"
blocked "gh pr merge 12"
blocked "gh pr ready 12"
blocked "gh pr create --base development --title t --body b"
blocked "rm -rf /"
blocked "rm -rf ~/Desktop"
blocked "rm -rf ../other"
blocked "rm -r $HOME/tools"
blocked "cd $ROOT/orders-api && git commit -m x"
blocked "git -C ~/code/storefront checkout -b y"
blocked "echo hi > $ROOT/orders-api/x.py"
blocked "git commit -m x" "$ROOT/orders-api"
blocked "POSTGRES_DB_URL=postgresql://u:p@localhost:5432/app uv run alembic upgrade head"
blocked "./up.sh -d api"
blocked "docker compose up -d"
blocked "cd /srv/other/billing && git checkout main"
blocked "npx prisma migrate deploy --url postgres://localhost:5432/app"
allowed "./up.sh-notes.txt" 
allowed "POSTGRES_DB_URL=postgresql://f:f@localhost:55433/factory uv run alembic upgrade head"
blocked "docker rm -f postgres"

allowed "git push -u origin factory/add-tax-flags"
allowed "git push origin HEAD:factory/add-tax-flags"
allowed "gh pr create --draft --base development --title t --body-file b.md"
allowed "rm -rf $R/api/build"
allowed "rm -rf build" 
allowed "rm -rf /tmp/scratch"
allowed "uv run --frozen pytest --no-cov -q tests/x"
allowed "POSTGRES_DSN=postgresql://test:test@localhost:5432/test REDIS_URL=redis://localhost:6379/0 uv run --frozen pytest tests/unit/ --tb=short"
allowed "git add src/a.py && git commit -m 'feat: x'"
allowed "cat $ROOT/orders-api/CLAUDE.md"
allowed "git -C $ROOT/storefront log --oneline -5 2>/dev/null"
allowed "go test -race -count=1 ./internal/..."
allowed "factory gate r1 api quick"

eq "$(edit $R/api/src/a.py)" 0 "edit inside run"
eq "$(edit $ROOT/orders-api/src/a.py)" 2 "edit in real checkout"
eq "$(edit $HOME/.zshrc)" 2 "edit home file"
eq "$(edit /tmp/x.md)" 0 "edit tmp"
finish
