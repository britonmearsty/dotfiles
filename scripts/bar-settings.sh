#!/usr/bin/env bash
# Waybar settings menu — toggle position and background opacity via rofi.

WAYBAR_DIR="$HOME/.config/waybar"
MODE_FILE="$WAYBAR_DIR/.mode"
BG_FILE="$WAYBAR_DIR/.bg"

mode=$(cat "$MODE_FILE" 2>/dev/null || echo "horizontal")
bg=$(cat "$BG_FILE"     2>/dev/null || echo "opaque")

# Build menu entries with current state marked
if [[ "$mode" == "horizontal" ]]; then
    opt_horiz="󰁌  Horizontal (top)  ✓"
    opt_vert="󰁅  Vertical (left)"
else
    opt_horiz="󰁌  Horizontal (top)"
    opt_vert="󰁅  Vertical (left)  ✓"
fi

if [[ "$bg" == "opaque" ]]; then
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

apply_mode() {
    local next="$1"
    cp "$WAYBAR_DIR/config-${next}.jsonc" "$WAYBAR_DIR/config.jsonc"
    # Carry current bg state into the new mode's style before copying
    local src="$WAYBAR_DIR/style-${next}.css"
    if [[ "$bg" == "transparent" ]]; then
        sed "s/background-color: #1a1b26; \/\* BAR_BG \*\//background-color: rgba(0,0,0,0); \/* BAR_BG *\//" \
            "$src" > "$WAYBAR_DIR/style.css"
    else
        cp "$src" "$WAYBAR_DIR/style.css"
    fi
    echo "$next" > "$MODE_FILE"
}

apply_bg() {
    local next="$1"
    local cur_mode
    cur_mode=$(cat "$MODE_FILE" 2>/dev/null || echo "horizontal")
    if [[ "$next" == "transparent" ]]; then
        sed -i "s/background-color: #1a1b26; \/\* BAR_BG \*\//background-color: rgba(0,0,0,0); \/* BAR_BG *\//" \
            "$WAYBAR_DIR/style.css" \
            "$WAYBAR_DIR/style-${cur_mode}.css"
    else
        sed -i "s/background-color: rgba(0,0,0,0); \/\* BAR_BG \*\//background-color: #1a1b26; \/* BAR_BG *\//" \
            "$WAYBAR_DIR/style.css" \
            "$WAYBAR_DIR/style-${cur_mode}.css"
    fi
    echo "$next" > "$BG_FILE"
}

case "$chosen" in
    *"Horizontal"*)
        [[ "$mode" != "horizontal" ]] && apply_mode "horizontal"
        ;;
    *"Vertical"*)
        [[ "$mode" != "vertical" ]] && apply_mode "vertical"
        ;;
    *"Opaque"*)
        [[ "$bg" != "opaque" ]] && apply_bg "opaque"
        ;;
    *"Transparent"*)
        [[ "$bg" != "transparent" ]] && apply_bg "transparent"
        ;;
esac

pkill -SIGUSR2 waybar 2>/dev/null || (pkill waybar; sleep 0.3; waybar &)
