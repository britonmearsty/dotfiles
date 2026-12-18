export PATH="$HOME/.local/bin:$PATH"
# Lines configured by zsh-newuser-install
HISTFILE=~/.histfile
HISTSIZE=1000
SAVEHIST=1000
# End of lines configured by zsh-newuser-install
# The following lines were added by compinstall
zstyle :compinstall filename "$HOME/.zshrc"

autoload -Uz compinit
compinit
# End of lines added by compinstall

# Zsh plugins shipped by the shell category; guard so startup never breaks
# when a plugin package is missing.
for _p in zsh-autosuggestions zsh-syntax-highlighting; do
  _f="/usr/share/zsh/plugins/${_p}/${_p}.zsh"
  [[ -r "$_f" ]] && source "$_f"
  unset _f
done
unset _p

# CLI aliases only when the matching tool is installed (modern-cli option).
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init zsh)"
command -v bat    >/dev/null 2>&1 && alias cat='bat'
command -v eza   >/dev/null 2>&1 && alias ls='eza --long --icons'
command -v zoxide >/dev/null 2>&1 && alias cd='z'
alias l='ls'
alias la='ls -a'
alias c='clear'
alias v='nvim'
alias md='mkdir'
alias rd='rm -rf'
alias vim='nvim'
alias zl='source ~/.zshrc'
alias cc='gcc'
alias cp='g++'

# ─────────────────────────────────────────────────────────────
#  Prompt — pure zsh, one line, no plugins
# ─────────────────────────────────────────────────────────────
autoload -Uz add-zsh-hook
PROMPT_EOL_MARK=''

# dir (last 2 parts) + branch/dirty (single git call) + →
_prompt_precmd() {
  local branch='' info head dirty
  if info=$(GIT_OPTIONAL_LOCKS=0 command git status --porcelain=v1 -b 2>/dev/null); then
    head=${info%%$'\n'*}
    dirty=''
    [[ $info == *$'\n'* ]] && dirty='*'
    head=${head#\#\# }              # strip "## "
    head=${head%%...*}               # strip upstream ref
    head=${head#No commits yet on }
    [[ $head == 'HEAD (no branch)' ]] && head='detached'
    branch="  %F{141}${head}${dirty}%f"
  fi
  PROMPT="%F{109}%2~%f${branch}  %(?.%F{114}.%F{203})→%f "
}
add-zsh-hook precmd _prompt_precmd

# local user binaries
export PATH="$HOME/.local/bin:$PATH"
export PATH="$HOME/.cargo/bin:$PATH"

# Spicetify, when present.
[[ -d "$HOME/.spicetify" ]] && export PATH="$PATH:$HOME/.spicetify"

# Android SDK: prefer the AUR system install, fall back to a home checkout.
if [[ -d /opt/android-sdk ]]; then
  export ANDROID_HOME=/opt/android-sdk
elif [[ -d "$HOME/android-sdk" ]]; then
  export ANDROID_HOME="$HOME/android-sdk"
fi
if [[ -n "${ANDROID_HOME:-}" ]]; then
  export ANDROID_SDK_ROOT="$ANDROID_HOME"
  export PATH="$PATH:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools"
fi

# Extra completions dropped into ~/.local/share (e.g. `am` from Android tools).
autoload -U bashcompinit
bashcompinit
for _f in "$HOME"/.local/share/bash-completion/completions/*; do
  [[ -r "$_f" ]] && source "$_f"
done
unset _f
