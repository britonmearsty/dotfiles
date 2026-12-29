# Zsh login environment — linked from dotfiles/home/.zprofile

_path_prepend() {
  local dir="$1"
  [[ -d "$dir" ]] || return 0
  case ":$PATH:" in
    *":$dir:"*) ;;
    *) PATH="$dir:$PATH" ;;
  esac
}

_path_append() {
  local dir="$1"
  [[ -d "$dir" ]] || return 0
  case ":$PATH:" in
    *":$dir:"*) ;;
    *) PATH="$PATH:$dir" ;;
  esac
}

# Local user binaries first, then interactive tools.
_path_prepend "$HOME/.local/bin"
_path_prepend "$HOME/.cargo/bin"

# Spicetify, when present.
_path_append "$HOME/.spicetify"

# Android SDK: prefer the AUR system install, fall back to a home checkout.
if [ -d /opt/android-sdk ]; then
  export ANDROID_HOME=/opt/android-sdk
  export ANDROID_SDK_ROOT=/opt/android-sdk
elif [ -d "$HOME/android-sdk" ]; then
  export ANDROID_HOME="$HOME/android-sdk"
  export ANDROID_SDK_ROOT="$HOME/android-sdk"
fi
if [ -n "${ANDROID_HOME:-}" ]; then
  _path_append "$ANDROID_HOME/cmdline-tools/latest/bin"
  _path_append "$ANDROID_HOME/platform-tools"
fi

export PATH
unset -f _path_prepend _path_append
