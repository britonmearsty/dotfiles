#!/usr/bin/env bash
# Toggle Hyprland layout between dwindle and scrolling.
set -euo pipefail

current=$(hyprctl getoption general:layout 2>/dev/null | awk -F': ' '/^str:/{print $2; exit}')
case "$current" in
  scrolling) next="dwindle" ;;
  *) next="scrolling" ;;
esac

hyprctl keyword general:layout "$next"
