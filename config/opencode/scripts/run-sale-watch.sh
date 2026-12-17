#!/usr/bin/env bash
# Sale Watch daily runner — invokes the sale-watch skill headlessly.
# Lives in this repo; the OpenCode automation references it through
# ~/.dotfiles_path. Scheduled at 05:00 and 07:00 America/New_York; the
# skill's completion guard makes the second firing a fast no-op after a
# successful run.
set -euo pipefail

state_dir="$HOME/.local/state/sale-watch"
log_file="$state_dir/run.log"

# Prefer PATH; fall back to the standard install location for minimal
# automation shells.
if ! command -v opencode >/dev/null 2>&1; then
  PATH="$HOME/.opencode/bin:$PATH"
fi

mkdir -p "$state_dir"

# One run at a time: skip if a previous run is still in flight.
exec 9>"$state_dir/run.lock"
if ! flock -n 9; then
  printf '\n[%s] another Sale Watch run is already in progress; skipping\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  exit 0
fi

# Neutral working directory: the skill is global, so no project-local
# config or permissions interfere.
cd "$HOME"

printf '\n[%s] Sale Watch run starting\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"

# Hard cap: a wedged opencode run must die so the flock releases and the
# day's later fire can retry; the watchdog only alerts, it never kills.
run_timeout=1800
status=0
timeout --kill-after=2m "$run_timeout" opencode run --auto --model opencode-go/glm-5.3-flash \
  "@sale-watch Run today's Sale Watch scan." 2>&1 | tee -a "$log_file" || status=$?

printf '[%s] Sale Watch run finished (status %s)\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" "$status" >>"$log_file"
exit "$status"
