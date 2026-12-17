#!/usr/bin/env bash
# Weekly Market Wrap Friday runner — invokes the weekly-market-wrap skill
# headlessly. Lives in this repo; the OpenCode automation references it
# through ~/.dotfiles_path. Scheduled Fridays at 19:30 and 21:30
# America/New_York; the skill's completion guard makes the second firing a
# fast no-op after a successful send.
set -euo pipefail

state_dir="$HOME/.local/state/weekly-market-wrap"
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
  printf '\n[%s] another Weekly Market Wrap run is already in progress; skipping\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  exit 0
fi

# Neutral working directory: the skill is global, so no project-local
# config or permissions interfere.
cd "$HOME"

printf '\n[%s] Weekly Market Wrap run starting\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"

# Hard cap: a wedged opencode run must die so the flock releases and the
# week's later fire can retry; the watchdog only alerts, it never kills.
run_timeout=1800
status=0
timeout --kill-after=2m "$run_timeout" opencode run --auto --model opencode-go/glm-5.3-flash \
  "@weekly-market-wrap Send this week's Weekly Market Wrap." 2>&1 | tee -a "$log_file" || status=$?

printf '[%s] Weekly Market Wrap run finished (status %s)\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" "$status" >>"$log_file"
exit "$status"
