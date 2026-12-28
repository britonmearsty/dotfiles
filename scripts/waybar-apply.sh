#!/usr/bin/env bash
# Regenerate waybar's runtime config/style from the tracked templates and the
# persisted .mode/.bg state, then reload the running bar.
#
# Usage: waybar-apply.sh [--mode horizontal|vertical] [--bg opaque|transparent] [--no-reload]
set -euo pipefail

WAYBAR_DIR="${WAYBAR_DIR:-$HOME/.config/waybar}"
MODE_FILE="$WAYBAR_DIR/.mode"
BG_FILE="$WAYBAR_DIR/.bg"
mode_arg=""
bg_arg=""
reload=1

while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode)      mode_arg="${2:?--mode needs a value}"; shift 2 ;;
    --bg)        bg_arg="${2:?--bg needs a value}";     shift 2 ;;
    --no-reload) reload=0; shift ;;
    *) echo "waybar-apply.sh: unknown option '$1'" >&2; exit 2 ;;
  esac
done

read_state() {
  local value=""
  [ -f "$1" ] && value="$(tr -d '[:space:]' < "$1")"
  printf '%s\n' "${value:-$2}"
}

case "$mode_arg" in ""|horizontal|vertical) ;; *) echo "waybar-apply.sh: invalid mode '$mode_arg'" >&2; exit 1 ;; esac
case "$bg_arg" in ""|opaque|transparent) ;; *) echo "waybar-apply.sh: invalid background '$bg_arg'" >&2; exit 1 ;; esac

mode="${mode_arg:-$(read_state "$MODE_FILE" horizontal)}"
bg="${bg_arg:-$(read_state "$BG_FILE" opaque)}"
case "$mode" in horizontal|vertical) ;; *) mode=horizontal ;; esac
case "$bg" in opaque|transparent) ;; *) bg=opaque ;; esac
[ -d "$WAYBAR_DIR" ] || { echo "waybar-apply.sh: missing $WAYBAR_DIR" >&2; exit 1; }
[ -f "$WAYBAR_DIR/config-$mode.jsonc" ] || { echo "waybar-apply.sh: missing config-$mode.jsonc" >&2; exit 1; }
[ -f "$WAYBAR_DIR/style-$mode.css" ] || { echo "waybar-apply.sh: missing style-$mode.css" >&2; exit 1; }
grep -q '/\* BAR_BG \*/' "$WAYBAR_DIR/style-$mode.css" || {
  echo "waybar-apply.sh: no BAR_BG marker in style-$mode.css" >&2
  exit 1
}

cp -f -- "$WAYBAR_DIR/config-$mode.jsonc" "$WAYBAR_DIR/config.jsonc"
if [ "$bg" = transparent ]; then
  sed 's|background-color: #1a1b26; /\* BAR_BG \*/|background-color: rgba(0,0,0,0); /* BAR_BG */|' \
    "$WAYBAR_DIR/style-$mode.css" > "$WAYBAR_DIR/style.css"
else
  cp -f -- "$WAYBAR_DIR/style-$mode.css" "$WAYBAR_DIR/style.css"
fi
printf '%s\n' "$mode" > "$MODE_FILE"
printf '%s\n' "$bg" > "$BG_FILE"

if (( reload )); then
  if ! pkill -SIGUSR2 waybar 2>/dev/null; then
    pkill waybar 2>/dev/null || true
    sleep 0.3
    nohup waybar >/dev/null 2>&1 &
  fi
fi
