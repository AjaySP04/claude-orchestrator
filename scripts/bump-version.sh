#!/usr/bin/env bash
# Set the release version everywhere it lives: VERSION, the plugin manifest and the marketplace entry.
#   scripts/bump-version.sh 0.3.0
set -euo pipefail
cd "$(dirname "$0")/.."
v="${1:?usage: scripts/bump-version.sh X.Y.Z}"
[[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "version must be X.Y.Z" >&2; exit 1; }
echo "$v" > VERSION
for f in .claude-plugin/plugin.json; do jq --arg v "$v" '.version = $v' "$f" > "$f.tmp" && mv "$f.tmp" "$f"; done
jq --arg v "$v" '.plugins |= map(.version = $v)' .claude-plugin/marketplace.json > m.tmp && mv m.tmp .claude-plugin/marketplace.json
grep -q "^## $v" CHANGELOG.md || echo "reminder: add a '## $v — $(date +%F)' section to CHANGELOG.md"
echo "version $v set in VERSION, plugin.json and marketplace.json"
