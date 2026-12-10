#!/usr/bin/env bash
# Build dist/claude-orchestrator-<version>.zip: runs the tests first and ships only what users need.
# Optional leak check: put one extended regex of names that must never ship (your company, clients…)
# in .private-names (git-ignored) or PRIVATE_NAMES; the build fails if any file matches.
set -euo pipefail
cd "$(dirname "$0")/.."
v="$(cat VERSION)"; name="claude-orchestrator-$v"
if [ "${SKIP_TESTS:-}" != 1 ]; then for t in tests/test_*.sh; do bash "$t" || { echo "package: tests failed" >&2; exit 1; }; done; fi
stage="$(mktemp -d)"; trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/$name"
cp -R bin lib hooks prompts skills tests docs .claude-plugin "$stage/$name/"
cp VERSION README.md LICENSE CHANGELOG.md install.sh "$stage/$name/"
find "$stage" -name .DS_Store -delete
pat="${PRIVATE_NAMES:-$( [ -f .private-names ] && cat .private-names || true)}"
if [ -n "$pat" ] && grep -rIlE "$pat" "$stage/$name" >/dev/null; then
  echo "package: private names found in:" >&2; grep -rIlE "$pat" "$stage/$name" >&2; exit 1
fi
mkdir -p dist; rm -f "dist/$name.zip"
(cd "$stage" && zip -qr -X "$OLDPWD/dist/$name.zip" "$name")
( cd dist && shasum -a 256 "$name.zip" > "$name.zip.sha256" )
echo "built dist/$name.zip ($(du -h "dist/$name.zip" | cut -f1)); sha256 in dist/$name.zip.sha256"
