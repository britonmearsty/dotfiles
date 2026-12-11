#!/usr/bin/env bash
# Small rofi mixer for the Waybar volume module (no GUI dependencies).
set -euo pipefail

sink="@DEFAULT_SINK@"
current=$(pactl get-default-sink 2>/dev/null || true)

items=(
  "Toggle mute"
  "Volume 25%"
  "Volume 50%"
  "Volume 75%"
  "Volume 100%"
)

mapfile -t sinks < <(pactl list short sinks | cut -f2)
for s in "${sinks[@]}"; do
  if [[ "$s" == "$current" ]]; then
    items+=("Use sink: $s (current)")
  else
    items+=("Use sink: $s")
  fi
done

chosen=$(printf '%s\n' "${items[@]}" | rofi -dmenu -i -p "Audio" -no-custom) || exit 0
[ -z "$chosen" ] && exit 0

case "$chosen" in
  "Toggle mute") pactl set-sink-mute "$sink" toggle ;;
  "Volume 25%") pactl set-sink-volume "$sink" 25% ;;
  "Volume 50%") pactl set-sink-volume "$sink" 50% ;;
  "Volume 75%") pactl set-sink-volume "$sink" 75% ;;
  "Volume 100%") pactl set-sink-volume "$sink" 100% ;;
  "Use sink: "*)
    s=${chosen#Use sink: }
    s=${s% (current)}
    pactl set-default-sink "$s"
    ;;
esac
