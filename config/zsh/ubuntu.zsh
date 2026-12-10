# shellcheck shell=bash
# Ubuntu / Debian — sourced from ~/.zshrc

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
### Each stage is prefixed with `time` so slow updates self-diagnose. The
### apt update stage bounds its fetches so a degraded snapshot service
### (the cooldown canary) fails in seconds instead of hanging on retries.
alias update="time sudo apt -o Acquire::Retries=1 -o Acquire::http::Timeout=20 -o Acquire::https::Timeout=20 update -y && time sudo apt upgrade -y && time sudo apt full-upgrade -y && time sudo flatpak update -y && time sudo apt autoremove -y && time sudo apt autoclean -y"

### Git credential keyring — install gnome-keyring and unlock it at tty login
# (pam_gnome_keyring creates/unlocks the "login" keyring with the account
# password at login; git-credential-libsecret then caches GitHub tokens)
keyring-setup() {
  sudo apt-get install -y gnome-keyring libsecret-tools &&
    sudo sh -c 'grep -q pam_gnome_keyring /etc/pam.d/login || printf "\n# Unlock login keyring for git credential caching\nauth       optional   pam_gnome_keyring.so\nsession    optional   pam_gnome_keyring.so\n" >> /etc/pam.d/login'
}

### GPG commit-signing key backup — export the private key (armored)
# Usage: gpg-export-signing [output-file]
# Default output: ./<keyid>-private-<date>.asc in the current directory.
# The key ID is read from git config (user.signingkey) so it tracks key rotation.
gpg-export-signing() {
  local key out
  key="$(git config --global user.signingkey)"
  [[ -n "$key" ]] || key="E2886C57AADC35B9"
  out="${1:-${key}-private-$(date +%Y%m%d).asc}"
  gpg --armor --export-secret-keys "$key" >"$out" &&
    chmod 600 "$out" &&
    echo "Exported $key (primary + encryption subkey) to $out"
  echo "Move it to encrypted/offline storage, then shred this copy: gpg --import <file> restores it."
}
