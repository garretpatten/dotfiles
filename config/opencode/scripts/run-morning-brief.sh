#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# Morning Brief daily runner — invokes the morning-brief skill headlessly.
# Lives in this repo; the OpenCode automation references it through
# ~/.dotfiles_path. The runner's state gate makes a later same-day fire a
# fast no-op after a successful send, without starting a model session.
set -euo pipefail

state_dir="$HOME/.local/state/morning-brief"
run_name="Morning Brief"
skill="morning-brief"
prompt="@morning-brief Send today's Morning Brief."
run_timeout=1800

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
