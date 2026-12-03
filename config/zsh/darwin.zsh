# shellcheck shell=bash
# macOS — sourced from ~/.zshrc (Homebrew layout)

### Homebrew prefix (Apple Silicon /opt/homebrew, Intel /usr/local; bare
### /usr/local exists on most Macs, so detect the Homebrew checkout itself)
if [[ -d /opt/homebrew ]]; then
  _brew_prefix=/opt/homebrew
elif [[ -d /usr/local/Homebrew ]]; then
  _brew_prefix=/usr/local
else
  _brew_prefix=""
fi

if [[ -n "${_brew_prefix:-}" ]]; then
  ### Zsh plugins (guarded so fresh machines don't error before packages exist)
  # shellcheck source=/dev/null
  [[ -f "${_brew_prefix}/share/zsh-autosuggestions/zsh-autosuggestions.zsh" ]] &&
    source "${_brew_prefix}/share/zsh-autosuggestions/zsh-autosuggestions.zsh"

  ### zsh-syntax-highlighting path — sourced at the end of ~/.zshrc (upstream
  ### guidance: syntax highlighting loads last)
  # shellcheck source=/dev/null
  [[ -f "${_brew_prefix}/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]] &&
    _zsh_syntax_highlighting="${_brew_prefix}/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"

  ### Homebrew Ruby (keg-only; must precede /usr/bin in PATH for gem installs;
  ### gem bin dirs are globbed so Ruby upgrades don't invalidate the path)
  if [[ -d "${_brew_prefix}/opt/ruby/bin" ]]; then
    export PATH="${_brew_prefix}/opt/ruby/bin:$PATH"
    _dotfiles_ruby_gem_bins() {
      # null_glob: an unmatched gems/*/bin glob skips silently instead of erroring
      setopt local_options null_glob
      local _gem_bin
      for _gem_bin in "${_brew_prefix}"/lib/ruby/gems/*/bin; do
        export PATH="$_gem_bin:$PATH"
      done
    }
    _dotfiles_ruby_gem_bins
    unset -f _dotfiles_ruby_gem_bins
  fi
fi
unset _brew_prefix

### Aliases
alias update="brew update && brew upgrade && brew autoremove && brew cleanup -s"
