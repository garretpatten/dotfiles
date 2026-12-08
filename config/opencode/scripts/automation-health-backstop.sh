#!/usr/bin/env bash
# Automation Health backstop — the alarm path that lives outside the
# OpenCode service. Fired daily at 14:05 ET by
# automation-health-backstop.timer, after both scheduled fires and their
# grace window. If the day already completed, this is a one-line no-op
# (the runner's guard exits 2). If the day is unfinished, it first tries
# to bring opencode.service back, then re-runs the runner; when the
# service is still down afterwards, the checker's --fallback records a
# pending alert and journals the failure so the next healthy run delivers
# it. This script never exits non-zero: a failed oneshot unit would show
# up in the checker's failed-units scan on top of the failure itself.
set -u -o pipefail

state_dir="$HOME/.local/state/automation-health"
log_file="$state_dir/backstop.log"
dotfiles_dir="$(cat "$HOME/.dotfiles_path" 2>/dev/null || echo "$HOME/Projects/dotfiles")"
runner="$dotfiles_dir/config/opencode/scripts/run-automation-health.sh"
checker="$dotfiles_dir/config/opencode/scripts/automation-health-check.sh"

# systemctl --user needs the runtime directory, which minimal automation
# shells do not always inherit.
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

mkdir -p "$state_dir"
log() { printf '[%s] %s\n' "$(TZ='America/New_York' date '+%F %T %z')" "$*" \
  >>"$log_file"; }

day_status="$(jq -r --arg d "$(TZ='America/New_York' date '+%F')" \
  'if .date == $d then (.status // "") else "" end' \
  "$state_dir/run-state.json" 2>/dev/null)" || day_status=""
if [[ "$day_status" == "completed" ]]; then
  log "today's run is already completed; nothing to do"
  exit 0
fi

if ! systemctl --user is-active --quiet opencode.service 2>/dev/null; then
  log "opencode.service is inactive; trying systemctl --user start"
  systemctl --user start opencode.service >/dev/null 2>&1 || true
fi

log "day not completed (status ${day_status:-none}); running the runner"
rc=0
"$runner" >>"$log_file" 2>&1 || rc=$?
log "runner finished (status $rc)"

if [[ "$rc" != "0" ]] &&
  ! systemctl --user is-active --quiet opencode.service 2>/dev/null; then
  log "service still down after the re-run; writing the fallback alert"
  "$checker" --fallback \
    --message "the backstop ran with opencode.service down; see backstop.log" \
    >>"$log_file" 2>&1 || true
fi
exit 0
