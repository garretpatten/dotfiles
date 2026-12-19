#!/usr/bin/env bash
# Gmail Manager Friday cleanup runner — invokes the gmail-manager agent
# headlessly. Lives in this repo; the OpenCode automation references it
# through ~/.dotfiles_path. Scheduled Fridays at 08:30, 09:30, and
# 10:30 America/New_York; the agent's state-file gate makes later fires
# no-ops after a completed day, and the 10:30 firing sends a phone push
# when the day is still incomplete.
#
# Every fire continues the dedicated ses_gmail_manager session, created
# in the home directory and shared with the weekday recruiter-sweep
# runner, so both routines report into the one thread Garret reads,
# replies in, and opens from the phone. The two runners also share one
# lock file: only one Gmail Manager run is ever in flight, so a fire is
# never wedged behind a concurrent one — the loser logs the skip and
# its later fire covers the day.
set -euo pipefail

state_dir="$HOME/.local/state/gmail-cleanup"
log_file="$state_dir/run.log"

# Prefer PATH; fall back to the standard install location for minimal
# automation shells.
if ! command -v opencode >/dev/null 2>&1; then
  PATH="$HOME/.opencode/bin:$PATH"
fi

mkdir -p "$state_dir"

# One Gmail Manager run at a time, across both runners: skip if another
# routine's run is still in flight.
exec 9>"$HOME/.local/state/gmail-manager.lock"
if ! flock -n 9; then
  printf '\n[%s] another Gmail Manager run is already in progress; skipping\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  exit 0
fi

# Neutral working directory: the agent is global, so no project-local
# config or permissions interfere.
cd "$HOME"

printf '\n[%s] Gmail Manager cleanup run starting\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"

# Hard cap: a wedged opencode run must die so the flock releases and
# the day's later fire can retry; the watchdog only alerts, it never
# kills.
run_timeout=1800
status=0
timeout --kill-after=2m "$run_timeout" opencode run --auto \
  --model opencode-go/glm-5.3-flash --agent gmail-manager \
  --session ses_gmail_manager \
  "Scheduled Gmail Manager cleanup run (Fridays ~8:30 AM ET, retries ~9:30 and ~10:30 AM). Run today's cleanup exactly as your instructions specify: classify, trash pure marketing, unsubscribe, report candidates — no filters." \
  2>&1 | tee -a "$log_file" || status=$?

printf '[%s] Gmail Manager cleanup run finished (status %s)\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" "$status" >>"$log_file"
exit "$status"
