#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# GitHub Standards Audit monthly runner — invokes the github-audit skill
# headlessly. Lives in this repo; the OpenCode automation references it
# through ~/.dotfiles_path. The runner's state gate makes the month's
# later fire a fast no-op after a successful audit; the monthly audit
# touches every repository, so it gets a longer cap than the dailies.
set -euo pipefail

state_dir="$HOME/.local/state/github-audit"
run_name="GitHub Standards Audit"
skill="github-audit"
prompt="@github-audit Run this month's standards audit."
run_timeout=3600

# gh authenticates with GH_TOKEN first, so translate the provisioned
# token into the variable gh prefers and refuse to run without one.
# Never print it.
source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_precheck() {
  if [[ -z "${GH_TOKEN:-}" ]]; then
    GH_TOKEN="${GITHUB_PERSONAL_ACCESS_TOKEN:-}"
  fi
  export GH_TOKEN
  if [[ -z "$GH_TOKEN" ]]; then
    automation_log "$run_name: no GH_TOKEN or GITHUB_PERSONAL_ACCESS_TOKEN in the environment; not running"
    exit 1
  fi
}
automation_run
