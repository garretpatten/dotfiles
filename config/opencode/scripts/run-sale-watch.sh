#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# Sale Watch daily runner — invokes the sale-watch skill headlessly.
# Lives in this repo; the OpenCode automation references it through
# ~/.dotfiles_path. The runner's state gate makes a later same-day fire
# a fast no-op after a successful run, without starting a model session.
set -euo pipefail

state_dir="$HOME/.local/state/sale-watch"
run_name="Sale Watch"
skill="sale-watch"
prompt="@sale-watch Run today's Sale Watch scan."
run_timeout=1800

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
