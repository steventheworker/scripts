#!/bin/sh
# it2-workspace-script.sh — single source of truth for the "is this an it2 workspace?" check.
# Called by both:
#   - zsh recentDirOrWksp  (~/.zshconfig/zsh-aliases)
#   - iTerm-workspace.applescript
# so the workspace.sh detection logic stays in exactly one place.
#
# Usage: it2-workspace-script.sh <dir>
# Prints the absolute path of <dir>'s workspace.sh if <dir> is an it2 workspace
# (i.e. workspace.sh exists in one of .it2/.pi/.vscode/.idea), otherwise prints
# nothing. Exits 0 either way.

p="${1:?usage: it2-workspace-script.sh <dir>}"

for d in .it2 .pi .vscode .idea; do
  if [ -f "$p/$d/workspace.sh" ]; then
    printf '%s\n' "$p/$d/workspace.sh"
    exit 0
  fi
done

exit 0
