# Orbital Clock Lockscreen

In-session lockscreen using the **same Orbital QML theme** as the SDDM login
screen (`../orbital-clock-sddm/orbital`). Powered by Quickshell's
`WlSessionLock` and PAM authentication via the qylock wrapper
([Darkkal44/qylock](https://github.com/Darkkal44/qylock), GPL-3.0 — see
[`../orbital-clock-sddm/LICENSE`](../orbital-clock-sddm/LICENSE)).

## Setup

`install.sh` links:

- `quickshell-lockscreen/` → `~/.local/share/quickshell-lockscreen`
  (`themes_link` points at `../../orbital-clock-sddm`, so the `orbital`
  theme is shared with SDDM)
- `.config/qylock/theme` → `~/.config/qylock/theme` (selects `orbital`)
- `scripts/orbital-lock` → `~/.local/bin/orbital-lock`

Hyprland `Super+L`, `hypridle`, and the rofi power menu all call
`~/.local/bin/orbital-lock`.

## Theme settings

Edit `../orbital-clock-sddm/orbital/theme.conf` (shared with SDDM):

```ini
[General]
type=color
color=#000000
fontSize=12
themeMode=dark
enableWindup=false
```

## Preview / lock

```sh
~/.local/bin/orbital-lock
```

Requires `quickshell` (with PAM support), `qt6-declarative`, `qt6-5compat`,
and `qt6-svg`.
