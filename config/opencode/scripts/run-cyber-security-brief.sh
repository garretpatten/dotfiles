#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# Cyber Security Morning Brief weekday runner — invokes the
# cyber-security-brief skill headlessly. Lives in this repo; the OpenCode
# automation references it through ~/.dotfiles_path. The runner's state
# gate makes a later same-day fire a fast no-op after a successful send.
set -euo pipefail

state_dir="$HOME/.local/state/cyber-security-brief"
run_name="Cyber Security Morning Brief"
skill="cyber-security-brief"
prompt="@cyber-security-brief Send today's Cyber Security Morning Brief."
run_timeout=1800

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
