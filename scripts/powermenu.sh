#!/usr/bin/env bash
# Rofi power menu used by the Waybar power button.
set -euo pipefail

options=(
  "  Lock"
  "  Suspend"
  "󰍃  Logout"
  "  Reboot"
  "  Shutdown"
)

chosen=$(printf '%s\n' "${options[@]}" | rofi -dmenu -i -p "Power" -no-custom -no-show-icons) || exit 0
[ -z "${chosen}" ] && exit 0

case "${chosen}" in
  "  Lock")
    if [ -x "$HOME/.local/bin/orbital-lock" ]; then
      "$HOME/.local/bin/orbital-lock"
    elif command -v hyprlock >/dev/null 2>&1; then
      hyprlock
    elif command -v swaylock >/dev/null 2>&1; then
      swaylock
    else
      loginctl lock-session
    fi
    ;;
  "  Suspend")  systemctl suspend ;;
  "󰍃  Logout")   hyprctl dispatch 'hl.dsp.exit()' ;;
  "  Reboot")   systemctl reboot ;;
  "  Shutdown") systemctl poweroff ;;
esac
