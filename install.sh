#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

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

# ~/.config/<name> -> dotfiles/.config/<name>
if [ -d "$DOTFILES/.config" ]; then
  mkdir -p "$HOME/.config"
  for src in "$DOTFILES/.config"/*; do
    [ -e "$src" ] || continue
    link "$src" "$HOME/.config/$(basename -- "$src")"
  done
fi

# ~/.<name> -> dotfiles/home/.<name>
if [ -d "$DOTFILES/home" ]; then
  for src in "$DOTFILES/home"/.* "$DOTFILES/home"/*; do
    [ -e "$src" ] || continue
    name="$(basename -- "$src")"
    [[ "$name" == "." || "$name" == ".." ]] && continue
    link "$src" "$HOME/$name"
  done
fi

echo "Done."
