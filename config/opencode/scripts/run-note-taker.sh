#!/usr/bin/env bash
# Note Taker weekly runner — invokes the note-taker agent headlessly.
# Lives in this repo; the OpenCode automation references it through
# ~/.dotfiles_path. Scheduled Sundays at 07:00, 09:00, and 11:00
# America/New_York; the agent's state-file gate makes later firings
# no-ops after a completed week, and the 11:00 firing sends a phone
# push when the week is still incomplete.
#
# Every fire continues the dedicated ses_note_taker session, created in
# the Notes directory. Garret opens it in the OpenCode mobile app and
# sends one message from the phone, which attaches the push callback
# the 11:00 alert needs (it expires after 30 days; message the session
# from the phone again to renew).
set -euo pipefail

state_dir="$HOME/.local/state/note-taker"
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
  printf '\n[%s] another Note Taker run is already in progress; skipping\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  exit 0
fi

# Neutral working directory: the agent is global, so no project-local
# config or permissions interfere.
cd "$HOME"

printf '\n[%s] Note Taker run starting\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"

# Hard cap: a wedged opencode run must die so the flock releases and the
# day's later fire can retry; the watchdog only alerts, it never kills.
run_timeout=3600
status=0
timeout --kill-after=2m "$run_timeout" opencode run --auto \
  --model opencode-go/glm-5.3-flash --agent note-taker \
  --session ses_note_taker \
  "Scheduled Note Taker run (Sundays ~7:00 AM ET, retries ~9:00 and ~11:00 AM). Run this Sunday's weekly knowledge base standards check of the Obsidian vault and the Notion workspace exactly as your instructions specify." \
  2>&1 | tee -a "$log_file" || status=$?

printf '[%s] Note Taker run finished (status %s)\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" "$status" >>"$log_file"
exit "$status"
