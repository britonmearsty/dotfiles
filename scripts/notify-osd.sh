#!/bin/bash
# Usage: notify-osd.sh volume-up | volume-down | mute | brightness-up | brightness-down
# Brightness shows the Quickshell OSD when `qs` is available; volume OSD pops
# automatically from PipeWire events inside the OSD shell. When `qs` (or the
# OSD) is not installed, everything falls back to notify-send.

set -u

QS="qs -c osd ipc call osd"

backlight_dir() {
  local d
  for d in /sys/class/backlight/*; do
    [ -r "$d/max_brightness" ] && { printf '%s\n' "$d"; return 0; }
  done
  return 1
}

notify() { # summary body
  command -v notify-send >/dev/null 2>&1 &&
    notify-send -t 900 "$1" "$2" >/dev/null 2>&1
  return 0
}

volume_pct() {
  wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null |
    awk '{printf "%d", $2 * 100}'
}

case "$1" in
  volume-up | volume-down)
    if [ "$1" = "volume-up" ]; then
      wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+
    else
      wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
    fi
    command -v qs >/dev/null 2>&1 || notify "Volume" "$(volume_pct)%"
    ;;
  mute)
    wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
    if ! command -v qs >/dev/null 2>&1; then
      state=$(wpctl get-volume @DEFAULT_AUDIO_SINK@)
      case "$state" in *"[MUTED]"*) notify "Volume" "Muted" ;; *) notify "Volume" "Unmuted" ;; esac
    fi
    ;;
  brightness-up | brightness-down)
    if [ "$1" = "brightness-up" ]; then
      brightnessctl set 5%+ >/dev/null 2>&1
    else
      brightnessctl set 5%- >/dev/null 2>&1
    fi
    dir=$(backlight_dir) || exit 0
    CUR=$(cat "$dir/brightness")
    MAX=$(cat "$dir/max_brightness")
    [ "$MAX" -gt 0 ] || exit 0
    VAL=$(awk "BEGIN {printf \"%.4f\", $CUR / $MAX}")
    if command -v qs >/dev/null 2>&1; then
      $QS showBrightness "$VAL" >/dev/null 2>&1 ||
        notify "Brightness" "$(awk "BEGIN {printf \"%d\", $CUR * 100 / $MAX}")%"
    else
      notify "Brightness" "$(awk "BEGIN {printf \"%d\", $CUR * 100 / $MAX}")%"
    fi
    ;;
  *)
    echo "usage: $0 volume-up|volume-down|mute|brightness-up|brightness-down" >&2
    exit 2
    ;;
esac
