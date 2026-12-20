#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# Personal Reporter daily runner — invokes the personal-reporter skill
# headlessly. Lives in this repo; the OpenCode automation references it
# through ~/.dotfiles_path. The runner's state gate makes a later
# same-day fire a fast no-op after a successful digest (or a confirmed
# nothing-new day).
set -euo pipefail

state_dir="$HOME/.local/state/personal-reporter"
run_name="Personal Reporter"
skill="personal-reporter"
prompt="@personal-reporter Run today's Personal Reporter digest."
run_timeout=1800

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
