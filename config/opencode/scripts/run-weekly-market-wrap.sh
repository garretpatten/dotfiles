#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091,SC2016  # the config vars below feed the sourced run-common.sh; the jq filters keep their $vars literal
# Weekly Market Wrap Friday runner — invokes the weekly-market-wrap skill
# headlessly. Lives in this repo; the OpenCode automation references it
# through ~/.dotfiles_path. The gate is per week: any later run that
# finds the trading week (keyed by its Monday) completed exits before
# ever starting a model session, so an off-schedule run cannot re-send
# the same week's wrap.
set -euo pipefail

state_dir="$HOME/.local/state/weekly-market-wrap"
run_name="Weekly Market Wrap"
skill="weekly-market-wrap"
prompt="@weekly-market-wrap Send this week's Weekly Market Wrap."
run_timeout=1800
# Week-keyed gate: the wrap covers the trading week ending on its
# Friday, whose Monday is this week's Monday.
gate_jq='.weekStart == $monday and .status == "completed"'
verify_jq='.weekStart == $monday and (.status == "completed" or .status == "failed")'

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
