#!/usr/bin/env bash
# Recreate the scheduled automations in the OpenCode service database.
# The automations live outside this repo (the service's own database), so
# a rebuilt server starts with none until they are created again. This
# script is idempotent: it creates the fourteen scheduled runs when
# missing and replaces same-named entries whose schedule or command
# drifted. Requires the OpenCode background service up (`opencode service
# status`); schedules and behavior are documented in
# ../README.md (Scheduled usage).
set -euo pipefail

# Prefer PATH; fall back to the standard install location for minimal
# automation shells.
if ! command -v opencode >/dev/null 2>&1; then
  PATH="$HOME/.opencode/bin:$PATH"
fi

if ! command -v opencode >/dev/null 2>&1; then
  echo "opencode CLI not found" >&2
  exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq is required" >&2
  exit 1
fi

# The automations run in the dotfiles project directory; resolve the clone
# the same way the runner scripts do.
dotfiles_dir="$(cat "$HOME/.dotfiles_path" 2>/dev/null || echo "$HOME/Projects/dotfiles")"

# name|cron|tz|runner — keep in sync with ../README.md (Scheduled usage).
spec=(
  "Sale Watch scan|0 5,7 * * *|America/New_York|run-sale-watch.sh"
  "GitHub Security Issues review|0 5,6,7 * * 1|America/New_York|run-github-security.sh"
  "Cyber Security Morning Brief|30 7,9 * * 1-5|America/New_York|run-cyber-security-brief.sh"
  "Weekly Market Wrap|30 19,21 * * 5|America/New_York|run-weekly-market-wrap.sh"
  "Morning Brief|0 6,8 * * *|America/New_York|run-morning-brief.sh"
  "Personal Reporter digest|0 19,21 * * *|America/New_York|run-personal-reporter.sh"
  "GitHub Standards Audit|0 6,8 1 * *|America/New_York|run-github-audit.sh"
  "Automation Health|0 11,13 * * *|America/New_York|run-automation-health.sh"
  "Week Ahead Preview|0 18,20 * * 0|America/New_York|run-week-ahead.sh"
  "Note Taker standards check|0 7,9,11 * * 0|America/New_York|run-note-taker.sh"
  "GitHub Fixer daily fixes|0 8,10,12 * * *|America/New_York|run-github-fixer.sh"
  "Gmail Manager recruiter sweep|0 8,9,10 * * 1-5|America/New_York|run-gmail-recruiter-sweep.sh"
  "Gmail Manager cleanup|30 8,9,10 * * 5|America/New_York|run-gmail-cleanup.sh"
  "Automation Health test|0 15 15 * *|America/New_York|run-automation-health-test.sh"
)

existing="$(opencode api experimental.automation.list \
  --param "directory=$dotfiles_dir" | jq '.data // .')"

# Shell automations must belong to a session. Reuse a deterministic
# provisioning session: the API returns it unchanged when it already
# exists, so repeated runs neither duplicate nor grow junk sessions.
session_id="ses_automation_provisioning"
opencode api post /api/session --data "$(jq -nc \
  --arg id "$session_id" \
  --arg dir "$dotfiles_dir" \
  '{id: $id, title: "Automation provisioning (provision-automations.sh)",
    location: {directory: $dir}}')" >/dev/null

# The Note Taker runner continues this dedicated session (see
# run-note-taker.sh); create it in the Notes directory when that vault
# exists (the home server), else in the home directory.
note_taker_dir="$HOME/Notes"
[[ -d "$note_taker_dir" ]] || note_taker_dir="$HOME"
opencode api post /api/session --data "$(jq -nc \
  --arg id "ses_note_taker" \
  --arg dir "$note_taker_dir" \
  '{id: $id, title: "Note Taker",
    location: {directory: $dir}}')" >/dev/null

# The GitHub Fixer runner continues this dedicated session (see
# run-github-fixer.sh); create it in the Projects directory when that
# exists (repos are cloned there), else in the home directory.
github_fixer_dir="$HOME/Projects"
[[ -d "$github_fixer_dir" ]] || github_fixer_dir="$HOME"
opencode api post /api/session --data "$(jq -nc \
  --arg id "ses_github_fixer" \
  --arg dir "$github_fixer_dir" \
  '{id: $id, title: "GitHub Fixer",
    location: {directory: $dir}}')" >/dev/null

# The Gmail Manager runners continue this dedicated session (see
# run-gmail-recruiter-sweep.sh and run-gmail-cleanup.sh); create it in
# the home directory so both routines share one thread with Garret.
opencode api post /api/session --data "$(jq -nc \
  --arg id "ses_gmail_manager" \
  --arg dir "$HOME" \
  '{id: $id, title: "Gmail Manager",
    location: {directory: $dir}}')" >/dev/null

for entry in "${spec[@]}"; do
  IFS='|' read -r name cron tz runner <<<"$entry"
  # The same indirection the runner scripts document: the automation keeps
  # working wherever the clone sits.
  # shellcheck disable=SC2016  # literal $(...) baked into the automation
  command_str="$(printf '%s/config/opencode/scripts/%s' \
    '$(cat "$HOME/.dotfiles_path" 2>/dev/null || echo "$HOME/Projects/dotfiles")' \
    "$runner")"

  payload="$(jq -nc \
    --arg name "$name" \
    --arg dir "$dotfiles_dir" \
    --arg sid "$session_id" \
    --arg cron "$cron" \
    --arg tz "$tz" \
    --arg cmd "$command_str" \
    '{name: $name, directory: $dir, sessionID: $sid,
      trigger: {type: "cron", cron: $cron, tz: $tz},
      action: {type: "shell", command: $cmd}}')"

  match="$(jq -c --arg name "$name" '[.[] | select(.name == $name)][0] // empty' \
    <<<"$existing")"

  if [[ -z "$match" ]]; then
    opencode api post /api/experimental/automation --data "$payload" >/dev/null
    printf 'created:  %s (%s %s)\n' "$name" "$cron" "$tz"
  elif ! jq -e --arg cron "$cron" --arg tz "$tz" --arg cmd "$command_str" \
    '.trigger.cron == $cron and .trigger.tz == $tz and .action.command == $cmd' \
    <<<"$match" >/dev/null; then
    id="$(jq -r '.id' <<<"$match")"
    opencode api delete "/api/experimental/automation/$id" >/dev/null
    opencode api post /api/experimental/automation --data "$payload" >/dev/null
    printf 'replaced: %s (schedule or command had drifted)\n' "$name"
  else
    printf 'current:  %s\n' "$name"
  fi
done
