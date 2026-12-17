#!/usr/bin/env bash
# GitHub Security Issues weekly runner — invokes the github-security-issues
# skill headlessly. Lives in this repo; the OpenCode automation references it
# through ~/.dotfiles_path. Scheduled Mondays at 05:00, 06:00, and 07:00
# America/New_York; the skill's run-state guard makes later fires fast no-ops
# after a successful run.
set -euo pipefail

state_dir="$HOME/.local/state/github-security"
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
  printf '\n[%s] another GitHub Security Issues run is already in progress; skipping\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  exit 0
fi

# gh authenticates with GH_TOKEN first, so translate the provisioned token
# into the variable gh prefers and refuse to run without one. Never print it.
if [[ -z "${GH_TOKEN:-}" ]]; then
  GH_TOKEN="${GITHUB_PERSONAL_ACCESS_TOKEN:-}"
fi
export GH_TOKEN
if [[ -z "$GH_TOKEN" ]]; then
  printf '[%s] GitHub Security Issues: no GH_TOKEN or GITHUB_PERSONAL_ACCESS_TOKEN in the environment; not running\n' \
    "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"
  exit 1
fi

# Neutral working directory: the skill is global, so no project-local
# config or permissions interfere.
cd "$HOME"

printf '\n[%s] GitHub Security Issues run starting\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" >>"$log_file"

# Hard cap: a wedged opencode run must die so the flock releases and the
# week's later fire can retry; the watchdog only alerts, it never kills.
run_timeout=1800
status=0
timeout --kill-after=2m "$run_timeout" opencode run --auto --model opencode-go/glm-5.3-flash \
  "@github-security-issues Run this week's GitHub security issues review." 2>&1 | tee -a "$log_file" || status=$?

printf '[%s] GitHub Security Issues run finished (status %s)\n' \
  "$(TZ='America/New_York' date '+%F %T %z')" "$status" >>"$log_file"
exit "$status"
