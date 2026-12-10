#!/usr/bin/env bash
cd "$(dirname "$0")/.."; . tests/lib.sh
die() { echo "$*"; exit 1; }; . lib/panes.sh
eq "$(printf 'Bash command\n  rm x\nDo you want to proceed?\n❯ 1. Yes\n  2. No\n' | classify_screen)" WAITING "permission prompt"
eq "$(printf 'Quick safety check: Is this a project you created or one you trust?\n❯ 1. Yes, I trust this folder\n' | classify_screen)" WAITING "trust prompt"
eq "$(printf '⏺ Editing files\n✻ Frosting… (12s · esc to interrupt)\n' | classify_screen)" WORKING "spinner"
eq "$(printf '⏺ Done.\n❯ \n' | classify_screen)" IDLE "idle"
LEFTOVER=$'Last login: Mon Nov 30 17:02:07 on ttys023\ncode-factory/runs/x\n❯ cat\n'
printf '%s' "$LEFTOVER" | is_placeholder_pane cat && ok || bad "leftover cat shell is a placeholder"
printf '%s' "$LEFTOVER" | is_placeholder_pane order-dev-1 && bad "a named teammate is never a placeholder" || ok
printf '⏺ Reading cat output\n✻ Frosting… (12s · esc to interrupt)\n❯ cat\n' | is_placeholder_pane cat && bad "a pane with Claude UI is not a placeholder" || ok
printf 'Last login: x\n❯ \n' | is_placeholder_pane cat && bad "a shell that never ran cat is not a placeholder" || ok
printf 'Last login: x\ncat\n❯ cat\n' | is_placeholder_pane cat && ok || bad "echoed cat line"
printf '────\n❯ Start run abc: read brief.md, write plan.md\n────\n' | start_prompt_unsent && ok || bad "unsent start prompt detected"
printf '> Start run abc\n⏺ Reading brief.md\n❯ \n' | start_prompt_unsent && bad "a submitted prompt is not unsent" || ok
finish
