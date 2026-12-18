#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST="$DOTFILES/software.json"

TARGET_HOME="$HOME"
TARGET_USER="$(id -un)"
if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ]; then
  TARGET_HOME="$(getent passwd "${SUDO_USER}" | cut -d: -f6)"
  [ -n "$TARGET_HOME" ] || TARGET_HOME="$HOME"
  TARGET_USER="$SUDO_USER"
fi

APPS_FILE="$TARGET_HOME/.config/hypr/apps.lua"
AUR_HELPER=""
AUR_CHOICE=""
INSTALL_MODE=""

log()  { printf '%s\n' "$*"; }
warn() { printf 'warn    %s\n' "$*" >&2; }

usage() {
  cat <<EOF
Usage: $0 [--fresh] [--software ID|CATEGORY ...]

  (no flags)        Link dotfiles into $TARGET_HOME
  --fresh           Link dotfiles, install system files, set up yay/paru,
                    then ask for default or manual software selection
  --software ...    Install only the listed software IDs or categories
                    (a category installs every option in it)
  -h, --help        Show this help and the available software

--fresh first asks: 1) default = every category's recommended option (*),
                    2) manual = pick software category by category.
Manual prompts accept multiple choices: "1,3", "all", Enter for the primary.

Software choices live in $MANIFEST.
EOF
}

link() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname -- "$dst")"

  if [ -L "$dst" ]; then
    local current
    current="$(readlink -- "$dst")"
    if [ "$current" = "$src" ]; then
      log "ok      $dst"
      return
    fi
    rm -- "$dst"
  elif [ -e "$dst" ]; then
    local backup="$dst.bak.$(date +%Y%m%d%H%M%S)"
    mv -- "$dst" "$backup"
    log "backup  $dst -> $backup"
  fi

  ln -s -- "$src" "$dst"
  log "link    $dst -> $src"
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
  log "copy    $src -> $dst"
}

set_preferences() {
  if ! command -v gsettings >/dev/null 2>&1; then
    log "skip    dark mode preference (gsettings not found)"
    return
  fi

  local uid bus
  uid="$(id -u "$TARGET_USER" 2>/dev/null || id -u)"
  bus="unix:path=/run/user/$uid/bus"

  local -a run=()
  if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    run=(runuser -u "$TARGET_USER" --)
  fi

  if "${run[@]}" env HOME="$TARGET_HOME" DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-$bus}" \
       gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'; then
    log "set     org.gnome.desktop.interface color-scheme = prefer-dark"
  else
    warn "could not set dark mode preference"
  fi
}

