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
AUR_CHOICE=""
INSTALL_MODE=""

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
  C_MAGENTA=$'\033[35m'
else
  C_RESET='' C_BOLD='' C_DIM=''
  C_BLUE='' C_CYAN='' C_GREEN=''
  C_YELLOW='' C_RED='' C_MAGENTA=''
fi

if [[ "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" == *[Uu][Tt][Ff]* || "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" == *[Uu][Tt][Ff]8 ]]; then
  ICON_OK='✓' ICON_LINK='→' ICON_WARN='!' ICON_ARROW='▸' LINE_CHAR='─'
else
  ICON_OK='+' ICON_LINK='->' ICON_WARN='!' ICON_ARROW='>' LINE_CHAR='-'
fi

log()  { printf '%s%s%s\n' "$C_DIM" "$*" "$C_RESET"; }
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
  local subtitle="$1" line
  printf -v line '%*s' 48 ''
  line="${line// /$LINE_CHAR}"
  printf '\n%s╭%s╮%s\n' "$C_CYAN" "$line" "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" 'CHERUU INSTALLER' "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" "$subtitle" "$C_RESET"
  printf '%s│  %-46s│%s\n' "$C_CYAN" "target: $TARGET_HOME" "$C_RESET"
  printf '%s╰%s╯%s\n' "$C_CYAN" "$line" "$C_RESET"
}

option_line() {
  local index="$1" name="$2" id="$3" primary="$4"
  local color="$C_DIM" marker=' '
  if [ "$id" = "$primary" ]; then
    color="$C_GREEN" marker='*'
  fi
  printf '  %s%s%s %2d) %s%-26s%s %s%s%s\n' \
    "$color" "$marker" "$C_RESET" "$index" "$C_BOLD" "$name" "$C_RESET" "$C_DIM" "$id" "$C_RESET"
}

finish() {
  printf '\n%s%s Cheruu Installer · Done.%s  %smode: %s  ·  target: %s  ·  selected: %d%s\n' \
    "$C_GREEN" "$C_BOLD" "$C_RESET" "$C_DIM" "${INSTALL_MODE:-software}" "$TARGET_HOME" "${#SELECTED[@]}" "$C_RESET"
}

usage() {
  cat <<EOF
Cheruu Installer

Usage: $0 [--fresh] [--software ID|CATEGORY ...]

  (no flags)        Link dotfiles into $TARGET_HOME
  --fresh           Link dotfiles, install system files, set up yay/paru,
                    select software, install it, enable the related
                    system/user services, then apply preferences
  --software ...    Install only the listed software IDs or categories
                    (a category installs every option in it)
  -h, --help        Show this help and the available software

--fresh first asks: 1) default = every category's recommended option (*),
                    2) manual = pick software category by category.
Manual prompts accept multiple choices: "1,3", "all", Enter for the primary.
Colors are used only on a TTY; set NO_COLOR=1 to disable them.

Service enablement: when a selected package provides one, the matching
systemd unit is enabled (sddm, NetworkManager, bluetooth, ufw, ...), the
graphical target is set when a display manager is chosen, and zsh becomes
the login shell when the zsh option is picked.

Software choices live in $MANIFEST.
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
  # Refresh the sudo timestamp once (interactive prompt when needed) so the
  # later pacman/systemctl calls never fail mid-install.
  [ "$(id -u)" -eq 0 ] && return 0
  command -v sudo >/dev/null 2>&1 || return 1
  sudo -v >/dev/null 2>&1
}

require_sudo_for_packages() {
  if sudo_prompt_ok; then
    return 0
  fi
  warn "sudo credentials are required to install repository packages."
  warn "run the installer in a terminal (sudo will prompt), or configure"
  warn "passwordless sudo; skipping repository package installation."
  return 1
}

as_target_user() {
  # Run a command as TARGET_USER with its runtime dir set (for --user units).
  if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    runuser -u "$TARGET_USER" -- env HOME="$TARGET_HOME" XDG_RUNTIME_DIR="/run/user/$TARGET_UID" "$@"
  else
    env HOME="$TARGET_HOME" "$@"
  fi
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
  # Copy (not link) a directory whose contents are mutated at runtime.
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
  # Render a repo template into the target home, replacing __HOME__.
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
         gsettings set "${args[@]}"; then
      status set "${args[@]}"
    else
      warn "could not set preference: ${args[*]}"
    fi
  done
}

