#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST="$DOTFILES/software.json"

TARGET_HOME="$HOME"
TARGET_USER="$(id -un)"
TARGET_UID="$(id -u)"
if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ]; then
  TARGET_HOME="$(getent passwd "${SUDO_USER}" | cut -d: -f6)"
  [ -n "$TARGET_HOME" ] || TARGET_HOME="$HOME"
  TARGET_USER="$SUDO_USER"
  TARGET_UID="$(id -u "$TARGET_USER")"
fi

APPS_FILE="$TARGET_HOME/.config/hypr/apps.lua"
AUR_HELPER=""

# --- output theme -----------------------------------------------------------

C_COLOR=0
if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
  C_COLOR=1
fi

if (( C_COLOR )); then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_BLUE=$'\033[34m'
  C_CYAN=$'\033[36m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_RED=$'\033[31m'
else
  C_RESET='' C_BOLD='' C_DIM=''
  C_BLUE='' C_CYAN='' C_GREEN=''
  C_YELLOW='' C_RED=''
fi

if [[ "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" == *[Uu][Tt][Ff]* || "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" == *[Uu][Tt][Ff]8 ]]; then
  ICON_OK='✓' ICON_LINK='→' ICON_WARN='!' ICON_ARROW='▸' LINE_CHAR='─'
else
  ICON_OK='+' ICON_LINK='->' ICON_WARN='!' ICON_ARROW='>' LINE_CHAR='-'
fi

log()  { printf '%s%s%s\n' "$C_DIM" "$*" "$C_RESET"; }
hint() { printf '  %s%s%s\n' "$C_DIM" "$*" "$C_RESET"; }
warn() { printf '%s%s warn  %s%s\n' "$C_YELLOW" "$ICON_WARN" "$*" "$C_RESET" >&2; }

status() {
  local kind="$1" color icon label
  shift
  case "$kind" in
    ok)     color="$C_GREEN"  icon="$ICON_OK"    label='ok' ;;
    link)   color="$C_CYAN"   icon="$ICON_LINK"  label='link' ;;
    copy)   color="$C_BLUE"   icon="$ICON_LINK"  label='copy' ;;
    backup) color="$C_YELLOW" icon="$ICON_ARROW" label='backup' ;;
    set)    color="$C_GREEN"  icon="$ICON_OK"    label='set' ;;
    skip)   color="$C_DIM"    icon='-'           label='skip' ;;
    *)      color="$C_DIM"    icon='*'           label="$kind" ;;
  esac
  printf '  %s%s%s %-6s %s\n' "$color" "$icon" "$C_RESET" "$label" "$*"
}

section() {
  printf '\n%s%s %s%s\n' "$C_BOLD$C_BLUE" "$ICON_ARROW" "$1" "$C_RESET"
}

banner() {
  local subtitle="$1"
  printf '\n%s╭%s╮%s\n' "$C_CYAN" "$(line48)" "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" 'CHERUU INSTALLER' "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" "$subtitle" "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" "target: $TARGET_HOME" "$C_RESET"
  printf '%s╰%s╯%s\n' "$C_CYAN" "$(line48)" "$C_RESET"
}

