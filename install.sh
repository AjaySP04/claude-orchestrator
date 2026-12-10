#!/usr/bin/env bash
# Install Claude Orchestrator from this folder (a git clone, a release zip, or the Claude Code plugin folder).
# Safe to re-run; upgrades in place.
#
#   ./install.sh                 copy the kit to ~/.local/share/code-factory, link `factory` and the /orchestrate skill
#   ./install.sh --link          dev mode: link to this folder instead of copying
#   ./install.sh --cli-only      link only the `factory` command to this folder (the skill comes from the plugin)
#   ./install.sh --uninstall     remove the kit, the command and the skill (keeps your config and runs)
#
# Overrides: CODE_FACTORY_PREFIX (kit dir), CODE_FACTORY_BIN (command dir), CLAUDE_SKILLS_DIR.
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
PREFIX="${CODE_FACTORY_PREFIX:-$HOME/.local/share/code-factory}"
BIN="${CODE_FACTORY_BIN:-$HOME/.local/bin}"
SKILLS="${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}"
mode="${1:-copy}"

if [ "$mode" = --uninstall ]; then
  rm -f "$BIN/factory"; rm -rf "$SKILLS/orchestrate"
  [ -d "$PREFIX" ] && [ -f "$PREFIX/VERSION" ] && rm -rf "$PREFIX"
  echo "Claude Orchestrator removed. Your config (~/.config/code-factory) and runs were kept."; exit 0
fi

missing=""; for t in git jq perl python3; do command -v "$t" >/dev/null || missing="$missing $t"; done
[ -z "$missing" ] || { echo "install: required tools missing:$missing" >&2; exit 1; }
case "$(uname -s)" in Darwin|Linux) ;; *) echo "install: only macOS and Linux are supported" >&2; exit 1;; esac

case "$mode" in
  --link|--cli-only) KIT="$SRC";;
  copy)
    KIT="$PREFIX"
    if [ "$SRC" != "$PREFIX" ]; then
      mkdir -p "$PREFIX"
      for d in bin lib hooks prompts skills docs tests; do rm -rf "${PREFIX:?}/$d"; [ -d "$SRC/$d" ] && cp -R "$SRC/$d" "$PREFIX/$d"; done
      rm -rf "${PREFIX:?}/skill"
      for f in VERSION README.md LICENSE CHANGELOG.md install.sh; do [ -f "$SRC/$f" ] && cp "$SRC/$f" "$PREFIX/$f"; done
    fi;;
  *) echo "usage: ./install.sh [--link | --cli-only | --uninstall]" >&2; exit 1;;
esac
chmod +x "$KIT/bin/factory" "$KIT/hooks/guard.sh" "$KIT/install.sh"
mkdir -p "$BIN"
ln -sfn "$KIT/bin/factory" "$BIN/factory"
if [ "$mode" != --cli-only ]; then
  mkdir -p "$SKILLS"; rm -rf "$SKILLS/orchestrate"; ln -sfn "$KIT/skills/orchestrate" "$SKILLS/orchestrate"
fi

echo "Claude Orchestrator $(cat "$KIT/VERSION") installed"
echo "  kit      $KIT"
echo "  command  $BIN/factory"
[ "$mode" = --cli-only ] && echo "  skill    from the Claude Code plugin" || echo "  skill    $SKILLS/orchestrate  (/orchestrate in Claude Code)"
case ":$PATH:" in *":$BIN:"*) ;; *) echo; echo "Add $BIN to your PATH, e.g.:  echo 'export PATH=\"$BIN:\$PATH\"' >> ~/.zshrc";; esac
echo
echo "Next:"
echo "  factory init --scan <folder with your repos>   # registers repos, writes starter .team.conf files"
echo "  factory doctor                                  # checks everything"
echo "  open $KIT/docs/index.html                       # the handbook"
