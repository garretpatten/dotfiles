# shellcheck shell=bash
### Work-machine additions — synced with the dotfiles clone, loaded only on
### machines with the ~/.machine_work flag file.
### Never put secrets here (tokens, keys) — those stay in ~/.local_extras.

# Marker so a shell can confirm the work layer loaded (see home/.zshrc).
export DOTFILES_WORK_ZSH_LOADED=1

### Corporate TLS (Zscaler root CA intercepts node traffic; additive to
### node's bundled CA store — required for npm/tsx/opencode on the work
### network). The cert file itself is machine-local.
if [[ -f "$HOME/.npm-certs/zscaler-certs.pem" ]]; then
  export NODE_EXTRA_CA_CERTS="$HOME/.npm-certs/zscaler-certs.pem"
fi

### Encrypted work-notes backup (the age recipient below is a public key)
alias notes-zip='COPYFILE_DISABLE=1 tar --no-xattrs -czf - Work/ | age -r age1a6nhqwgwrzf3ypwn0wzz8v6yp60dj084e68hfwmed7hjanhhhf6sfyc8hc > "$(date +%F).tar.gz.age'

### Mirror the work-notes vault (~/Work) into the m11s backup directory
unalias notes 2>/dev/null
notes() {
  rsync -a --delete --exclude=".git" --exclude=".gitignore" --exclude=".DS_Store" "$HOME/Work/" "$HOME/Projects/m11s/" || {
    echo 'notes: rsync failed; skipping commit/push' >&2
    return 1
  }
  git -C "$HOME/Projects/m11s" add -A
  git -C "$HOME/Projects/m11s" diff --cached --quiet ||
    git -C "$HOME/Projects/m11s" commit -m "notes sync $(date '+%Y-%m-%d %H:%M')"
  git -C "$HOME/Projects/m11s" push
}
