# shellcheck shell=bash
# Arch Linux — sourced from ~/.zshrc

### Zsh plugins (guarded so fresh machines don't error before packages exist)
# shellcheck source=/dev/null
[[ -f /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh ]] &&
  source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh

### zsh-syntax-highlighting path — sourced at the end of ~/.zshrc (upstream
### guidance: syntax highlighting loads last)
# shellcheck source=/dev/null
[[ -f /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] &&
  _zsh_syntax_highlighting=/usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

### Aliases
alias update='sudo pacman -Syu --noconfirm && yay -Syu --noconfirm && sudo pacman -Rns $(pacman -Qtdq) --noconfirm'
