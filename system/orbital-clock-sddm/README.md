# Orbital SDDM Theme

Clock-focused SDDM (Qt6) login theme with dual orbital rings, adapted from
[Rizmi/ryoku-orbital-clock-sddm](https://github.com/Rizmi/ryoku-orbital-clock-sddm)
and [Darkkal44/qylock](https://github.com/Darkkal44/qylock) (GPL-3.0 — see
`LICENSE`).

Vendored here so the root `install.sh` deploys it to
`/usr/share/sddm/themes/orbital` and sets `Current=orbital` in
`/etc/sddm.conf` when SDDM is selected. The in-session lockscreen uses the
same QML and `theme.conf` via [`../orbital-clock-lockscreen`](../orbital-clock-lockscreen).

## Configuration

Edit `orbital/theme.conf` (shared by SDDM and the lockscreen):

```ini
[General]
type=color
color=#000000
fontSize=12
themeMode=dark   # dark | light
enableWindup=false
```

- `themeMode`: `dark` (black background, white rings) or `light`.
- `enableWindup`: `false` skips the windup/blast flash animation on unlock.

## Preview

```sh
sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/orbital
```

Requires `sddm`, `qt6-declarative`, `qt6-5compat`, and `qt6-svg`.
