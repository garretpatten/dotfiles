# shellcheck shell=bash
# Interactive shells source ~/.zshrc themselves, so sourcing it here too would
# run the whole rc twice; keep the include for non-interactive shells only
# (scripts, `ssh host cmd`, tooling) so they still see the full environment.
# shellcheck source=/dev/null
[[ -o interactive ]] || source "$HOME/.zshrc"
# shellcheck source=/dev/null
[ -s "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
