#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# GitHub Security Issues weekly runner — invokes the github-security-issues
# skill headlessly. Lives in this repo; the OpenCode automation
# references it through ~/.dotfiles_path. The runner's state gate makes
# later fires fast no-ops after a successful review.
set -euo pipefail

state_dir="$HOME/.local/state/github-security"
run_name="GitHub Security Issues"
skill="github-security-issues"
prompt="@github-security-issues Run this week's GitHub security issues review."
run_timeout=1800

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
