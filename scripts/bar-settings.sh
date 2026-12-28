#!/usr/bin/env bash
# Waybar settings menu — toggle position and background opacity via rofi.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
WAYBAR_DIR="${WAYBAR_DIR:-$HOME/.config/waybar}"
MODE_FILE="$WAYBAR_DIR/.mode"
BG_FILE="$WAYBAR_DIR/.bg"

mode="$(tr -d '[:space:]' < "$MODE_FILE" 2>/dev/null || true)"
[[ "$mode" == horizontal || "$mode" == vertical ]] || mode=horizontal
bg="$(tr -d '[:space:]' < "$BG_FILE" 2>/dev/null || true)"
[[ "$bg" == opaque || "$bg" == transparent ]] || bg=opaque

# Build menu entries with current state marked
if [[ "$mode" == horizontal ]]; then
    opt_horiz="󰁌  Horizontal (top)  ✓"
    opt_vert="󰁅  Vertical (left)"
else
    opt_horiz="󰁌  Horizontal (top)"
    opt_vert="󰁅  Vertical (left)  ✓"
fi

if [[ "$bg" == opaque ]]; then
    opt_opaque="  Opaque background  ✓"
    opt_trans="󰹞  Transparent background"
else
    opt_opaque="  Opaque background"
    opt_trans="󰹞  Transparent background  ✓"
fi

chosen=$(printf '%s\n' \
    "$opt_horiz" \
    "$opt_vert" \
    "$opt_opaque" \
    "$opt_trans" \
    | rofi -dmenu -i -p "Bar" -no-custom -no-show-icons) || exit 0

[[ -z "$chosen" ]] && exit 0

case "$chosen" in
    *"Horizontal"*) new_mode=horizontal; new_bg="$bg" ;;
    *"Vertical"*)   new_mode=vertical;   new_bg="$bg" ;;
    *"Opaque"*)     new_mode="$mode";    new_bg=opaque ;;
    *"Transparent"*) new_mode="$mode";   new_bg=transparent ;;
    *) exit 0 ;;
esac

[[ "$new_mode" == "$mode" && "$new_bg" == "$bg" ]] && exit 0

exec env WAYBAR_DIR="$WAYBAR_DIR" "$SCRIPT_DIR/waybar-apply.sh" \
  --mode "$new_mode" --bg "$new_bg"
