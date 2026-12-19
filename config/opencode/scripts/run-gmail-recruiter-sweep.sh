#!/usr/bin/env bash
# Gmail Manager weekday recruiter-sweep runner — invokes the
# gmail-manager agent headlessly. Lives in this repo; the OpenCode
# automation references it through ~/.dotfiles_path. Scheduled Mondays
# through Fridays at 08:00, 09:00, and 10:00 America/New_York; the
# agent's state-file gate makes later fires no-ops after a completed
# day, and the 10:00 firing sends a phone push when the day is still
# incomplete.
#
# Every fire continues the dedicated ses_gmail_manager session, created
# in the home directory and shared with the Friday cleanup runner, so
# both routines report into the one thread Garret reads, replies in,
# and opens from the phone. The two runners also share one lock file:
# only one Gmail Manager run is ever in flight, so a fire is never
# wedged behind a concurrent one — the loser logs the skip and its
# later fire covers the day.
set -euo pipefail

state_dir="$HOME/.local/state/gmail-recruiter-sweep"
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

printf '\n[%s] Gmail Manager recruiter sweep run starting\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"

# Hard cap: a wedged opencode run must die so the flock releases and
# the day's later fire can retry; the watchdog only alerts, it never
# kills.
run_timeout=1800
status=0
timeout --kill-after=2m "$run_timeout" opencode run --auto \
  --model opencode-go/glm-5.3-flash --agent gmail-manager \
  --session ses_gmail_manager \
  "Scheduled Gmail Manager run (weekdays ~8:00 AM ET, retries ~9:00 and ~10:00 AM). Run today's recruiter sweep exactly as your instructions specify: label Jobs, draft by the Recruiter Response verdict — never sending." \
  2>&1 | tee -a "$log_file" || status=$?

printf '[%s] Gmail Manager recruiter sweep run finished (status %s)\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" "$status" >>"$log_file"
exit "$status"
