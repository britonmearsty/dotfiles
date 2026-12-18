# Lines configured by zsh-newuser-install
HISTFILE=~/.histfile
HISTSIZE=1000
SAVEHIST=1000
# End of lines configured by zsh-newuser-install
# The following lines were added by compinstall
zstyle :compinstall filename '/home/briton/.zshrc'

autoload -Uz compinit
compinit
# End of lines added by compinstall
source "/usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh"
source "/usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"

eval "$(zoxide init zsh)"
alias cat='bat'
alias ls='eza --long --icons'
alias cd='z'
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
    head=${head%%...*}              # strip upstream ref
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

export PATH=$PATH:/home/briton/.spicetify
autoload bashcompinit
bashcompinit

export ANDROID_HOME="$HOME/android-sdk" # or /opt/android-sdk if using the AUR package
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$PATH:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools"
autoload bashcompinit
bashcompinit
source "/home/briton/.local/share/bash-completion/completions/am"
