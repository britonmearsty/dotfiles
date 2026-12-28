#!/usr/bin/env bash
# Toggle waybar between horizontal (top) and vertical (left) mode.
# Preserves the background opacity stored in ~/.config/waybar/.bg.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
WAYBAR_DIR="${WAYBAR_DIR:-$HOME/.config/waybar}"

mode="$(tr -d '[:space:]' < "$WAYBAR_DIR/.mode" 2>/dev/null || true)"
if [[ "$mode" == "horizontal" ]]; then
    next="vertical"
else
    next="horizontal"
fi

exec env WAYBAR_DIR="$WAYBAR_DIR" "$SCRIPT_DIR/waybar-apply.sh" --mode "$next"
