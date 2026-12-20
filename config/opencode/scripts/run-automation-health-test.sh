#!/usr/bin/env bash
# Automation Health monthly test runner — sends one canned [Test] alert
# through the real checker → skill → Gmail MCP → mark-sent path, proving
# the alert channel works before a real failure needs it. Scheduled the
# 15th of every month; the AUTOMATION_HEALTH_TEST environment keeps every
# state touch inside the isolated test state root, so the real run state
# and alert memory are never modified.
set -euo pipefail

# shellcheck disable=SC2034  # declared for the checker's runner scan
# The state directory the exec'd daily runner works in.
state_dir="$HOME/.local/state/automation-health"

export AUTOMATION_HEALTH_TEST=1
exec "$(dirname "$(readlink -f "$0")")/run-automation-health.sh"
