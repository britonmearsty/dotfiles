# Zsh configuration — linked from dotfiles/home/.zshrc

# Ensure login environment is present for non-login interactive shells.
if [[ ! -o login && -f "$HOME/.zprofile" ]]; then
  source "$HOME/.zprofile"
fi

# History
HISTFILE="$HOME/.zsh_history"
HISTSIZE=1000
SAVEHIST=1000
setopt HIST_IGNORE_DUPS HIST_IGNORE_SPACE SHARE_HISTORY

# Basic options
setopt AUTO_CD INTERACTIVE_COMMENTS
bindkey -e

# Completion
autoload -Uz compinit
compinit -C

# CLI aliases for the tools installed by software.json.
alias cat='bat'
alias ls='eza --long --icons'
alias l='ls'
alias la='ls -a'
alias c='clear'
alias v='nvim'
alias vim='nvim'
alias md='mkdir'
alias rd='rm -rf'
alias cd='z'
alias cc='gcc'
alias zl='source ~/.zshrc'
alias c++='g++'

# zoxide (`z`, `zi`)
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
fi

# Starship prompt
if command -v starship >/dev/null 2>&1; then
  eval "$(starship init zsh)"
fi

# No blank line on first prompt; add one before subsequent prompts.
_prompt_spacer() {
  if (( ${_prompt_seen:-0} )); then
    print
  else
    _prompt_seen=1
  fi
}
precmd_functions+=(_prompt_spacer)

# Autosuggestions (accept with right arrow / End)
if [[ -r /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#565f89'
  source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
fi

# Syntax highlighting (must be sourced last)
if [[ -r /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
  source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
fi