install_user() {
  if [ -d "$DOTFILES/.config" ]; then
    mkdir -p "$TARGET_HOME/.config"
    for src in "$DOTFILES/.config"/*; do
      [ -e "$src" ] || continue
      link "$src" "$TARGET_HOME/.config/$(basename -- "$src")"
    done
  fi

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

# --- software manifest -------------------------------------------------------

require_python() {
  if ! command -v python3 >/dev/null 2>&1; then
    echo "error: python3 is required to read $MANIFEST" >&2
    exit 1
  fi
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
  printf '\nChoose installation mode:\n'
  printf '  1) Default - install the recommended option in every category\n'
  printf '  2) Manual - pick software category by category\n'
  local answer=""
  if read -r -p "  Choose 1-2 [default: 1]: " answer 2>/dev/null </dev/tty; then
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

    printf '\n%s [%s]\n' "${CATEGORY_NAME[$cat]}" "$cat"
    default_index=1
    for i in "${!opts[@]}"; do
      opt="${opts[$i]}"
      [ "$opt" = "$primary" ] && default_index=$((i + 1))
      printf '  %d) %-24s %s\n' "$((i + 1))" "${OPTION_NAME[$opt]}" "${opt}"
    done

    answer=""
    if read -r -p "  Choose 1-${#opts[@]} (Enter=$default_index, a=all, s=skip; comma-separated for multiple): " answer 2>/dev/null </dev/tty; then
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
  python3 - "$MANIFEST" "$APPS_FILE" "${SELECTED[@]}" <<'PY'
import json, sys
manifest, out, ids = sys.argv[1], sys.argv[2], sys.argv[3:]
data = json.load(open(manifest))
config = {}
# First selected option in a category wins for config defaults.
for sid in ids:
    for c in data["categories"]:
        for s in c["software"]:
            if s["id"] == sid:
                for key, value in s.get("config", {}).items():
                    config.setdefault(key, value)
with open(out, "w") as f:
    f.write("-- Generated by install.sh from software.json. Edit software.json, not this file.\n")
    f.write("return {\n")
    for key, value in config.items():
        f.write("  %s = %s,\n" % (key, json.dumps(value, ensure_ascii=False)))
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
  printf '\nNo AUR helper found. Choose one to install:\n'
  printf '  1) yay (default)\n  2) paru\n  s) skip (AUR packages will be skipped)\n'
  local answer=""
  if read -r -p "  Choose 1-2 [default: 1]: " answer 2>/dev/null </dev/tty; then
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
  local -a pacman_cmd=(pacman)
  if [ "$(id -u)" -ne 0 ]; then
    command -v sudo >/dev/null 2>&1 || { echo "error: sudo is needed to install $helper" >&2; exit 1; }
    pacman_cmd=(sudo pacman)
  fi

  log "install build tools: base-devel git"
  "${pacman_cmd[@]}" -S --needed --noconfirm base-devel git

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
  for id in "${SELECTED[@]}"; do
    IFS=',' read -r -a pkgs <<< "${OPTION_AUR[$id]:-}"
    for pkg in "${pkgs[@]}"; do
      [ -n "$pkg" ] && return 0
    done
  done
  return 1
}

install_packages() {
  [ "${#SELECTED[@]}" -gt 0 ] || return 0

  local -a repo=() aur=()
  local -A seen_repo=() seen_aur=()
  local id pkg
  local -a pkgs=()

  for id in "${SELECTED[@]}"; do
    IFS=',' read -r -a pkgs <<< "${OPTION_REPO[$id]:-}"
    for pkg in "${pkgs[@]}"; do
      [ -n "$pkg" ] || continue
      if [ -z "${seen_repo[$pkg]:-}" ]; then
        repo+=("$pkg")
        seen_repo["$pkg"]=1
      fi
    done
    IFS=',' read -r -a pkgs <<< "${OPTION_AUR[$id]:-}"
    for pkg in "${pkgs[@]}"; do
      [ -n "$pkg" ] || continue
      if [ -z "${seen_aur[$pkg]:-}" ]; then
        aur+=("$pkg")
        seen_aur["$pkg"]=1
      fi
    done
  done

  if [ "${#repo[@]}" -gt 0 ]; then
    local -a pacman_cmd=(pacman)
    if [ "$(id -u)" -ne 0 ]; then
      command -v sudo >/dev/null 2>&1 || { echo "error: sudo is needed to install packages" >&2; exit 1; }
      pacman_cmd=(sudo pacman)
    fi
    log "install repo packages: ${repo[*]}"
    "${pacman_cmd[@]}" -S --needed --noconfirm "${repo[@]}"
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

fresh_install() {
  if [ "$#" -gt 0 ]; then
    echo "error: --fresh takes no arguments (use --software for specific software)" >&2
    exit 2
  fi
  prompt_install_mode
  install_user
  if ensure_sudo; then
    install_system
  fi
  ensure_aur_helper || true
  load_software
  if [ "$INSTALL_MODE" = "manual" ]; then
    prompt_software
  else
    select_defaults
  fi
  generate_apps_file
  install_packages
  set_preferences
}

software_install() {
  if [ "$#" -eq 0 ]; then
    echo "error: --software needs at least one software ID or category" >&2
    usage >&2
    exit 2
  fi
  load_software
  resolve_selections "$@"
  if selections_have_aur; then
    ensure_aur_helper || true
  fi
  generate_apps_file
  install_packages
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
    install_user
    set_preferences
    ;;
  *)
    echo "error: unknown option '$1'" >&2
    usage >&2
    exit 2
    ;;
esac

log "Done."
