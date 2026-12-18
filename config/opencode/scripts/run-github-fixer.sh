#!/usr/bin/env bash
# GitHub Fixer daily runner — invokes the github-fixer agent headlessly.
# Lives in this repo; the OpenCode automation references it through
# ~/.dotfiles_path. Scheduled daily at 08:00, 10:00, and 12:00
# America/New_York; the agent's state-file gate makes later fires
# no-ops after a completed day, and the 12:00 firing sends a phone
# push when the day is still incomplete.
#
# Every fire continues the dedicated ses_github_fixer session, created
# in the Projects directory. Garret opens it in the OpenCode mobile
# app and sends one message from the phone, which attaches the push
# callback the 12:00 alert needs (it expires after 30 days; message
# the session from the phone again to renew). The daily run is
# choice-first by design: it only vets, ranks, and reports options;
# fixes and PRs happen when Garret picks in that chat.
set -euo pipefail

state_dir="$HOME/.local/state/github-fixer"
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
  printf '\n[%s] another GitHub Fixer run is already in progress; skipping\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  exit 0
fi

# Neutral working directory: the agent is global, so no project-local
# config or permissions interfere.
cd "$HOME"

printf '\n[%s] GitHub Fixer run starting\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"

# Hard cap: a wedged opencode run must die so the flock releases and the
# day's later fire can retry; the watchdog only alerts, it never kills.
run_timeout=3600
status=0
timeout --kill-after=2m "$run_timeout" opencode run --auto \
  --model opencode-go/glm-5.3-flash --agent github-fixer \
  --session ses_github_fixer \
  "Scheduled GitHub Fixer run (daily ~8:00 AM ET, retries ~10:00 AM and ~12:00 PM). Run today's Daily Fixes exactly as your instructions specify: collect, rank, and report options — choice-first, no PRs." \
  2>&1 | tee -a "$log_file" || status=$?

printf '[%s] GitHub Fixer run finished (status %s)\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" "$status" >>"$log_file"
exit "$status"
