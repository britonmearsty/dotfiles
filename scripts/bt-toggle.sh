#!/usr/bin/env bash
# Toggle the Bluetooth controller on/off (used by the Waybar Bluetooth module).
set -euo pipefail

if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then
  bluetoothctl power off
else
  bluetoothctl power on
fi
