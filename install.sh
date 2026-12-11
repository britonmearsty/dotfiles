#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

TARGET_HOME="$HOME"
if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ]; then
  TARGET_HOME="$(getent passwd "${SUDO_USER}" | cut -d: -f6)"
  [ -n "$TARGET_HOME" ] || TARGET_HOME="$HOME"
fi

link() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname -- "$dst")"

  if [ -L "$dst" ]; then
    local current
    current="$(readlink -- "$dst")"
    if [ "$current" = "$src" ]; then
      echo "ok      $dst"
      return
    fi
    rm -- "$dst"
  elif [ -e "$dst" ]; then
    local backup="$dst.bak.$(date +%Y%m%d%H%M%S)"
    mv -- "$dst" "$backup"
    echo "backup  $dst -> $backup"
  fi

  ln -s -- "$src" "$dst"
  echo "link    $dst -> $src"
}

copy_system() {
  local src="$1" dst="$2"
  if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "skip    $dst (run with sudo to install system files)"
    return
  fi
  mkdir -p "$(dirname -- "$dst")"
  if [ -d "$src" ]; then
    mkdir -p "$dst"
    cp -a -- "$src"/. "$dst"/
  else
    cp -a -- "$src" "$dst"
  fi
  echo "copy    $src -> $dst"
}

install_user() {
  # ~/.config/<name> -> dotfiles/.config/<name>
  if [ -d "$DOTFILES/.config" ]; then
    mkdir -p "$TARGET_HOME/.config"
    for src in "$DOTFILES/.config"/*; do
      [ -e "$src" ] || continue
      link "$src" "$TARGET_HOME/.config/$(basename -- "$src")"
    done
  fi

  # ~/.<name> -> dotfiles/home/.<name>
  if [ -d "$DOTFILES/home" ]; then
    for src in "$DOTFILES/home"/.* "$DOTFILES/home"/*; do
      [ -e "$src" ] || continue
      name="$(basename -- "$src")"
      [[ "$name" == "." || "$name" == ".." ]] && continue
      link "$src" "$TARGET_HOME/$name"
    done
  fi
}

install_system() {
  # System files (SDDM) - requires root. Run: sudo ./install.sh --system
  if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "error: --system requires root (run: sudo ./install.sh --system)" >&2
    exit 1
  fi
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

case "${1:-}" in
  --system)
    install_system
    ;;
  --all|"")
    install_user
    ;;
  *)
    echo "Usage: $0 [--system]" >&2
    exit 2
    ;;
esac

echo "Done."
