#!/bin/bash
# Usage: notify-osd.sh volume-up | volume-down | mute | brightness-up | brightness-down

QS="qs -c osd ipc call osd"

case "$1" in
    volume-up)
        wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+
        ;;
    volume-down)
        wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
        ;;
    mute)
        wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
        ;;
    brightness-up)
        brightnessctl set 5%+
        CUR=$(cat /sys/class/backlight/intel_backlight/brightness)
        MAX=$(cat /sys/class/backlight/intel_backlight/max_brightness)
        VAL=$(awk "BEGIN {printf \"%.4f\", $CUR / $MAX}")
        $QS showBrightness "$VAL"
        ;;
    brightness-down)
        brightnessctl set 5%-
        CUR=$(cat /sys/class/backlight/intel_backlight/brightness)
        MAX=$(cat /sys/class/backlight/intel_backlight/max_brightness)
        VAL=$(awk "BEGIN {printf \"%.4f\", $CUR / $MAX}")
        $QS showBrightness "$VAL"
        ;;
esac
