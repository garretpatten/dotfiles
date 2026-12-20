#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091,SC2016  # the config vars below feed the sourced run-common.sh; the jq filters keep their $vars literal
# Week Ahead weekly runner — invokes the week-ahead skill headlessly.
# Lives in this repo; the OpenCode automation references it through
# ~/.dotfiles_path. The gate is per week: a later fire that finds the
# previewed week (keyed by its Monday) completed exits before ever
# starting a model session.
set -euo pipefail

state_dir="$HOME/.local/state/week-ahead"
run_name="Week Ahead"
skill="week-ahead"
prompt="@week-ahead Send this week's Week Ahead preview."
run_timeout=1800
# Week-keyed gate: on the scheduled Sunday run the previewed week's
# Monday is tomorrow.
gate_jq='.weekStart == $tomorrow and .status == "completed"'
verify_jq='.weekStart == $tomorrow and (.status == "completed" or .status == "failed")'

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