# --- user files -------------------------------------------------------------

# Config directories whose files are rewritten by runtime scripts must be
# copied instead of symlinked, so the repo tree never gets dirtied.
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
  # generated at runtime inside the target copy.
  local wb="$TARGET_HOME/.config/waybar"
  if [ -L "$wb" ]; then
    rm -- "$wb"
    status backup "replaced symlink $wb with a runtime copy"
  fi
  mkdir -p "$wb"
  for name in config-horizontal.jsonc config-vertical.jsonc style-horizontal.css style-vertical.css; do
    src="$DOTFILES/.config/waybar/$name"
    [ -f "$src" ] && cp -f -- "$src" "$wb/$name"
  done
  [ -f "$wb/config.jsonc" ] || cp -- "$wb/config-horizontal.jsonc" "$wb/config.jsonc"
  [ -f "$wb/style.css" ] || cp -- "$wb/style-horizontal.css" "$wb/style.css"
  [ -f "$wb/.mode" ] || printf 'horizontal\n' > "$wb/.mode"
  [ -f "$wb/.bg" ] || printf 'opaque\n' > "$wb/.bg"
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
}

install_system() {
  section "System files"
  if [ -f "$DOTFILES/system/sddm/sddm.conf" ]; then
    copy_system "$DOTFILES/system/sddm/sddm.conf" "/etc/sddm.conf"
  fi
  if [ -d "$DOTFILES/system/sddm/themes" ]; then
    for theme in "$DOTFILES/system/sddm/themes"/*; do
      [ -d "$theme" ] || continue
      copy_system "$theme" "/usr/share/sddm/themes/$(basename -- "$theme")"
    done
  fi
}

# --- software manifest ------------------------------------------------------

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

require_python() {
  ensure_python
  [ -f "$MANIFEST" ] || { echo "error: missing $MANIFEST" >&2; exit 1; }
}

list_software() {
  require_python
  python3 - "$MANIFEST" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
for c in data["categories"]:
    print(f'{c["id"]} ({c["name"]})')
    for s in c["software"]:
        mark = "*" if s["id"] == c["primary"] else " "
        aur = ",".join(s.get("aur", []))
        extra = f" [aur: {aur}]" if aur else ""
        print(f'  {mark} {s["id"]:<16} {s["name"]}{extra}')
PY
}

declare -A CATEGORY_NAME CATEGORY_PRIMARY CATEGORY_OPTIONS
declare -A OPTION_NAME OPTION_CATEGORY OPTION_REPO OPTION_AUR
declare -a CATEGORIES=()
declare -a SELECTED=()

load_software() {
  require_python
  local cat catname primary opt optname repo aur
  while IFS='|' read -r cat catname primary opt optname repo aur; do
    [ -n "$cat" ] || continue
    if [ -z "${CATEGORY_NAME[$cat]:-}" ]; then
      CATEGORIES+=("$cat")
    fi
    CATEGORY_NAME["$cat"]="$catname"
    CATEGORY_PRIMARY["$cat"]="$primary"
    OPTION_CATEGORY["$opt"]="$cat"
    OPTION_NAME["$opt"]="$optname"
    OPTION_REPO["$opt"]="$repo"
    OPTION_AUR["$opt"]="$aur"
    CATEGORY_OPTIONS["$cat"]="${CATEGORY_OPTIONS[$cat]:-} $opt"
  done < <(python3 - "$MANIFEST" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
for c in data["categories"]:
    for s in c["software"]:
        print("|".join((c["id"], c["name"], c["primary"], s["id"], s["name"],
                        ",".join(s.get("repo", [])), ",".join(s.get("aur", [])))))
PY
  )
}

add_selection() {
  local id="$1"
  local seen
  for seen in "${SELECTED[@]:-}"; do
    [ "$seen" = "$id" ] && return
  done
  SELECTED+=("$id")
}

prompt_install_mode() {
  section "Installation mode"
  option_line 1 'Default - recommended option in every category' default default
  option_line 2 'Manual - pick software category by category' manual default
  local answer=""
  if read -r -p "  ${C_CYAN}Choose${C_RESET} 1-2 [default: 1]: " answer 2>/dev/null </dev/tty; then
    :
  else
    log "  non-interactive; using default"
  fi
  case "$answer" in
    2|manual|Manual|MANUAL) INSTALL_MODE="manual" ;;
    *) INSTALL_MODE="default" ;;
  esac
  log "installation mode: $INSTALL_MODE"
}

select_defaults() {
  local cat
  for cat in "${CATEGORIES[@]}"; do
    add_selection "${CATEGORY_PRIMARY[$cat]}"
  done
}

prompt_software() {
  local cat i opt answer default_index token
  local -a opts=() tokens=() picks=()
  for cat in "${CATEGORIES[@]}"; do
    opts=()
    local primary="${CATEGORY_PRIMARY[$cat]}"
    # shellcheck disable=SC2206
    opts=(${CATEGORY_OPTIONS[$cat]:-})
    [ "${#opts[@]}" -gt 0 ] || continue

    section "${CATEGORY_NAME[$cat]} [$cat]"
    default_index=1
    for i in "${!opts[@]}"; do
      opt="${opts[$i]}"
      [ "$opt" = "$primary" ] && default_index=$((i + 1))
      option_line "$((i + 1))" "${OPTION_NAME[$opt]}" "$opt" "$primary"
    done

    answer=""
    if read -r -p "  ${C_CYAN}Choose${C_RESET} 1-${#opts[@]} (Enter=$default_index, a=all, s=skip; comma-separated for multiple): " answer 2>/dev/null </dev/tty; then
      :
    else
      log "  non-interactive; using ${primary}"
      answer=""
    fi

    picks=()
    case "$answer" in
      s|S|skip|Skip|SKIP)
        log "  skipped"
        continue
        ;;
      a|A|all|ALL|All)
        picks=("${opts[@]}")
        ;;
      "")
        picks=("$primary")
        ;;
      *)
        read -r -a tokens <<< "${answer//,/ }"
        for token in "${tokens[@]}"; do
          if [[ "$token" =~ ^[0-9]+$ ]] && [ "$token" -ge 1 ] && [ "$token" -le "${#opts[@]}" ]; then
            picks+=("${opts[$((token - 1))]}")
          else
            warn "  invalid choice '$token'"
          fi
        done
        if [ "${#picks[@]}" -eq 0 ]; then
          warn "  using ${primary}"
          picks=("$primary")
        fi
        ;;
    esac

    for opt in "${picks[@]}"; do
      add_selection "$opt"
    done
  done
}

resolve_selections() {
  local arg opt
  local -a opts=()
  for arg in "$@"; do
    if [ -n "${CATEGORY_NAME[$arg]:-}" ]; then
      # shellcheck disable=SC2206
      opts=(${CATEGORY_OPTIONS[$arg]:-})
      for opt in "${opts[@]}"; do
        add_selection "$opt"
      done
    elif [ -n "${OPTION_CATEGORY[$arg]:-}" ]; then
      add_selection "$arg"
    else
      echo "error: unknown software/category '$arg'" >&2
      echo "run '$0 --help' to list valid names" >&2
      exit 2
    fi
  done
}

generate_apps_file() {
  require_python
  mkdir -p "$(dirname -- "$APPS_FILE")"
  python3 - "$MANIFEST" "$APPS_FILE" "${SELECTED[@]:-}" <<'PY'
import json, os, re, sys
manifest, out, ids = sys.argv[1], sys.argv[2], sys.argv[3:]
data = json.load(open(manifest))
config = {}
# Keep values already present in apps.lua so partial runs never drop
# previously chosen defaults.
if os.path.exists(out):
    for line in open(out):
        m = re.match(r"^\s*([A-Za-z_]\w*)\s*=\s*(.+),\s*$", line)
        if m and m.group(1) != "return":
            config.setdefault(m.group(1), m.group(2))
# First selected option in a category wins for new keys.
for sid in ids:
    for c in data["categories"]:
        for s in c["software"]:
            if s["id"] == sid:
                for key, value in s.get("config", {}).items():
                    config.setdefault(key, json.dumps(value, ensure_ascii=False))
with open(out, "w") as f:
    f.write("-- Generated by install.sh from software.json. Edit software.json, not this file.\n")
    f.write("return {\n")
    for key, value in config.items():
        f.write("  %s = %s,\n" % (key, value))
    f.write("}\n")
print("wrote   %s" % out)
PY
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
  option_line 1 'yay (default)' yay yay
  option_line 2 'paru' paru yay
  printf '     %ss%s skip AUR packages\n' "$C_DIM" "$C_RESET"
  local answer=""
  if read -r -p "  ${C_CYAN}Choose${C_RESET} 1-2 [default: 1]: " answer 2>/dev/null </dev/tty; then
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

  log "build $helper from the AUR"
  "${run[@]}" git clone --depth 1 "https://aur.archlinux.org/${helper}.git" "$tmpdir/$helper"
  if [ "${#run[@]}" -gt 0 ]; then
    "${run[@]}" bash -c 'cd "$1" && makepkg -si --noconfirm' bash "$tmpdir/$helper"
  else
    (cd "$tmpdir/$helper" && makepkg -si --noconfirm)
  fi
  rm -rf "$tmpdir"

  if detect_aur_helper; then
    log "AUR helper ready: $AUR_HELPER"
  else
    warn "$helper was not found after build; AUR packages will be skipped"
  fi
}

ensure_aur_helper() {
  section "AUR helper"
  if detect_aur_helper; then
    log "using AUR helper: $AUR_HELPER"
    return 0
  fi
  prompt_aur_helper
  if [ -z "$AUR_CHOICE" ]; then
    warn "AUR helper skipped"
    return 1
  fi
  install_aur_helper "$AUR_CHOICE"
}

selections_have_aur() {
  local id pkg
  local -a pkgs=()
  for id in "${SELECTED[@]:-}"; do
    IFS=',' read -r -a pkgs <<< "${OPTION_AUR[$id]:-}"
    for pkg in "${pkgs[@]}"; do
      [ -n "$pkg" ] && return 0
    done
  done
  return 1
}

install_packages() {
  [ "${#SELECTED[@]}" -gt 0 ] || return 0
  section "Installing packages"

  local -a repo=() aur=()
  local -A seen_repo=() seen_aur=()
  local id pkg
  local -a pkgs=()

  for id in "${SELECTED[@]}"; do
    IFS=',' read -r -a pkgs <<< "${OPTION_REPO[$id]:-}"
    for pkg in "${pkgs[@]:-}"; do
      [ -n "$pkg" ] || continue
      if [ -z "${seen_repo[$pkg]:-}" ]; then
        repo+=("$pkg")
        seen_repo["$pkg"]=1
      fi
    done
    IFS=',' read -r -a pkgs <<< "${OPTION_AUR[$id]:-}"
    for pkg in "${pkgs[@]:-}"; do
      [ -n "$pkg" ] || continue
      if [ -z "${seen_aur[$pkg]:-}" ]; then
        aur+=("$pkg")
        seen_aur["$pkg"]=1
      fi
    done
  done

  if [ "${#repo[@]}" -gt 0 ]; then
    if ! sudo_prompt_ok; then
      warn "repository packages skipped: ${repo[*]}"
      warn "install them manually with: pacman -S --needed ${repo[*]}"
    else
      # Drop names missing from the sync DBs so one typo cannot abort the
      # whole transaction; report what was dropped.
      local -a valid=()
      for pkg in "${repo[@]}"; do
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

  if [ "${#aur[@]}" -gt 0 ]; then
    if ! detect_aur_helper; then
      warn "no AUR helper; skipped AUR packages: ${aur[*]}"
      return 0
    fi
    log "install AUR packages with $AUR_HELPER: ${aur[*]}"
    if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
      runuser -u "$TARGET_USER" -- env HOME="$TARGET_HOME" "$AUR_HELPER" -S --needed --noconfirm "${aur[@]}"
    else
      "$AUR_HELPER" -S --needed --noconfirm "${aur[@]}"
    fi
  fi
}

# --- post-install: services, shell, caches ----------------------------------

selected_packages() {
  # Print every repo/aur package name covered by the current selection.
  # Repo/aur lists arrive comma-joined from the manifest reader, so split on
  # commas exactly like install_packages does.
  local id pkg
  local -a pkgs=()
  local -A seen=()
  for id in "${SELECTED[@]:-}"; do
    IFS=',' read -r -a pkgs <<< "${OPTION_REPO[$id]:-}"
    for pkg in "${pkgs[@]:-}"; do
      [ -n "$pkg" ] || continue
      [ -n "${seen[$pkg]:-}" ] && continue
      seen["$pkg"]=1
      printf '%s\n' "$pkg"
    done
    IFS=',' read -r -a pkgs <<< "${OPTION_AUR[$id]:-}"
    for pkg in "${pkgs[@]:-}"; do
      [ -n "$pkg" ] || continue
      [ -n "${seen[$pkg]:-}" ] && continue
      seen["$pkg"]=1
      printf '%s\n' "$pkg"
    done
  done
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

selection_has() {
  local pkg="$1" p
  while IFS= read -r p; do
    [ "$p" = "$pkg" ] && return 0
  done < <(selected_packages)
  return 1
}

post_install() {
  section "Services and post-install"
  local pkg dm=""

  while IFS= read -r pkg; do
    [ -n "$pkg" ] || continue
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
      nftables)       warn "nftables installed but not enabled (no default ruleset chosen)" ;;
    esac
  done < <(selected_packages)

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

  if selection_has hyprpolkitagent; then
    if as_target_user systemctl --user enable hyprpolkitagent.service >/dev/null 2>&1; then
      status set "systemd --user: hyprpolkitagent enabled"
    else
      warn "could not enable hyprpolkitagent user service (it is also autostarted)"
    fi
  fi

  if selection_has zsh && [ -x /usr/bin/zsh ]; then
    if [ "$(id -u)" -eq 0 ]; then
      chsh -s /usr/bin/zsh "$TARGET_USER" >/dev/null 2>&1 && status set "login shell for $TARGET_USER: zsh"
    elif sudo_prompt_ok; then
      sudo chsh -s /usr/bin/zsh "$TARGET_USER" >/dev/null 2>&1 && status set "login shell for $TARGET_USER: zsh"
    else
      warn "sudo unavailable; run 'chsh -s /usr/bin/zsh' manually"
    fi
  fi

  if selection_has noto-fonts || selection_has ttf-jetbrains-mono-nerd || selection_has ttf-font-awesome; then
    if command -v fc-cache >/dev/null 2>&1; then
      log "refreshing font cache"
      fc-cache -f >/dev/null 2>&1 || warn "fc-cache failed"
    fi
  fi

  if command -v xdg-user-dirs-update >/dev/null 2>&1; then
    as_target_user xdg-user-dirs-update >/dev/null 2>&1 || true
  fi
}

selection_includes() {
  local id
  for id in "${SELECTED[@]:-}"; do
    [ "$id" = "$1" ] && return 0
  done
  return 1
}

ensure_sudo() {
  if [ "$(id -u)" -eq 0 ]; then
    return 0
  fi
  if command -v sudo >/dev/null 2>&1 && sudo -v; then
    return 0
  fi
  warn "sudo unavailable; system files skipped"
  return 1
}

install_system_for_selection() {
  # SDDM config/theme only make sense when SDDM itself is selected.
  selection_includes sddm || { status skip "system files (sddm not selected)"; return 0; }
  if ensure_sudo; then
    install_system
  fi
}

fresh_install() {
  if [ "$#" -gt 0 ]; then
    echo "error: --fresh takes no arguments (use --software for specific software)" >&2
    exit 2
  fi
  ensure_python
  prompt_install_mode
  banner "fresh install - $INSTALL_MODE"
  install_user
  ensure_aur_helper || true
  section "Software selection"
  load_software
  if [ "$INSTALL_MODE" = "manual" ]; then
    prompt_software
  else
    select_defaults
  fi
  generate_apps_file
  install_packages
  install_system_for_selection
  post_install
  set_preferences
}

software_install() {
  if [ "$#" -eq 0 ]; then
    echo "error: --software needs at least one software ID or category" >&2
    usage >&2
    exit 2
  fi
  ensure_python
  banner "software install"
  section "Software selection"
  load_software
  resolve_selections "$@"
  if selections_have_aur; then
    ensure_aur_helper || true
  fi
  generate_apps_file
  install_packages
  install_system_for_selection
  post_install
}

case "${1:-}" in
  --fresh)
    shift
    fresh_install "$@"
    ;;
  --software)
    shift
    software_install "$@"
    ;;
  -h|--help)
    usage
    echo
    list_software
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
