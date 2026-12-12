#!/usr/bin/env bash
# Toggle waybar between horizontal (top) and vertical (left) mode.
# Current mode is tracked in ~/.config/waybar/.mode

WAYBAR_DIR="$HOME/.config/waybar"
MODE_FILE="$WAYBAR_DIR/.mode"

current=$(cat "$MODE_FILE" 2>/dev/null || echo "horizontal")

if [[ "$current" == "horizontal" ]]; then
    next="vertical"
else
    next="horizontal"
fi

cp "$WAYBAR_DIR/config-${next}.jsonc" "$WAYBAR_DIR/config.jsonc"
cp "$WAYBAR_DIR/style-${next}.css"   "$WAYBAR_DIR/style.css"
echo "$next" > "$MODE_FILE"

# Reload waybar
pkill -SIGUSR2 waybar 2>/dev/null || (pkill waybar; sleep 0.3; waybar &)
