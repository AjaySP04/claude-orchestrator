#!/usr/bin/env bash
# install.sh copies the kit, links the command and skill, upgrades in place, uninstalls cleanly.
cd "$(dirname "$0")/.."; . tests/lib.sh
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export CODE_FACTORY_PREFIX="$T/share/code-factory" CODE_FACTORY_BIN="$T/bin" CLAUDE_SKILLS_DIR="$T/skills" FACTORY_CONFIG_DIR="$T/cfg"
./install.sh >/dev/null; eq "$?" 0 "install"
eq "$("$T/bin/factory" version)" "$(cat VERSION)" "command works through the link"
test -f "$T/skills/orchestrate/SKILL.md" && ok || bad "skill linked"
eq "$(readlink "$T/bin/factory")" "$T/share/code-factory/bin/factory" "command points at the copy"
./install.sh >/dev/null; eq "$?" 0 "re-install (upgrade)"
./install.sh --uninstall >/dev/null
eq "$(test -e "$T/bin/factory" -o -e "$T/skills/orchestrate" -o -e "$T/share/code-factory" && echo left || echo gone)" gone "uninstall"
finish
