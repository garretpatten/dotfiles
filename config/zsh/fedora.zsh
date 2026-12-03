# shellcheck shell=bash
# Fedora — sourced from ~/.zshrc

### Zsh plugins (guarded so fresh machines don't error before packages exist)
# shellcheck source=/dev/null
[[ -f /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] &&
  source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh

### zsh-syntax-highlighting path — sourced at the end of ~/.zshrc (upstream
### guidance: syntax highlighting loads last)
# shellcheck source=/dev/null
[[ -f /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] &&
  _zsh_syntax_highlighting=/usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

### Aliases
alias update="sudo dnf upgrade --refresh -y && sudo flatpak update -y && sudo dnf autoremove -y && sudo dnf clean all"
