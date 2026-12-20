#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# Gmail Manager weekday recruiter-sweep runner — invokes the
# gmail-manager agent headlessly. Lives in this repo; the OpenCode
# automation references it through ~/.dotfiles_path. The runner's state
# gate makes later fires no-ops after a completed day, and the
# final-fire flag makes the failure push deterministic.
#
# Every fire continues the dedicated ses_gmail_manager session, created
# in the home directory and shared with the Friday cleanup runner, so
# both routines report into the one thread Garret reads, replies in,
# and opens from the phone. The two runners also share one cross-lock
# (on top of each runner's own state lock): only one Gmail Manager run
# is ever in flight, so a fire is never wedged behind a concurrent one —
# the loser logs the skip and its later fire covers the day.
set -euo pipefail

state_dir="$HOME/.local/state/gmail-recruiter-sweep"
run_name="Gmail Manager recruiter sweep"
agent="gmail-manager"
session="ses_gmail_manager"
shared_lock="$HOME/.local/state/gmail-manager.lock"
prompt="Scheduled Gmail Manager recruiter sweep. Run today's sweep exactly as your instructions specify: label Jobs, draft by the Recruiter Response verdicts — never sending."
run_timeout=1800
final_fire="10:00"

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
