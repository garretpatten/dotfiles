#!/usr/bin/env bash
# Automation Health daily runner — runs the deterministic checker and, only
# when it reports something notify-worthy, invokes the automation-health
# skill headlessly to send the alert email. Lives in this repo; the OpenCode
# automation references it through ~/.dotfiles_path. Scheduled daily at
# 11:00 and 13:00 America/New_York; the checker's --guard makes the later
# fire a fast no-op after a completed day.
#
# AUTOMATION_HEALTH_TEST=1 sends the canned [Test] alert through the real
# Gmail MCP path without touching the real state or alert memory.
set -euo pipefail

state_dir="$HOME/.local/state/automation-health"
log_file="$state_dir/run.log"
dotfiles_dir="$(cat "$HOME/.dotfiles_path" 2>/dev/null || echo "$HOME/Projects/dotfiles")"
checker="$dotfiles_dir/config/opencode/scripts/automation-health-check.sh"

# Prefer PATH; fall back to the standard install location for minimal
# automation shells.
if ! command -v opencode >/dev/null 2>&1; then
  PATH="$HOME/.opencode/bin:$PATH"
fi

mkdir -p "$state_dir"

# One run at a time: skip if a previous run is still in flight.
exec 9>"$state_dir/run.lock"
if ! flock -n 9; then
  printf '\n[%s] another Automation Health run is already in progress; skipping\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  exit 0
fi

# systemctl --user needs the runtime directory, which minimal automation
# shells do not always inherit.
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

# Neutral working directory: the skill is global, so no project-local
# config or permissions interfere.
cd "$HOME"

printf '\n[%s] Automation Health run starting\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"

test_mode=0
[[ "${AUTOMATION_HEALTH_TEST:-}" == "1" ]] && test_mode=1

# Guard: exit 2 means today is already completed.
guard_rc=0
"$checker" --guard >>"$log_file" 2>&1 || guard_rc=$?
if [[ "$guard_rc" == "2" ]]; then
  printf '[%s] Automation Health run finished (status 0): already completed today\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  exit 0
fi
if [[ "$guard_rc" != "0" ]]; then
  printf '[%s] Automation Health guard failed (status %s)\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" "$guard_rc" >>"$log_file"
  exit "$guard_rc"
fi

# Checks: exit 10 means something is notify-worthy.
check_rc=0
if [[ "$test_mode" == "1" ]]; then
  "$checker" --check --force-alert-test >>"$log_file" 2>&1 || check_rc=$?
else
  "$checker" --check >>"$log_file" 2>&1 || check_rc=$?
fi

status=0
if [[ "$check_rc" == "10" ]]; then
  printf '[%s] Automation Health: notify-worthy findings; invoking the skill\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  # Hard cap: a wedged alert run must die so the flock releases and the
  # day's later fire can retry; the watchdog only alerts, it never kills.
  run_timeout=1800
  timeout --kill-after=2m "$run_timeout" opencode run --auto --model opencode-go/glm-5.3-flash \
    "@automation-health Send today's Automation Health alert. Helper: $checker" \
    2>&1 | tee -a "$log_file" || status=$?
elif [[ "$check_rc" != "0" ]]; then
  # The checker itself crashed; record it and let the state stay started
  # for the retry (handled below on the last fire).
  printf '[%s] Automation Health check crashed (status %s)\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" "$check_rc" >>"$log_file"
  status="$check_rc"
else
  # Healthy (or the all-clear was queued): the checker logged the outcome.
  printf '[%s] Automation Health checks clean\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
fi

# Last fire of the day: close it out even when the send never completed.
attempts="$(jq -r --arg d "$(TZ='America/New_York' date '+%F')" \
  'if .date == $d then (.attempts // 0) else 0 end' \
  "$state_dir/run-state.json" 2>/dev/null || echo 0)" || attempts=0
day_status="$(jq -r --arg d "$(TZ='America/New_York' date '+%F')" \
  'if .date == $d then (.status // "") else "" end' \
  "$state_dir/run-state.json" 2>/dev/null)" || day_status=""
if [[ "$day_status" != "completed" && "$attempts" -ge 2 && "$test_mode" != "1" ]]; then
  message="the run or its email step did not complete; see run.log"
  [[ "$check_rc" != "0" && "$check_rc" != "10" ]] &&
    message="the check crashed with status $check_rc"
  "$checker" --fallback --message "$message" >>"$log_file" 2>&1 || true
fi

printf '[%s] Automation Health run finished (status %s)\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" "$status" >>"$log_file"
exit "$status"
