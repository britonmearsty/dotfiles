#!/usr/bin/env bash
# Screenshot helper: region | full | window  (grim + slurp + wl-clipboard).
set -euo pipefail

DIR="$HOME/Pictures/Screenshots"
mkdir -p "$DIR"
file="$DIR/$(date +%Y%m%d-%H%M%S).png"

notify() {
  command -v notify-send >/dev/null 2>&1 &&
    notify-send -t 1500 -a Screenshot "$1" "$2" >/dev/null 2>&1 || true
}

save() {
  if command -v wl-copy >/dev/null 2>&1; then
    wl-copy < "$1" >/dev/null 2>&1 || true
  fi
  notify "Screenshot saved" "$1"
}

case "${1:-region}" in
  region)
    grim -g "$(slurp)" "$file"
    ;;
  full)
    grim "$file"
    ;;
  window)
    # Geometry of the focused window via hyprctl.
    geom=$(hyprctl -j activewindow |
      python3 -c 'import json,sys; w=json.load(sys.stdin); print(f"{w["at"][0]},{w["at"][1]} {w["size"][0]}x{w["size"][1]}")' 2>/dev/null || true)
    if [ -n "$geom" ]; then
      grim -g "$geom" "$file"
    else
      grim "$file"
    fi
    ;;
  *)
    echo "usage: $0 region|full|window" >&2
    exit 2
    ;;
esac

save "$file"
