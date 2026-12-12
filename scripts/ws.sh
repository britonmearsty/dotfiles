#!/usr/bin/env bash
# Print state for a single workspace as Waybar custom-module JSON.
# Usage: ws.sh <workspace-number>
set -euo pipefail

n=${1:?usage: ws.sh <workspace-number>}

active=$(hyprctl activeworkspace -j 2>/dev/null \
  | grep -o '"id":[[:space:]]*-\?[0-9]*' | head -n1 | grep -o -- '-\?[0-9]*$' || true)

if [ "$n" = "$active" ]; then
  cls="active"
elif hyprctl workspaces -j 2>/dev/null \
  | grep -Eq "\"id\":[[:space:]]*$n([,}])"; then
  cls="occupied"
else
  cls="empty"
fi

printf '{"text":"%s","class":"%s"}\n' "$n" "$cls"
