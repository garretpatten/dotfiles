#!/usr/bin/env bash
# Fixture tests for the shared runner scaffolding (run-common.sh). Each
# case sources the library with a minimal runner config, a stub `opencode`
# on PATH, and a throwaway state directory, then asserts on the exit
# status and the run.log lines the post-run state check produces.
#
# Usage: tests/run-common-test.sh   (no arguments; exit 0 on success)
# shellcheck disable=SC2031,SC2034,SC2016,SC1091  # the config vars and
# stub bodies feed the sourced run-common.sh; PATH/state_dir overrides are
# subshell-local
set -u -o pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_COMMON="$(cd "$HERE/../config/opencode/scripts" && pwd)/run-common.sh"
command -v jq >/dev/null 2>&1 || {
  printf 'jq is required\n' >&2
  exit 1
}

PASS=0
FAIL=0

pass() {
  PASS=$((PASS + 1))
  printf 'ok   %s\n' "$1"
}

fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL %s\n' "$1"
}

assert_exit() { # case-name expected-exit actual-exit
  if [[ "$3" == "$2" ]]; then
    pass "$1"
  else
    printf 'expected exit %s, got %s\n' "$2" "$3"
    fail "$1"
  fi
}

assert_contains() { # case-name needle haystack
  if grep -qF "$2" <<<"$3"; then
    pass "$1"
  else
    printf 'log does not contain %q:\n%s\n' "$2" "$3"
    fail "$1"
  fi
}

assert_absent() { # case-name needle haystack
  if grep -qF "$2" <<<"$3"; then
    printf 'log unexpectedly contains %q:\n%s\n' "$2" "$3"
    fail "$1"
  else
    pass "$1"
  fi
}

# ---------------------------------------------------------------------------
# Fixture scaffolding
# ---------------------------------------------------------------------------

ROOT="$(mktemp -d "${TMPDIR:-/tmp}/rc-tests.XXXXXX")"
trap 'rm -rf "$ROOT"' EXIT

# run_case <case-name> <stub-body>: sources run-common.sh in a subshell
# with the stub as `opencode` and asserts on the results via EXIT_CODE
# and LOG. The stub sees the exported state_dir; the case name selects
# fixture setup that must happen before the run (the empty state file).
EXIT_CODE=""
LOG=""
run_case() {
  local name="$1" stub_body="$2"
  local dir="$ROOT/$name"
  mkdir -p "$dir/bin" "$dir/state"
  printf '%s\n' '#!/usr/bin/env bash' "$stub_body" >"$dir/bin/opencode"
  chmod +x "$dir/bin/opencode"
  (
    export PATH="$dir/bin:$PATH"
    export state_dir="$dir/state"
    run_name="Test Runner"
    prompt="test prompt"
    case "$name" in
      "zero exit, state file left empty") : >"$state_dir/run-state.json" ;;
    esac
    # shellcheck source=../config/opencode/scripts/run-common.sh
    source "$RUN_COMMON"
    automation_run
  ) >"$dir/stdout" 2>&1
  EXIT_CODE=$?
  LOG="$(cat "$dir/state/run.log" 2>/dev/null || true)"
}

# Stub bodies: the state file today's verify filter accepts, one it
# rejects, and plain failures.
STUB_COMPLETED='printf "{\"date\":\"%s\",\"status\":\"completed\"}" "$(TZ=America/New_York date +%F)" >"$state_dir/run-state.json"'
STUB_STARTED='printf "{\"date\":\"%s\",\"status\":\"started\"}" "$(TZ=America/New_York date +%F)" >"$state_dir/run-state.json"'
STUB_SILENT='exit 0'
STUB_FAIL='exit 7'

# ---------------------------------------------------------------------------
# The post-run state check (issue 94)
# ---------------------------------------------------------------------------

run_case "zero exit, state file never written" "$STUB_SILENT"
assert_exit "zero exit, state file never written" 1 "$EXIT_CODE"
assert_contains "zero exit, state file never written" \
  "Test Runner: model exited 0 but did not write the state file" "$LOG"

run_case "zero exit, state file left empty" "$STUB_SILENT"
assert_exit "zero exit, state file left empty" 1 "$EXIT_CODE"
assert_contains "zero exit, state file left empty" \
  "Test Runner: model exited 0 but did not write the state file" "$LOG"

run_case "zero exit, state advanced for today" "$STUB_COMPLETED"
assert_exit "zero exit, state advanced for today" 0 "$EXIT_CODE"
assert_absent "zero exit, state advanced for today" \
  "model exited 0 but" "$LOG"

run_case "zero exit, state exists but not advanced" "$STUB_STARTED"
assert_exit "zero exit, state exists but not advanced" 1 "$EXIT_CODE"
assert_contains "zero exit, state exists but not advanced" \
  "Test Runner: model exited 0 but the state file did not advance for today" "$LOG"

run_case "nonzero model exit stays nonzero" "$STUB_FAIL"
assert_exit "nonzero model exit stays nonzero" 7 "$EXIT_CODE"
assert_absent "nonzero model exit stays nonzero" \
  "model exited 0 but" "$LOG"

# ---------------------------------------------------------------------------

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[[ "$FAIL" == 0 ]]
