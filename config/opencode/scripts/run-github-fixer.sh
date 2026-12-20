#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# GitHub Fixer daily runner — invokes the github-fixer agent headlessly.
# Lives in this repo; the OpenCode automation references it through
# ~/.dotfiles_path. The runner's state gate makes later fires no-ops
# after a completed day, and the final-fire flag makes the failure push
# deterministic (the agent's prompt, not the agent's clock, decides when
# to alert).
#
# Every fire continues the dedicated ses_github_fixer session, created
# in the Projects directory. Garret opens it in the OpenCode mobile app
# and sends one message from the phone, which attaches the push callback
# the failure alert needs (it expires after 30 days; message the session
# from the phone again to renew). The daily run is choice-first by
# design: it only vets, ranks, and reports options; fixes and PRs
# happen when Garret picks in that chat.
set -euo pipefail

state_dir="$HOME/.local/state/github-fixer"
run_name="GitHub Fixer"
agent="github-fixer"
session="ses_github_fixer"
prompt="Scheduled GitHub Fixer run. Run today's Daily Fixes exactly as your instructions specify: collect, rank, and report options — choice-first, no PRs."
run_timeout=3600
final_fire="12:00"

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