finish() {
  local skipped="${#SKIP[@]}"
  printf '\n'
  printf '%s╭%s╮%s\n' "$C_CYAN" "$(line48)" "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" 'Done' "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" "packages selected: ${#INSTALL_REPO[@]} repo + ${#INSTALL_AUR[@]} AUR" "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" "packages skipped:  ${skipped}" "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" "target: $TARGET_HOME" "$C_RESET"
  printf '%s╰%s╯%s\n' "$C_CYAN" "$(line48)" "$C_RESET"
  if [ $(( ${#INSTALL_REPO[@]} + ${#INSTALL_AUR[@]} )) -gt 0 ]; then
    hint "log out and back in for the Zsh login shell to take effect"
    hint "reboot to start from SDDM with the new theme"
  fi
}

line48() {
  local line
  printf -v line '%*s' 48 ''
  printf '%s' "${line// /$LINE_CHAR}"
}

usage() {
  cat <<EOF
Cheruu Installer — sets up this machine exactly as the dotfiles describe.

Usage:
  $0              Link configs and scripts only (no packages)
  $0 --fresh       Install everything: dotfiles + every package in
                   software.json (you choose what to skip) + system files,
                   services, login shell, preferences
  $0 --skip a,b,c  Same as --fresh but skips packages a, b, c
  $0 -h | --help   Show this help plus the full package list

How the --fresh package prompt works:
  The installer prints every package with a number. Type the numbers or
  names of the packages you do NOT want, separated by commas
  (example:  4,17,steam,odin ). Press Enter alone to install everything.
EOF
}

# --- privilege helpers ------------------------------------------------------

pacman_cmd() {
  if [ "$(id -u)" -eq 0 ]; then
    printf '%s\n' pacman
  else
    printf '%s\n' sudo pacman
  fi
}

sudo_prompt_ok() {
  [ "$(id -u)" -eq 0 ] && return 0
  command -v sudo >/dev/null 2>&1 || return 1
  sudo -v >/dev/null 2>&1
}

# --- file helpers -----------------------------------------------------------

link() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname -- "$dst")"

  if [ -L "$dst" ]; then
    local current
    current="$(readlink -- "$dst")"
    if [ "$current" = "$src" ]; then
      status ok "$dst"
      return
    fi
    rm -- "$dst"
  elif [ -e "$dst" ]; then
    local backup="$dst.bak.$(date +%Y%m%d%H%M%S)"
    mv -- "$dst" "$backup"
    status backup "$dst -> $backup"
  fi

  ln -s -- "$src" "$dst"
  status link "$dst -> $src"
}

copy_user_tree() {
  local src="$1" dst="$2"
  mkdir -p "$dst"
  if [ -d "$src" ]; then
    cp -a -- "$src"/. "$dst"/
  else
    cp -a -- "$src" "$dst"
  fi
  status copy "$src -> $dst"
}

render_file() {
  local src="$1" dst="$2"
  [ -f "$src" ] || return 0
  mkdir -p "$(dirname -- "$dst")"
  if [ -L "$dst" ] || [ -e "$dst" ]; then
    rm -f -- "$dst"
  fi
  sed "s#__HOME__#$TARGET_HOME#g" "$src" > "$dst"
  status copy "$src -> $dst (rendered)"
}

copy_system() {
  local src="$1" dst="$2"
  local -a sudo_cmd=()
  if [ "$(id -u)" -ne 0 ]; then
    if ! command -v sudo >/dev/null 2>&1; then
      warn "sudo not found; skipping $dst"
      return
    fi
    sudo_cmd=(sudo)
  fi

  "${sudo_cmd[@]}" mkdir -p "$(dirname -- "$dst")"
  if [ -d "$src" ]; then
    "${sudo_cmd[@]}" mkdir -p "$dst"
    "${sudo_cmd[@]}" cp -a -- "$src"/. "$dst"/
  else
    "${sudo_cmd[@]}" cp -a -- "$src" "$dst"
  fi
  status copy "$src -> $dst"
}

set_preferences() {
  section "Preferences"
  if ! command -v gsettings >/dev/null 2>&1; then
    status skip "dark mode preference (gsettings not found)"
    return
  fi

  local uid bus
  uid="$(id -u "$TARGET_USER" 2>/dev/null || id -u)"
  bus="unix:path=/run/user/$uid/bus"

  local -a run=()
  if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    run=(runuser -u "$TARGET_USER" --)
  fi

  local pref
  for pref in \
    "org.gnome.desktop.interface color-scheme prefer-dark" \
    "org.gnome.desktop.interface icon-theme Papirus-Dark"; do
    local -a args=($pref)
    if "${run[@]}" env HOME="$TARGET_HOME" DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-$bus}" \
         gsettings set "${args[@]}" >/dev/null 2>&1; then
      status set "${args[@]}"
    else
      warn "could not set preference: ${args[*]}"
    fi
  done
}

# --- user files -------------------------------------------------------------

MUTABLE_CONFIG_DIRS="waybar qt6ct"

install_user() {
  section "Linking dotfiles"
  local src name dir
  if [ -d "$DOTFILES/.config" ]; then
    mkdir -p "$TARGET_HOME/.config"
    for src in "$DOTFILES/.config"/*; do
      [ -e "$src" ] || continue
      name="$(basename -- "$src")"
      for dir in $MUTABLE_CONFIG_DIRS; do
        [ "$name" = "$dir" ] && continue 2
      done
      link "$src" "$TARGET_HOME/.config/$name"
    done
  fi

  # waybar: templates are tracked, config.jsonc/style.css/.mode/.bg are
  # generated at runtime inside the target copy. Regenerate the derived files
  # on every install so template updates never leave a stale/mismatched bar.
  local wb="$TARGET_HOME/.config/waybar"
  if [ -L "$wb" ]; then
    rm -- "$wb"
    status backup "replaced symlink $wb with a runtime copy"
  fi
  mkdir -p "$wb"
  for name in config-horizontal.jsonc config-vertical.jsonc style-horizontal.css style-vertical.css colors.css; do
    src="$DOTFILES/.config/waybar/$name"
    [ -f "$src" ] && cp -f -- "$src" "$wb/$name"
  done
  [ -f "$wb/.mode" ] || printf 'horizontal\n' > "$wb/.mode"
  [ -f "$wb/.bg" ]  || printf 'opaque\n' > "$wb/.bg"
  WAYBAR_DIR="$wb" "$DOTFILES/scripts/waybar-apply.sh" --no-reload
  if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    chown -R "$TARGET_USER:$TARGET_UID" "$wb"
  fi
  status copy "waybar templates -> $wb"

  # qt6ct: rendered so the color scheme path points at the target home.
  local qtd="$TARGET_HOME/.config/qt6ct"
  if [ -L "$qtd" ]; then
    rm -- "$qtd"
    status backup "replaced symlink $qtd with a runtime copy"
  fi
  mkdir -p "$qtd"
  copy_user_tree "$DOTFILES/.config/qt6ct/colors" "$qtd/colors"
  render_file "$DOTFILES/.config/qt6ct/qt6ct.conf" "$qtd/qt6ct.conf"

  if [ -d "$DOTFILES/home" ]; then
    for src in "$DOTFILES/home"/.* "$DOTFILES/home"/*; do
      [ -e "$src" ] || continue
      name="$(basename -- "$src")"
      [[ "$name" == "." || "$name" == ".." ]] && continue
      link "$src" "$TARGET_HOME/$name"
    done
  fi

  # Remove stale Nushell config link from before the switch to Zsh.
  if [ -L "$TARGET_HOME/.config/nushell" ] && [[ "$(readlink -- "$TARGET_HOME/.config/nushell")" == "$DOTFILES"/.config/nushell ]]; then
    rm -- "$TARGET_HOME/.config/nushell"
    status ok "removed stale link $TARGET_HOME/.config/nushell"
  fi
  if [ -d "$DOTFILES/scripts" ]; then
    mkdir -p "$TARGET_HOME/.local/bin"
    for src in "$DOTFILES/scripts"/*; do
      [ -f "$src" ] || continue
      link "$src" "$TARGET_HOME/.local/bin/$(basename -- "$src")"
    done
  fi

  if [ -d "$DOTFILES/wallpapers" ]; then
    mkdir -p "$TARGET_HOME/Pictures"
    link "$DOTFILES/wallpapers" "$TARGET_HOME/Pictures/wallpapers"
  fi

  # Orbital lockscreen: Quickshell wrapper loaded with the SDDM orbital theme.
  if [ -d "$DOTFILES/system/orbital-clock-lockscreen/quickshell-lockscreen" ]; then
    mkdir -p "$TARGET_HOME/.local/share"
    link "$DOTFILES/system/orbital-clock-lockscreen/quickshell-lockscreen" \
      "$TARGET_HOME/.local/share/quickshell-lockscreen"
  fi
}

install_system() {
  section "System files"
  if [ -f "$DOTFILES/system/sddm/sddm.conf" ]; then
    copy_system "$DOTFILES/system/sddm/sddm.conf" "/etc/sddm.conf"
  fi
  if [ -f "$DOTFILES/system/sddm/10-theme.conf" ]; then
    copy_system "$DOTFILES/system/sddm/10-theme.conf" "/etc/sddm.conf.d/10-theme.conf"
  fi
  local orbital="$DOTFILES/system/orbital-clock-sddm/orbital"
  if [ -d "$orbital" ]; then
    local -a root=()
    [ "$(id -u)" -ne 0 ] && root=(sudo)
    "${root[@]}" rm -rf -- /usr/share/sddm/themes/orbital /usr/share/sddm/themes/win11sddm
    copy_system "$orbital" "/usr/share/sddm/themes/orbital"
    "${root[@]}" chmod -R 755 /usr/share/sddm/themes/orbital
  fi
}

# --- manifest ---------------------------------------------------------------

ensure_python() {
  command -v python3 >/dev/null 2>&1 && return 0
  [ -f "$MANIFEST" ] || { echo "error: missing $MANIFEST" >&2; exit 1; }
  if ! sudo_prompt_ok; then
    echo "error: python3 is missing and sudo is unavailable to install it." >&2
    echo "       run the installer from a terminal so sudo can prompt." >&2
    exit 1
  fi
  warn "python3 not found; installing it to read the manifest"
  local -a pc
  pc="$(pacman_cmd)"
  # shellcheck disable=SC2206
  pc=($pc)
  "${pc[@]}" -S --needed --noconfirm python >/dev/null
  command -v python3 >/dev/null 2>&1 || { echo "error: python3 is required to read $MANIFEST" >&2; exit 1; }
}

require_manifest() {
  ensure_python
  [ -f "$MANIFEST" ] || { echo "error: missing $MANIFEST" >&2; exit 1; }
}

declare -a MANIFEST_REPO=() MANIFEST_AUR=()
declare -a INSTALL_REPO=() INSTALL_AUR=()
declare -A SKIP=()

load_manifest() {
  require_manifest
  local kind pkg
  MANIFEST_REPO=()
  MANIFEST_AUR=()
  while IFS='|' read -r kind pkg; do
    [ -n "$pkg" ] || continue
    case "$kind" in
      repo) MANIFEST_REPO+=("$pkg") ;;
      aur)  MANIFEST_AUR+=("$pkg") ;;
    esac
  done < <(python3 - "$MANIFEST" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
for pkg in data.get("packages", {}).get("repo", []):
    print("repo|%s" % pkg)
for pkg in data.get("packages", {}).get("aur", []):
    print("aur|%s" % pkg)
PY
  )
}

list_packages() {
  require_manifest
  python3 - "$MANIFEST" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
repo = data.get("packages", {}).get("repo", [])
aur = data.get("packages", {}).get("aur", [])
entries = [("REPOSITORY PACKAGES", p) for p in repo] + [("AUR PACKAGES", p) for p in aur]
total = len(entries)
w = len(str(total))
cells = []
for idx, (header, pkg) in enumerate(entries, 1):
    cells.append((header, "%*d) %s" % (w, idx, pkg)))
cell_w = max(len(c) for _, c in cells) + 2
per_row = max(1, 78 // cell_w)
current = None
row = []
def flush():
    if row:
        print("   " + "".join(c.ljust(cell_w) for c in row).rstrip())
        row.clear()
for header, cell in cells:
    if header != current:
        flush()
        current = header
        print("")
        print(header)
    row.append(cell)
    if len(row) == per_row:
        flush()
flush()
PY
}

generate_apps_file() {
  require_manifest
  mkdir -p "$(dirname -- "$APPS_FILE")"
  python3 - "$MANIFEST" "$APPS_FILE" <<'PY'
import json, sys
manifest, out = sys.argv[1], sys.argv[2]
config = json.load(open(manifest)).get("config", {})
with open(out, "w") as f:
    f.write("-- Generated by install.sh from software.json. Edit software.json, not this file.\n")
    f.write("return {\n")
    for key, value in config.items():
        f.write("  %s = %s,\n" % (key, json.dumps(value, ensure_ascii=False)))
    f.write("}\n")
print("wrote   %s" % out)
PY
}

# --- package selection ------------------------------------------------------

add_skip() {
  local id="$1"
  local seen
  for seen in "${SKIP[@]:-}"; do
    [ "$seen" = "$id" ] && return
  done
  SKIP["$id"]=1
}

skip_from_args() {
  local arg token
  local -a tokens=()
  for arg in "$@"; do
    read -r -a tokens <<< "${arg//,/ }"
    for token in "${tokens[@]:-}"; do
      [ -n "$token" ] || continue
      add_skip "$token"
    done
  done
}

prompt_skips() {
  section "Choose packages"
  log "these are the packages the installer will set up on this machine"
  hint "everything is installed unless you skip it below"
  echo
  list_packages
  echo
  hint "type the numbers or names of packages you do NOT want,"
  hint "separated by commas  —  example:  4,17,steam,odin"
  hint "press Enter alone to install everything"

  local answer token
  local -a tokens=()
  answer=""
  if read -r -p "  ${C_CYAN}${C_BOLD}Skip which packages?${C_RESET} " answer 2>/dev/null </dev/tty; then
    read -r -a tokens <<< "${answer//,/ }"
    for token in "${tokens[@]:-}"; do
      [ -n "$token" ] || continue
      if [[ "$token" =~ ^[0-9]+$ ]]; then
        local total=$(( ${#MANIFEST_REPO[@]} + ${#MANIFEST_AUR[@]} ))
        if [ "$token" -ge 1 ] && [ "$token" -le "$total" ]; then
          if [ "$token" -le "${#MANIFEST_REPO[@]}" ]; then
            add_skip "${MANIFEST_REPO[$((token - 1))]}"
          else
            add_skip "${MANIFEST_AUR[$((token - 1 - ${#MANIFEST_REPO[@]}))]}"
          fi
        else
          warn "  ignoring out-of-range number '$token'"
        fi
      else
        add_skip "$token"
      fi
    done
  else
    hint "non-interactive run: nothing will be skipped"
  fi
}

build_install_lists() {
  local pkg
  INSTALL_REPO=()
  INSTALL_AUR=()
  for pkg in "${MANIFEST_REPO[@]:-}"; do
    [ -n "${SKIP[$pkg]:-}" ] && continue
    INSTALL_REPO+=("$pkg")
  done
  for pkg in "${MANIFEST_AUR[@]:-}"; do
    [ -n "${SKIP[$pkg]:-}" ] && continue
    INSTALL_AUR+=("$pkg")
  done
}

has_pkg() {
  # True when a package is part of the active install set (manifest minus skips).
  local pkg="$1" p
  for p in "${INSTALL_REPO[@]:-}"; do
    [ "$p" = "$pkg" ] && return 0
  done
  for p in "${INSTALL_AUR[@]:-}"; do
    [ "$p" = "$pkg" ] && return 0
  done
  return 1
}

# --- AUR helper -------------------------------------------------------------

detect_aur_helper() {
  if command -v yay >/dev/null 2>&1; then
    AUR_HELPER="yay"
    return 0
  fi
  if command -v paru >/dev/null 2>&1; then
    AUR_HELPER="paru"
    return 0
  fi
  return 1
}

prompt_aur_helper() {
  echo
  hint "an AUR helper is needed for the AUR packages in the list"
  printf '   %s1)%s yay  %s(recommended)%s\n' "$C_BOLD" "$C_RESET" "$C_DIM" "$C_RESET"
  printf '   %s2)%s paru%s\n' "$C_BOLD" "$C_RESET" "$C_RESET"
  printf '   %ss)%s skip building an AUR helper%s\n' "$C_BOLD" "$C_RESET" "$C_DIM" "$C_RESET"
  local answer=""
  if read -r -p "  ${C_CYAN}${C_BOLD}Which AUR helper?${C_RESET} [1]: " answer 2>/dev/null </dev/tty; then
    :
  else
    log "  non-interactive; using yay"
  fi
  case "$answer" in
    2|paru|Paru|PARU) AUR_CHOICE="paru" ;;
    s|S|skip|Skip|SKIP) AUR_CHOICE="" ;;
    *) AUR_CHOICE="yay" ;;
  esac
}

install_aur_helper() {
  local helper="$1"
  if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" = "root" ]; then
    warn "cannot build $helper as root without a non-root target user; skipping"
    return 1
  fi

  local -a pc
  pc="$(pacman_cmd)"
  # shellcheck disable=SC2206
  pc=($pc)

  log "install build tools: base-devel git"
  if [ "$(id -u)" -ne 0 ] && ! sudo_prompt_ok; then
    warn "sudo unavailable; cannot install base-devel for the $helper build"
    return 1
  fi
  "${pc[@]}" -S --needed --noconfirm base-devel git

  local tmpdir
  tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-aur-helper.XXXXXX")"

  local -a run=()
  if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    chown -R "$TARGET_USER" "$tmpdir"
    run=(runuser -u "$TARGET_USER" -- env HOME="$TARGET_HOME")
  fi

  local build_pkg="$helper"
  [ "$helper" = "yay" ] && build_pkg="yay-bin"

  log "build $build_pkg from the AUR"
  "${run[@]}" git clone --depth 1 "https://aur.archlinux.org/${build_pkg}.git" "$tmpdir/$build_pkg"
  if [ "${#run[@]}" -gt 0 ]; then
    "${run[@]}" bash -c 'cd "$1" && makepkg -si --noconfirm' bash "$tmpdir/$build_pkg"
  else
    (cd "$tmpdir/$build_pkg" && makepkg -si --noconfirm)
  fi
  rm -rf "$tmpdir"

  if detect_aur_helper; then
    log "AUR helper ready: $AUR_HELPER"
  else
    warn "$helper was not found after build; AUR packages will be skipped"
  fi
}

AUR_CHOICE=""

ensure_aur_helper() {
  [ "${#INSTALL_AUR[@]}" -gt 0 ] || return 0
  section "AUR helper"
  if detect_aur_helper; then
    log "using AUR helper: $AUR_HELPER"
    return 0
  fi
  prompt_aur_helper
  if [ -z "$AUR_CHOICE" ]; then
    warn "AUR helper skipped; AUR packages will not be installed"
    return 1
  fi
  install_aur_helper "$AUR_CHOICE"
}

install_packages() {
  section "Installing packages"

  if [ "${#INSTALL_REPO[@]}" -gt 0 ]; then
    if ! sudo_prompt_ok; then
      warn "repository packages skipped: ${INSTALL_REPO[*]}"
      warn "install them manually with: pacman -S --needed ${INSTALL_REPO[*]}"
    else
      local -a valid=()
      local pkg
      for pkg in "${INSTALL_REPO[@]}"; do
        if pacman -Si --print-format '%n' "$pkg" >/dev/null 2>&1; then
          valid+=("$pkg")
        else
          warn "repo package not found in sync DBs, skipping: $pkg"
        fi
      done
      if [ "${#valid[@]}" -gt 0 ]; then
        local -a pc
        pc="$(pacman_cmd)"
        # shellcheck disable=SC2206
        pc=($pc)
        log "install repo packages: ${valid[*]}"
        "${pc[@]}" -S --needed --noconfirm "${valid[@]}"
      fi
    fi
  fi

  if [ "${#INSTALL_AUR[@]}" -gt 0 ]; then
    if ! detect_aur_helper; then
      warn "no AUR helper; skipped AUR packages: ${INSTALL_AUR[*]}"
      return 0
    fi
    log "install AUR packages with $AUR_HELPER: ${INSTALL_AUR[*]}"
    if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
      runuser -u "$TARGET_USER" -- env HOME="$TARGET_HOME" "$AUR_HELPER" -S --needed --noconfirm "${INSTALL_AUR[@]}"
    else
      "$AUR_HELPER" -S --needed --noconfirm "${INSTALL_AUR[@]}"
    fi
  fi
}

# --- post-install -----------------------------------------------------------

as_target_user() {
  if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    runuser -u "$TARGET_USER" -- env HOME="$TARGET_HOME" XDG_RUNTIME_DIR="/run/user/$TARGET_UID" "$@"
  else
    env HOME="$TARGET_HOME" "$@"
  fi
}

enable_system_service() {
  local unit="$1"
  local -a sudo_cmd=()
  if [ "$(id -u)" -ne 0 ]; then
    command -v sudo >/dev/null 2>&1 || { warn "sudo unavailable; cannot enable $unit"; return 0; }
    sudo_cmd=(sudo)
  fi
  if "${sudo_cmd[@]}" systemctl enable "$unit" >/dev/null 2>&1; then
    status set "systemd: $unit enabled"
  else
    warn "could not enable $unit"
  fi
}

post_install() {
  section "Services and post-install"
  local pkg dm=""

  for pkg in "${INSTALL_REPO[@]:-}" "${INSTALL_AUR[@]:-}"; do
    case "$pkg" in
      sddm|gdm|lightdm|greetd) dm="$pkg" ;;
      networkmanager) enable_system_service NetworkManager.service ;;
      connman)        enable_system_service connman.service ;;
      bluez)          enable_system_service bluetooth.service ;;
      power-profiles-daemon) enable_system_service power-profiles-daemon.service ;;
      tuned)          enable_system_service tuned.service ;;
      ufw)
        enable_system_service ufw.service
        if [ "$(id -u)" -eq 0 ]; then
          ufw --force enable >/dev/null 2>&1 && status set "ufw firewall enabled"
        elif sudo_prompt_ok; then
          sudo ufw --force enable >/dev/null 2>&1 && status set "ufw firewall enabled"
        fi
        ;;
      firewalld)      enable_system_service firewalld.service ;;
      tailscale)      enable_system_service tailscaled.service ;;
    esac
  done

  if [ -n "$dm" ]; then
    enable_system_service "$dm.service"
    local -a sudo_cmd=()
    if [ "$(id -u)" -ne 0 ]; then
      sudo_cmd=(sudo)
    fi
    if "${sudo_cmd[@]}" systemctl set-default graphical.target >/dev/null 2>&1; then
      status set "default target: graphical ($dm)"
    fi
  fi

  if has_pkg hyprpolkitagent; then
    if as_target_user systemctl --user enable hyprpolkitagent.service >/dev/null 2>&1; then
      status set "systemd --user: hyprpolkitagent enabled"
    else
      warn "could not enable hyprpolkitagent user service (it is also autostarted)"
    fi
  fi

  if has_pkg zsh && [ -x /usr/bin/zsh ]; then
    if [ "$(id -u)" -eq 0 ]; then
      chsh -s /usr/bin/zsh "$TARGET_USER" >/dev/null 2>&1 && status set "login shell for $TARGET_USER: zsh"
    elif sudo_prompt_ok; then
      sudo chsh -s /usr/bin/zsh "$TARGET_USER" >/dev/null 2>&1 && status set "login shell for $TARGET_USER: zsh"
    else
      warn "sudo unavailable; run 'chsh -s /usr/bin/zsh' manually"
    fi
  fi

  if has_pkg noto-fonts || has_pkg ttf-jetbrains-mono-nerd || has_pkg ttf-font-awesome; then
    if command -v fc-cache >/dev/null 2>&1; then
      log "refreshing font cache"
      fc-cache -f >/dev/null 2>&1 || warn "fc-cache failed"
    fi
  fi

  if has_pkg xdg-user-dirs && command -v xdg-user-dirs-update >/dev/null 2>&1; then
    as_target_user xdg-user-dirs-update >/dev/null 2>&1 || true
  fi
}

ensure_sudo() {
  if [ "$(id -u)" -eq 0 ]; then
    return 0
  fi
  sudo_prompt_ok && return 0
  warn "sudo unavailable; system files skipped"
  return 1
}

install_system_for_selection() {
  has_pkg sddm || { status skip "system files (sddm not selected)"; return 0; }
  if ensure_sudo; then
    install_system
  fi
}

confirm_install() {
  section "Installation plan"
  log "will install ${#INSTALL_REPO[@]} repository packages and ${#INSTALL_AUR[@]} AUR packages"
  if [ "${#SKIP[@]}" -gt 0 ]; then
    log "will skip: $(printf '%s\n' "${!SKIP[@]}" | sort | tr '\n' ' ')"
  fi
  hint "press Enter to start the installation · Ctrl-C to cancel"
  local answer=""
  read -r -p "  ${C_CYAN}${C_BOLD}Start installing?${C_RESET} " answer 2>/dev/null </dev/tty || true
}

# --- flows ------------------------------------------------------------------

fresh_install() {
  ensure_python
  banner "fresh install"
  load_manifest
  prompt_skips
  build_install_lists
  install_user
  confirm_install
  ensure_aur_helper || true
  generate_apps_file
  install_packages
  install_system_for_selection
  post_install
  set_preferences
}

skip_install() {
  if [ "$#" -eq 0 ]; then
    echo "error: --skip needs at least one package name" >&2
    exit 2
  fi
  ensure_python
  banner "fresh install (skips given)"
  load_manifest
  skip_from_args "$@"
  build_install_lists
  install_user
  confirm_install
  ensure_aur_helper || true
  generate_apps_file
  install_packages
  install_system_for_selection
  post_install
  set_preferences
}

case "${1:-}" in
  --fresh)
    shift
    fresh_install "$@"
    ;;
  --skip)
    shift
    skip_install "$@"
    ;;
  -h|--help)
    usage
    echo
    list_packages
    ;;
  "")
    banner "link only"
    install_user
    set_preferences
    ;;
  *)
    echo "error: unknown option '$1'" >&2
    usage >&2
    exit 2
    ;;
esac

finish
