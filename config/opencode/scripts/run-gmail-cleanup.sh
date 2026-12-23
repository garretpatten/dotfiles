#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# Gmail cleanup Friday runner — invokes the gmail-cleanup skill headlessly.
# Lives in this repo; the OpenCode automation references it through
# ~/.dotfiles_path. The runner's state gate makes later fires no-ops after
# a completed day, and the final-fire flag makes the failure push
# deterministic.
#
# Every fire continues the dedicated ses_gmail_manager session, created in
# the home directory — the one thread Garret reads cleanup reports in,
# approves or denies Promos filter candidates in, and opens from the phone
# (one message attaches the push callback; renew monthly). The runner
# replaced the gmail-manager agent runner on 2026-12-22; the cleanup is
# the skill's only routine.
set -euo pipefail

state_dir="$HOME/.local/state/gmail-cleanup"
run_name="Gmail cleanup"
skill="gmail-cleanup"
session="ses_gmail_manager"
prompt="@gmail-cleanup Run today's Gmail cleanup exactly as the skill specifies: classify, trash pure marketing, unsubscribe, report candidates — no filters."
run_timeout=1800
final_fire="10:30"

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
