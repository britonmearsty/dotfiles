#!/usr/bin/env bash
# Stream Waybar JSON state for one Hyprland workspace, updating on IPC events.
# Usage: ws.sh <workspace-number> [--once]
set -euo pipefail

exec python3 -u - "$@" <<'PY'
import json
import os
import socket
import subprocess
import sys

args = sys.argv[1:]
once = "--once" in args
numbers = [arg for arg in args if arg.isdigit()]
if not numbers:
    sys.exit("usage: ws.sh <workspace-number> [--once]")
n = int(numbers[0])


last = None


def emit():
    global last
    active = json.loads(
        subprocess.check_output(["hyprctl", "activeworkspace", "-j"], text=True)
    ).get("id")
    workspaces = json.loads(
        subprocess.check_output(["hyprctl", "workspaces", "-j"], text=True)
    )
    occupied = any(w.get("id") == n for w in workspaces)
    cls = "active" if n == active else "occupied" if occupied else "empty"
    payload = json.dumps({"text": str(n), "class": cls})
    if payload != last:
        print(payload, flush=True)
        last = payload


emit()
if once:
    sys.exit(0)

signature = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
runtime = os.environ.get("XDG_RUNTIME_DIR", "")
sock_path = os.path.join(runtime, "hypr", signature, ".socket2.sock")
if not signature or not os.path.exists(sock_path):
    sys.exit("Hyprland IPC socket not found")

events = {
    "workspace",
    "createworkspace",
    "destroyworkspace",
    "moveworkspace",
    "focusedmon",
}
with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
    sock.connect(sock_path)
    for line in sock.makefile("r"):
        if line.split(">>", 1)[0] in events:
            emit()
PY
