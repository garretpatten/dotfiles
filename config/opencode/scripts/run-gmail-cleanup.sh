#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# Gmail Manager Friday cleanup runner — invokes the gmail-manager agent
# headlessly. Lives in this repo; the OpenCode automation references it
# through ~/.dotfiles_path. The runner's state gate makes later fires
# no-ops after a completed day, and the final-fire flag makes the
# failure push deterministic.
#
# Every fire continues the dedicated ses_gmail_manager session, created
# in the home directory — the one thread Garret reads cleanup reports
# in, approves or denies Promos filter candidates in, and opens from the
# phone (one message attaches the push callback; renew monthly). The
# weekday recruiter sweep left this agent on 2026-12-20 (Grok Bot owns
# it again), so the cleanup is the agent's only scheduled routine.
set -euo pipefail

state_dir="$HOME/.local/state/gmail-cleanup"
run_name="Gmail Manager cleanup"
agent="gmail-manager"
session="ses_gmail_manager"
prompt="Scheduled Gmail Manager cleanup run. Run today's cleanup exactly as your instructions specify: classify, trash pure marketing, unsubscribe, report candidates — no filters."
run_timeout=1800
final_fire="10:30"

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
