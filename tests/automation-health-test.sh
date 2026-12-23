#!/usr/bin/env bash
# Fixture tests for the Automation Health checker. Each case builds a
# throwaway fixture tree — a fake HOME with a dotfiles checkout (spec file
# and runners), automation state files, and a stub bin directory for every
# system command the checker calls — then runs the checker with a fake
# clock and asserts on its findings, exit codes, and emails.
#
# Usage: tests/automation-health-test.sh   (no arguments; exit 0 on success)
# shellcheck disable=SC2030,SC2031  # env overrides are intentionally subshell-local
# shellcheck disable=SC2016  # printf formats intentionally keep $HOME literal
set -u -o pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECKER="$(cd "$HERE/../config/opencode/scripts" && pwd)/automation-health-check.sh"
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
  [[ -n "${FAIL_DETAIL:-}" ]] && printf '%s\n' "${FAIL_DETAIL//$'\n'/$'\n'     }"
}

assert_exit() { # case-name expected-exit actual-exit
  if [[ "$3" == "$2" ]]; then
    pass "$1"
  else
    FAIL_DETAIL="expected exit $2, got $3"
    fail "$1"
  fi
}

assert_finding() { # case-name expected-substr findings-json
  if grep -qF "$2" <<<"$3"; then
    pass "$1"
  else
    FAIL_DETAIL="finding list does not contain '$2':\n$3"
    fail "$1"
  fi
}

assert_absent_finding() { # case-name unexpected-substr findings-json
  if grep -qF "$2" <<<"$3"; then
    FAIL_DETAIL="finding list unexpectedly contains '$2':\n$3"
    fail "$1"
  else
    pass "$1"
  fi
}

assert_contains() { # case-name needle haystack
  if grep -qF "$2" <<<"$3"; then
    pass "$1"
  else
    FAIL_DETAIL="output does not contain '$2':\n$3"
    fail "$1"
  fi
}

# ---------------------------------------------------------------------------
# Fixture scaffolding
# ---------------------------------------------------------------------------

FIXTURE_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/ah-tests.XXXXXX")"
trap 'rm -rf "$FIXTURE_ROOT"' EXIT

SUNDAY="2026-12-13" # a Sunday, for the all-clear cases
SATURDAY="2026-12-12"
MONDAY="2026-12-14"
SECOND="2026-12-02" # day after the monthly GitHub Audit fires
FRIDAY="2026-12-11"
FIRST="2026-12-01"

# The spec every fixture uses (matches provision-automations.sh).
SPEC_ENTRIES=(
  "Sale Watch scan|0 5,7 * * *|America/New_York|run-sale-watch.sh"
  "GitHub Security Issues review|0 5,6,7 * * 1|America/New_York|run-github-security.sh"
  "Cyber Security Morning Brief|30 7,9 * * 1-5|America/New_York|run-cyber-security-brief.sh"
  "Weekly Market Wrap|30 19,21 * * 5|America/New_York|run-weekly-market-wrap.sh"
  "Morning Brief|0 6,8 * * *|America/New_York|run-morning-brief.sh"
  "Personal Reporter digest|0 19,21 * * *|America/New_York|run-personal-reporter.sh"
  "GitHub Standards Audit|0 6,8 1 * *|America/New_York|run-github-audit.sh"
  "Automation Health|0 11,13 * * *|America/New_York|run-automation-health.sh"
  "Week Ahead Preview|0 18,20 * * 0|America/New_York|run-week-ahead.sh"
)

make_fixture() { # name [date-for-the-sync-log-mtime]
  local name="$1" sync_date="${2:-$FRIDAY}"
  FIXTURE="$FIXTURE_ROOT/$name"
  HOME_DIR="$FIXTURE/home"
  mkdir -p "$HOME_DIR/.local/state" "$FIXTURE/bin"
  local dotfiles="$HOME_DIR/Projects/dotfiles/config/opencode/scripts"
  mkdir -p "$dotfiles"
  printf '%s\n' "$HOME_DIR/Projects/dotfiles" >"$HOME_DIR/.dotfiles_path"
  {
    printf '#!/usr/bin/env bash\nspec=(\n'
    printf '  "%s"\n' "${SPEC_ENTRIES[@]}"
    printf ')\n'
  } >"$dotfiles/provision-automations.sh"
  local entry runner slug
  for entry in "${SPEC_ENTRIES[@]}"; do
    IFS='|' read -r _ _ _ runner <<<"$entry"
    slug="${runner#run-}"
    slug="${slug%.sh}"
    {
      printf '#!/usr/bin/env bash\n'
      printf 'state_dir="%s/.local/state/%s"\n' "$HOME_DIR" "$slug"
    } >"$dotfiles/$runner"
  done
  STATE="$HOME_DIR/.local/state"
  # Week Ahead is judged on its most recent expected Sunday; a completed
  # state for that day keeps every fixture's Sunday-only automation quiet
  # (on a Sunday clock the day's own fires are still in the future).
  local wa_expected
  if [[ "$(TZ='America/New_York' date -d "$sync_date" '+%u')" == "7" ]]; then
    wa_expected="$(TZ='America/New_York' date -d "$sync_date -7 days" '+%F')"
  else
    wa_expected="$(TZ='America/New_York' date -d "$sync_date last sunday" '+%F')"
  fi
  mkdir -p "$STATE/week-ahead"
  printf '{"date": "%s", "status": "completed"}\n' "$wa_expected" \
    >"$STATE/week-ahead/run-state.json"
  # Personal Reporter fires in the evening (19:00/21:00); every test
  # clock is a morning, so the grace period keeps the expected day at
  # yesterday relative to the case's fake date — today's fires are still
  # in the future. A completed state there keeps every fixture quiet.
  local pr_expected
  pr_expected="$(TZ='America/New_York' date -d "$sync_date -1 days" '+%F')"
  mkdir -p "$STATE/personal-reporter"
  printf '{"date": "%s", "status": "completed"}\n' "$pr_expected" \
    >"$STATE/personal-reporter/run-state.json"
  # A fresh sync log so the stale-log check has nothing to say; its mtime is
  # set relative to the case's fake clock, not the real one.
  mkdir -p "$STATE/projects-sync"
  printf 'synced\n' >"$STATE/projects-sync.log"
  touch -d "$sync_date 09:00" "$STATE/projects-sync.log"
  # A recent successful backup so the backup checks are quiet by default.
  local backup="$HOME_DIR/Projects/backup-manager/logs"
  mkdir -p "$backup"
  local recent
  recent="$(TZ='America/New_York' date -d "$FRIDAY 13:54" '+%FT%T.000Z')"
  printf '{"finishedAt": "%s", "outcome": "ok", "steps": [], "lastSuccessAt": "%s"}\n' \
    "$recent" "$recent" >"$backup/backups-last-run.json"
  # A healthy Files Sync state so the files-sync checks are quiet by
  # default: outcome ok with that morning's 6 AM ET run as lastSuccessAt.
  mkdir -p "$STATE/files-sync"
  printf '{"runDate": "%s", "outcome": "ok", "reason": null, "counts": {"listed": 3, "present": 3, "copied": 0, "failed": 0, "conflicts": 0}, "bytesCopied": 0, "conflicts": [], "failedFiles": [], "lastSuccessAt": "%s 06:00", "finishedAt": "%s 06:01:00"}\n' \
    "$sync_date" "$sync_date" "$sync_date" >"$STATE/files-sync/last-run.json"
}

# Stub commands: every system source the checker touches is faked to a
# healthy value so each case controls exactly one variable. A case can
# override the defaults by setting STUB_OPENCODE_STATE (unit is-active
# output), STUB_MAINT_LAST / STUB_MAINT_NEXT (server-maintenance timer
# trigger timestamps), or STUB_DAEMON_PID (pgrep output; empty = no daemon)
# around the make_stubs call.
make_stubs() {
  local bin="$1"
  local opencode_state="${STUB_OPENCODE_STATE-active}"
  local maint_last="${STUB_MAINT_LAST-Sun 2026-12-06 05:00:00 EST}"
  local maint_next="${STUB_MAINT_NEXT-Sun 2026-12-13 05:00:00 EST}"
  local daemon_pid="${STUB_DAEMON_PID-4242}"
  local files_sync_timer="${STUB_FILES_SYNC_TIMER-active}"
  local watchtower_timer="${STUB_WATCHTOWER_TIMER-active}"
  local watchtower_result="${STUB_WATCHTOWER_RESULT-success}"
  local gh_auth="${STUB_GH_AUTH-ok}"
  local upd_timer_state="${STUB_SERVER_UPDATE_STATE-active}"
  local upd_enabled="${STUB_SERVER_UPDATE_ENABLED-enabled}"
  local upd_result="${STUB_SERVER_UPDATE_RESULT-success}"
  local obs_state="${STUB_OBSIDIAN_SYNC_STATE-active}"
  local obs_enabled="${STUB_OBSIDIAN_SYNC_ENABLED-enabled}"
  local backstop_state="${STUB_BACKSTOP_STATE-active}"
  local backstop_next="${STUB_BACKSTOP_NEXT-Tue 2026-12-15 14:05:00 EST}"
  local backstop_result="${STUB_BACKSTOP_RESULT-success}"
  cat >"$bin/opencode" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "api experimental.automation.list")
    printf '{"data": ['
    sep=""
    while IFS='|' read -r name cron tz runner; do
      [[ -n "$name" ]] || continue
      printf '%s{"name":"%s","trigger":{"cron":"%s","tz":"%s"},"action":{"command":"/x/config/opencode/scripts/%s"}}' \
        "$sep" "$name" "$cron" "$tz" "$runner"
      sep=","
    done < "$AH_SPEC_FIXTURE"
    printf ']}\n'
    ;;
  "mcp list")
    # STUB_MCP_BEHAVIOR (read at run time) simulates a cold service:
    #   fail-first:N — print nothing for the first N calls, then the table
    #   garbage      — always print text with no status lines
    if [[ -n "${STUB_MCP_BEHAVIOR:-}" ]]; then
      cf="$(dirname "$0")/mcp-list-count"
      n="$(cat "$cf" 2>/dev/null || echo 0)"
      case "$STUB_MCP_BEHAVIOR" in
        "fail-first:"*)
          if ((n < ${STUB_MCP_BEHAVIOR#fail-first:})); then
            printf '%s' $((n + 1)) >"$cf"
            exit 0
          fi
          ;;
        "garbage")
          printf 'service is booting\n'
          exit 0
          ;;
      esac
    fi
    printf '✓ calendar  connected\n✓ tasks  connected\n✓ github  connected\n✓ gmail  connected\n'
    ;;
  *) exit 0 ;;
esac
EOF
  cat >"$bin/systemctl" <<EOF
#!/usr/bin/env bash
case "\$*" in
  *"is-active opencode.service"*) echo "$opencode_state" ;;
  *"--user show opencode.service -p NRestarts"*) echo 0 ;;
  *"show reboot-window.timer -p LastTriggerUSec"*) echo "Sun 2026-12-13 04:30:00 EST" ;;
  *"show reboot-window.timer -p NextElapseUSecRealtime"*) echo "Wed 2026-12-09 04:30:00 EST" ;;
  *"show server-maintenance.timer -p LastTriggerUSec"*) echo "$maint_last" ;;
  *"show server-maintenance.timer -p NextElapseUSecRealtime"*) echo "$maint_next" ;;
  *"show apt-daily-upgrade.timer -p LastTriggerUSec"*) echo "Mon 2026-12-07 06:00:00 EST" ;;
  *"show apt-daily-upgrade.timer -p NextElapseUSecRealtime"*) echo "Wed 2026-12-09 06:00:00 EST" ;;
  *"is-active server-update.timer"*) echo "$upd_timer_state" ;;
  *"is-enabled server-update.timer"*) echo "$upd_enabled" ;;
  *"show server-update.service -p Result"*) echo "$upd_result" ;;
  *"is-active files-sync.timer"*) echo "$files_sync_timer" ;;
  *"is-active watchtower.timer"*) echo "$watchtower_timer" ;;
  *"--user show watchtower.service -p Result"*) echo "$watchtower_result" ;;
  *"--user is-active obsidian-sync.service"*) echo "$obs_state" ;;
  *"--user is-enabled obsidian-sync.service"*) echo "$obs_enabled" ;;
  *"--user is-active automation-health-backstop.timer"*) echo "$backstop_state" ;;
  *"--user show automation-health-backstop.timer -p NextElapseUSecRealtime"*) echo "$backstop_next" ;;
  *"--user show automation-health-backstop.service -p Result"*) echo "$backstop_result" ;;
  *"--failed"*) echo "" ;;
  *) echo active ;;
esac
EOF
  cat >"$bin/gh" <<EOF
#!/usr/bin/env bash
case "\$*" in
  *"auth status"*) if [ "$gh_auth" = "ok" ]; then exit 0; else echo "gh: auth failed (stub)" >&2; exit "$gh_auth"; fi ;;
esac
exit 0
EOF
  cat >"$bin/pgrep" <<EOF
#!/usr/bin/env bash
if [[ -n "$daemon_pid" ]]; then printf '%s\n' "$daemon_pid"; exit 0; fi
exit 1
EOF
  cat >"$bin/journalctl" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *"-u obsidian-sync.service"*)
    # STUB_OBSIDIAN_JOURNAL_FILE (read at run time) carries the fake
    # sync journal for the obsidian-sync error cases; empty = healthy.
    if [[ -n "${STUB_OBSIDIAN_JOURNAL_FILE:-}" &&
      -f "$STUB_OBSIDIAN_JOURNAL_FILE" ]]; then
      cat "$STUB_OBSIDIAN_JOURNAL_FILE"
    fi
    ;;
  *) echo "kernel boot line" ;;
esac
EOF
  cat >"$bin/tailscale" <<'EOF'
#!/usr/bin/env bash
echo '{"BackendState": "Running"}'
EOF
  cat >"$bin/docker" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  cat >"$bin/apt" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  cat >"$bin/logger" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  cat >"$bin/apt-check-stub" <<'EOF'
#!/usr/bin/env bash
echo "0;0"
EOF
  cat >"$bin/df" <<'EOF'
#!/usr/bin/env bash
case "$2" in
  -i)
    printf 'Filesystem Type Inodes IUsed IFree IUse%% Mounted on\n'
    printf '/dev/sda1 ext4 1000000 100000 900000 10%% /\n'
    ;;
  *)
    printf 'Filesystem Type 1K-blocks Used Available Use%% Mounted on\n'
    printf '/dev/sda1 ext4 104857600 37748736 67108864 36%% /\n'
    printf '/dev/sdb1 exfat 976486400 118489088 858231808 13%% /mnt/t7\n'
    ;;
esac
EOF
  chmod +x "$bin"/*
}

run_check() { # fixture-dir (informational) -> sets OUT, RC
  local _fixture="$1"
  (
    export HOME="$HOME_DIR"
    export PATH="$FIXTURE/bin:$PATH"
    export AUTOMATION_HEALTH_STATE_ROOT="$STATE/automation-health"
    export AUTOMATION_HEALTH_NOW="${AH_NOW:?}"
    export AUTOMATION_HEALTH_APT_CHECK="$FIXTURE/bin/apt-check-stub"
    export AUTOMATION_HEALTH_RUN_DIR="$FIXTURE/run"
    export AUTOMATION_HEALTH_PROC_DIR="$FIXTURE/proc"
    export AUTOMATION_HEALTH_BACKUP_DIR="$HOME_DIR/Projects/backup-manager"
    export AUTOMATION_HEALTH_FILES_SYNC_STATE="$STATE/files-sync"
    export AUTOMATION_HEALTH_NOTES_DIR="$HOME_DIR/Notes"
    export AH_SPEC_FIXTURE="$FIXTURE/spec.txt"
    # Tests run the MCP retry with no wait; cases set STUB_MCP_BEHAVIOR to
    # simulate a cold service racing the `mcp list` call.
    export STUB_MCP_BEHAVIOR="${STUB_MCP_BEHAVIOR:-}"
    export STUB_OBSIDIAN_JOURNAL_FILE="${STUB_OBSIDIAN_JOURNAL_FILE:-}"
    export MCP_RETRY_SECONDS="${MCP_RETRY_SECONDS:-0}"
    mkdir -p "$FIXTURE/run" "$FIXTURE/proc"
    printf 'MemTotal:  16000000 kB\nMemAvailable:  8000000 kB\nSwapTotal:  2000000 kB\nSwapFree:  2000000 kB\n' \
      >"$FIXTURE/proc/meminfo"
    printf '%s\n' "${SPEC_ENTRIES[@]}" >"$FIXTURE/spec.txt"
    "$CHECKER" --check
  )
  RC=$?
  OUT="$(jq -c '{ids: [.findings[].id], kind}' \
    "$STATE/automation-health/last-report.json" 2>/dev/null || echo '{}')"
}

findings_raw() { # fixture -> raw findings array text
  jq -c '.findings' "$STATE/automation-health/last-report.json" 2>/dev/null
}

# Seed the first-seen baseline far in the past so every automation is judged.
seed_baseline() {
  mkdir -p "$STATE/automation-health"
  printf '{"firstSeen": {"Sale Watch scan": "2026-11-01", "GitHub Security Issues review": "2026-11-01", "Cyber Security Morning Brief": "2026-11-01", "Weekly Market Wrap": "2026-11-01", "Morning Brief": "2026-11-01", "Personal Reporter digest": "2026-11-01", "GitHub Standards Audit": "2026-11-01", "Automation Health": "2026-11-01", "Week Ahead Preview": "2026-11-01"}, "open": {}, "resolved": []}\n' \
    >"$STATE/automation-health/alerts.json"
}

write_state() { # slug json
  mkdir -p "$STATE/$1"
  printf '%s\n' "$2" >"$STATE/$1/run-state.json"
}

# ---------------------------------------------------------------------------
# Cases
# ---------------------------------------------------------------------------

# 1. A healthy Saturday: the weekday-only Cybersecurity Brief and the weekly
#    Market Wrap are both judged on Friday and find completed states there.
make_fixture healthy-saturday "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
# GitHub Security Issues is Monday-only; its most recent expected day is the
# previous Monday (2026-12-07), so a completed state for that day is healthy.
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check healthy-saturday
assert_exit "healthy Saturday exits 0 (nothing to report)" 0 "$RC"
assert_absent_finding "no missed finding on a healthy Saturday" "missed" "$OUT"

# 2. A missed daily run: Morning Brief's state still shows yesterday.
make_fixture missed-brief "$MONDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$MONDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$MONDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
AH_NOW="$MONDAY 11:00"
run_check missed-brief
assert_exit "missed run exits 10" 10 "$RC"
assert_finding "missed Morning Brief is reported with its expected day" \
  "automation:morning-brief:$MONDAY" "$OUT"

# 3. The monthly audit is judged on the 1st, even on the 2nd.
make_fixture second-of-month "$SECOND"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SECOND\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$SECOND\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SECOND\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"2026-12-01\", \"status\": \"completed\"}"
# GitHub Audit has no state file at all -> missed for 2026-12-01.
AH_NOW="$SECOND 11:00"
run_check second-of-month
assert_finding "GitHub Audit judged on the 1st when run on the 2nd" \
  "automation:github-standards-audit:$FIRST" "$OUT"

# 4. A completed state carrying lastError means the final retry failed.
make_fixture final-retry-failed "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\", \"lastError\": \"no GH_TOKEN; not running\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check final-retry-failed
assert_finding "completed-with-lastError is a failure" \
  "automation:github-standards-audit:$FIRST" "$OUT"

# 5. Started but never finished.
make_fixture unfinished "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"started\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check unfinished
assert_finding "started-but-not-finished is a failure" \
  "automation:morning-brief:$SATURDAY" "$OUT"

# 6. An unrecognized state shape is a warning, never silent.
make_fixture unknown-shape "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health '{"weird": true}'
AH_NOW="$SATURDAY 11:00"
run_check unknown-shape
assert_finding "unrecognized state shape is reported" \
  "automation:automation-health:state-shape" "$OUT"

# 7. Dedup: the same finding on a second run is not notify-worthy again.
make_fixture dedup "$MONDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$MONDAY 11:00"
run_check dedup # first run: notify-worthy (exit 10)
assert_exit "first sighting of a missed run exits 10" 10 "$RC"
# The skill would now send and run --mark-sent; simulate it.
(
  export HOME="$HOME_DIR" PATH="$FIXTURE/bin:$PATH"
  export AUTOMATION_HEALTH_STATE_ROOT="$STATE/automation-health"
  export AUTOMATION_HEALTH_NOW="$MONDAY 11:00"
  export AUTOMATION_HEALTH_APT_CHECK="$FIXTURE/bin/apt-check-stub"
  export AUTOMATION_HEALTH_RUN_DIR="$FIXTURE/run"
  export AUTOMATION_HEALTH_PROC_DIR="$FIXTURE/proc"
  export AUTOMATION_HEALTH_BACKUP_DIR="$HOME_DIR/Projects/backup-manager"
  export AH_SPEC_FIXTURE="$FIXTURE/spec.txt"
  "$CHECKER" --mark-sent >/dev/null
)
run_check dedup # second run: same finding, already notified
assert_exit "already-notified finding does not re-alert" 0 "$RC"
# The mark-sent step must actually record the notification: it reads
# last-report.json (the report the email was composed from), not a
# per-invocation temp findings file. Before 2026-12-20 the temp file
# was always empty in the --mark-sent process, lastNotified stayed
# null forever, and the 3-day reminder in case 8 could never fire.
dedup_notified="$(jq -r --arg id "automation:morning-brief:$MONDAY" \
  '.open[$id].lastNotified // ""' "$STATE/automation-health/alerts.json" 2>/dev/null)"
if [[ -n "$dedup_notified" ]]; then
  pass "mark-sent records lastNotified from the report"
else
  FAIL_DETAIL="lastNotified is empty for automation:morning-brief:$MONDAY after --mark-sent"
  fail "mark-sent records lastNotified from the report"
fi

# 7b. A canonical failed status for the expected day is a failure, with
#     its lastError quoted in the finding.
make_fixture canonical-failed "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"failed\", \"lastError\": \"Gmail send failed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check canonical-failed
assert_finding "a canonical failed status is reported with its day" \
  "automation:morning-brief:$SATURDAY" "$OUT"
assert_contains "the failed finding quotes lastError" "Gmail send failed" \
  "$(findings_raw)"

# 7c. A legacy shape is now an unrecognized-shape warning: the fleet
#     writes the canonical contract, so a drifted automation must be
#     loudly unwatched rather than silently misread.
make_fixture legacy-shape "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"sent\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check legacy-shape
assert_exit "a legacy shape is still notify-worthy (exits 10)" 10 "$RC"
assert_finding "a legacy sent shape is reported as unrecognized" \
  "automation:morning-brief:state-shape" "$OUT"

# 8. One reminder after 3 days: backdate the last notification.
make_fixture reminder "$MONDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$MONDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$MONDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
AH_NOW="$MONDAY 11:00"
run_check reminder # first run records the finding
(
  export HOME="$HOME_DIR" PATH="$FIXTURE/bin:$PATH"
  export AUTOMATION_HEALTH_STATE_ROOT="$STATE/automation-health"
  export AUTOMATION_HEALTH_NOW="$MONDAY 11:00"
  "$CHECKER" --mark-sent >/dev/null
)
# Backdate the notification by 4 days and re-check with a later clock.
jq --arg d "2026-12-10 11:00:00" --arg id "automation:morning-brief:$MONDAY" \
  '.open[$id].lastNotified = $d' \
  "$STATE/automation-health/alerts.json" >"$STATE/automation-health/alerts.json.tmp" &&
  mv "$STATE/automation-health/alerts.json.tmp" "$STATE/automation-health/alerts.json"
AH_NOW="$MONDAY 15:00"
run_check reminder
assert_exit "finding older than 3 days reminds (exits 10)" 10 "$RC"

# 9. The Sunday all-clear: healthy day, all-clear on by default.
make_fixture all-clear "$SUNDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
AH_NOW="$SUNDAY 11:00"
run_check all-clear
assert_exit "Sunday all-clear exits 10" 10 "$RC"
assert_contains "all-clear report kind" '"kind":"all-clear"' "$OUT"
email_out="$(
  export HOME="$HOME_DIR" PATH="$FIXTURE/bin:$PATH"
  export AUTOMATION_HEALTH_STATE_ROOT="$STATE/automation-health"
  export AUTOMATION_HEALTH_NOW="$SUNDAY 11:00"
  "$CHECKER" --print-email 2>/dev/null
)"
assert_contains "all-clear subject" "All clear, week of December 13" "$email_out"
assert_contains "all-clear lists every automation" "GitHub Standards Audit" "$email_out"
assert_contains "all-clear lists timers" "reboot-window.timer" "$email_out"
assert_contains "all-clear lists the Files Sync result" "Files Sync" "$email_out"

# 10. All-clear off: the same healthy Sunday sends nothing.
make_fixture all-clear-off "$SUNDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
mkdir -p "$STATE/automation-health"
printf '{"weekly_all_clear": false}\n' >"$STATE/automation-health/config.json"
write_state sale-watch "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
AH_NOW="$SUNDAY 11:00"
run_check all-clear-off
assert_exit "all-clear disabled exits 0 (silent)" 0 "$RC"

# 11. Dry run never writes state.
make_fixture dry-run "$MONDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state morning-brief "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}" # stale on Monday
write_state sale-watch "{\"date\": \"$MONDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$MONDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
AH_NOW="$MONDAY 11:00"
state_before="$(cat "$STATE/automation-health/run-state.json")"
dry_out="$(
  export HOME="$HOME_DIR" PATH="$FIXTURE/bin:$PATH"
  export AUTOMATION_HEALTH_STATE_ROOT="$STATE/automation-health"
  export AUTOMATION_HEALTH_NOW="$MONDAY 11:00"
  export AUTOMATION_HEALTH_APT_CHECK="$FIXTURE/bin/apt-check-stub"
  export AUTOMATION_HEALTH_RUN_DIR="$FIXTURE/run"
  export AUTOMATION_HEALTH_PROC_DIR="$FIXTURE/proc"
  export AUTOMATION_HEALTH_BACKUP_DIR="$HOME_DIR/Projects/backup-manager"
  export AH_SPEC_FIXTURE="$FIXTURE/spec.txt"
  "$CHECKER" --check --dry-run 2>/dev/null
)"
assert_contains "dry run reports its findings count" "finding" "$dry_out"
state_after="$(cat "$STATE/automation-health/run-state.json")"
if [[ "$state_before" == "$state_after" ]]; then
  pass "dry run writes no state"
else
  FAIL_DETAIL="run-state.json changed during the dry run"
  fail "dry run writes no state"
fi

# 12. Alert email for a real finding: subject says Action needed.
make_fixture alert-email "$MONDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state morning-brief "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
write_state sale-watch "{\"date\": \"$MONDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$MONDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$SUNDAY\", \"status\": \"completed\"}"
AH_NOW="$MONDAY 11:00"
run_check alert-email
assert_exit "alert run exits 10" 10 "$RC"
email_out="$(
  export HOME="$HOME_DIR" PATH="$FIXTURE/bin:$PATH"
  export AUTOMATION_HEALTH_STATE_ROOT="$STATE/automation-health"
  export AUTOMATION_HEALTH_NOW="$MONDAY 11:00"
  "$CHECKER" --print-email 2>/dev/null
)"
assert_contains "alert subject names the day" "Action needed, Monday, December 14" "$email_out"
assert_contains "alert body names the missed run" "Morning Brief: no clean completed run" "$email_out"
assert_contains "alert body includes a Try hint" "Try: tail" "$email_out"

# 13. Guard: completed day is a no-op (exit 2), fresh day starts.
make_fixture guard
make_stubs "$FIXTURE/bin"
mkdir -p "$STATE/automation-health"
printf '{"date": "%s", "status": "completed", "outcome": "ok", "attempts": 1}\n' "$MONDAY" \
  >"$STATE/automation-health/run-state.json"
guard_out="$(
  export HOME="$HOME_DIR" PATH="$FIXTURE/bin:$PATH"
  export AUTOMATION_HEALTH_STATE_ROOT="$STATE/automation-health"
  export AUTOMATION_HEALTH_NOW="$MONDAY 11:00"
  "$CHECKER" --guard 2>/dev/null
)"
assert_exit "guard on a completed day exits 2" 2 "$?"
assert_contains "guard no-op message" "already completed" "$guard_out"

# 14. The watchdog's own guard overwrites run-state.json moments before
#     the self-check reads it, so a guard-fresh "started" state for today
#     is judged from run.log, never read as evidence about the expected
#     day (which would flag every single day).
make_fixture self-guard-fresh "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$SATURDAY\", \"status\": \"started\"}"
printf '[%s 13:00:16 -0500] Automation Health run finished (status 0)\n' "$FRIDAY" \
  >"$STATE/automation-health/run.log"
AH_NOW="$SATURDAY 11:00"
run_check self-guard-fresh
assert_exit "guard-fresh self-state with a clean log is a healthy day" 0 "$RC"
assert_absent_finding "guard-fresh self-state is not judged unfinished" \
  "automation:automation-health:" "$OUT"

# 15. The same guard-fresh state with no finished line in run.log for the
#     expected day is a genuine miss.
make_fixture self-no-log "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$SATURDAY\", \"status\": \"started\"}"
: >"$STATE/automation-health/run.log"
AH_NOW="$SATURDAY 11:00"
run_check self-no-log
assert_finding "no run.log finish for the expected day is reported" \
  "automation:automation-health:$FRIDAY" "$OUT"

# 16. A non-zero finish for the expected day is a failure, even when the
#     state file has already moved on to today's in-progress run.
make_fixture self-failed-log "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$SATURDAY\", \"status\": \"started\"}"
printf '[%s 13:00:16 -0500] Automation Health run finished (status 1)\n' "$FRIDAY" \
  >"$STATE/automation-health/run.log"
AH_NOW="$SATURDAY 11:00"
run_check self-failed-log
assert_finding "non-zero run.log finish is reported" \
  "automation:automation-health:$FRIDAY" "$OUT"

# 17. An inactive unit with a live daemon is the detached case: a warning
#     with the reconcile hint, not a false "nothing fires" critical.
make_fixture service-detached "$SATURDAY"
STUB_OPENCODE_STATE="inactive" make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check service-detached
assert_finding "a detached daemon is a warning" "service:opencode:detached" "$OUT"
assert_absent_finding "a detached daemon is not reported as inactive" \
  "service:opencode:inactive" "$OUT"

# 18. An inactive unit with no daemon at all is the real emergency.
make_fixture service-down "$SATURDAY"
STUB_OPENCODE_STATE="inactive" STUB_DAEMON_PID="" make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check service-down
assert_finding "no daemon at all is the inactive critical" \
  "service:opencode:inactive" "$OUT"

# 19. A newly provisioned weekly timer with a future next trigger has not
#     had its first fire yet and is healthy, not "never triggered".
make_fixture timer-first-fire-pending "$SATURDAY"
STUB_MAINT_LAST="" make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check timer-first-fire-pending
assert_exit "a pending first timer fire is a healthy day" 0 "$RC"
assert_absent_finding "a pending first timer fire is not flagged" \
  "timer:server-maintenance.timer:never-triggered" "$OUT"

# 20. No last trigger AND no next trigger means the timer is wedged.
make_fixture timer-wedged "$SATURDAY"
STUB_MAINT_LAST="" STUB_MAINT_NEXT="" make_stubs "$FIXTURE/bin"
seed_baseline
write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-security '{"date": "2026-12-07", "status": "completed"}'
write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check timer-wedged
assert_finding "a wedged timer is flagged" \
  "timer:server-maintenance.timer:never-triggered" "$OUT"

# Healthy automation states shared by the Files Sync cases below: with
# every automation quiet, exactly one files-sync variable is under test.
fs_seed_healthy() {
  write_state sale-watch "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
  write_state github-security '{"date": "2026-12-07", "status": "completed"}'
  write_state cyber-security-brief "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
  write_state weekly-market-wrap "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
  write_state morning-brief "{\"date\": \"$SATURDAY\", \"status\": \"completed\"}"
  write_state github-audit "{\"date\": \"$FIRST\", \"status\": \"completed\"}"
  write_state automation-health "{\"date\": \"$FRIDAY\", \"status\": \"completed\"}"
}
fs_write_state() { # json
  printf '%s\n' "$1" >"$STATE/files-sync/last-run.json"
}

# 21. Files Sync: a failed run is critical and names its reason.
make_fixture fs-failed "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
fs_write_state "{\"runDate\": \"$SATURDAY\", \"outcome\": \"failed\", \"reason\": \"t7-not-mounted\", \"counts\": {\"listed\": 0, \"present\": 0, \"copied\": 0, \"failed\": 1, \"conflicts\": 0}, \"bytesCopied\": 0, \"conflicts\": [], \"failedFiles\": [], \"lastSuccessAt\": null, \"finishedAt\": \"$SATURDAY 06:01:00\"}"
AH_NOW="$SATURDAY 11:00"
run_check fs-failed
assert_finding "a failed Files Sync run is critical" "files-sync:failed" "$OUT"
assert_contains "the failed finding names the reason" "t7-not-mounted" \
  "$(findings_raw)"

# 22. Files Sync: size conflicts warn even on an otherwise ok run.
make_fixture fs-conflicts "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
fs_write_state "{\"runDate\": \"$SATURDAY\", \"outcome\": \"ok\", \"reason\": null, \"counts\": {\"listed\": 4, \"present\": 3, \"copied\": 0, \"failed\": 0, \"conflicts\": 1}, \"bytesCopied\": 0, \"conflicts\": [\"Books/a.bin\"], \"failedFiles\": [], \"lastSuccessAt\": \"$SATURDAY 06:00\", \"finishedAt\": \"$SATURDAY 06:01:00\"}"
AH_NOW="$SATURDAY 11:00"
run_check fs-conflicts
assert_finding "size conflicts are a warning" "files-sync:conflicts" "$OUT"

# 23. Files Sync: a missing result file warns.
make_fixture fs-no-report "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
rm -rf "$STATE/files-sync"
AH_NOW="$SATURDAY 11:00"
run_check fs-no-report
assert_finding "a missing Files Sync report warns" "files-sync:no-report" "$OUT"

# 24. Files Sync: the last success going stale warns after 8 days.
make_fixture fs-stale "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
fs_stale_day="$(TZ='America/New_York' date -d "$SATURDAY -9 days" '+%F')"
fs_write_state "{\"runDate\": \"$fs_stale_day\", \"outcome\": \"ok\", \"reason\": null, \"counts\": {\"listed\": 3, \"present\": 3, \"copied\": 0, \"failed\": 0, \"conflicts\": 0}, \"bytesCopied\": 0, \"conflicts\": [], \"failedFiles\": [], \"lastSuccessAt\": \"$fs_stale_day 06:00\", \"finishedAt\": \"$fs_stale_day 06:01:00\"}"
AH_NOW="$SATURDAY 11:00"
run_check fs-stale
assert_finding "a stale last success warns" "files-sync:stale" "$OUT"

# 25. Files Sync: a missing or inactive timer warns like the others.
make_fixture fs-timer-inactive "$SATURDAY"
STUB_FILES_SYNC_TIMER="inactive" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check fs-timer-inactive
assert_finding "an inactive files-sync timer warns" \
  "timer:files-sync.timer:inactive" "$OUT"

# 25b. Watchtower: a missing or inactive timer warns (issue #138 moved
#      Watchtower to a systemd user timer on the home server).
make_fixture wt-timer-inactive "$SATURDAY"
STUB_WATCHTOWER_TIMER="inactive" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check wt-timer-inactive
assert_finding "an inactive watchtower timer warns" \
  "timer:watchtower.timer:inactive" "$OUT"

# 25c. Watchtower: the last run-once pass failing warns — containers
#      drift from their tags until it is noticed (the abandoned
#      containrrr image crashed on modern Docker without any signal).
make_fixture wt-failed "$SATURDAY"
STUB_WATCHTOWER_RESULT="exit-code" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check wt-failed
assert_finding "a failed watchtower run warns" "watchtower:failed" "$OUT"

# 25d. Watchtower: a healthy timer and result stay quiet.
make_fixture wt-healthy "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check wt-healthy
assert_absent_finding "a healthy watchtower stays quiet" \
  "watchtower" "$OUT"

# 25e. gh auth: a failed `gh auth status` warns — the gh token store is
#      this machine's only durable git credential provider, and a dead
#      token breaks every GitHub fetch and push (issue #141 follow-up).
make_fixture gh-failed "$SATURDAY"
STUB_GH_AUTH=1 make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check gh-failed
assert_finding "a failed gh auth status warns" "gh-auth:unauthenticated" "$OUT"

# 25f. gh auth: a missing gh binary warns through the same finding.
make_fixture gh-absent "$SATURDAY"
STUB_GH_AUTH=127 make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check gh-absent
assert_finding "a missing gh binary warns" "gh-auth:unauthenticated" "$OUT"

# 25g. gh auth: an authenticated token stays quiet.
make_fixture gh-healthy "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check gh-healthy
assert_absent_finding "an authenticated gh token stays quiet" \
  "gh-auth" "$OUT"

# 26. MCP: a cold service races the `mcp list` call — the first attempts
#     return an empty table while the connections re-establish, so the
#     checker retries and recovers instead of reporting every server down
#     (the 2026-12-13 13:00 ET false alert).
make_fixture mcp-cold-race "$SATURDAY"
make_stubs "$FIXTURE/bin"
STUB_MCP_BEHAVIOR="fail-first:2" # the stub reads this at run time
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check mcp-cold-race
assert_absent_finding "a cold service is retried, not reported" \
  "mcp:gmail:down" "$OUT"
assert_absent_finding "no unparseable finding when a retry recovers" \
  "mcp:unparseable" "$OUT"
assert_contains "two empty tables were consumed by retries" "2" \
  "$(cat "$FIXTURE/bin/mcp-list-count" 2>/dev/null)"

# 27. MCP: output that never carries status lines is reported once, with
#     the raw output saved for the next investigation.
make_fixture mcp-garbage "$SATURDAY"
make_stubs "$FIXTURE/bin"
STUB_MCP_BEHAVIOR="garbage" # the stub reads this at run time
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check mcp-garbage
assert_exit "garbage MCP output exits 10" 10 "$RC"
assert_finding "unparseable MCP output is reported" "mcp:unparseable" "$OUT"
assert_finding "a garbage table reads each server as down" \
  "mcp:gmail:down" "$OUT"
assert_contains "the raw output is saved for investigation" "service is booting" \
  "$(cat "$STATE/automation-health/mcp-raw.txt" 2>/dev/null)"
# Case 27's STUB_MCP_BEHAVIOR is a plain assignment, so it would leak
# into every later case's run_check; clear it.
unset STUB_MCP_BEHAVIOR

# 28. Personal Reporter: a completed date state for the
#     expected day is healthy, and the grace period keeps the evening
#     job judged on yesterday at a morning clock — today's 19:00/21:00
#     fires are still in the future, so they must not count as due.
make_fixture pr-healthy "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check pr-healthy
assert_exit "Personal Reporter completed for the expected day is healthy" 0 "$RC"
assert_absent_finding "an evening job is judged on yesterday at a morning clock" \
  "automation:personal-reporter-digest" "$OUT"

# 29. Personal Reporter: a failed day (status failed) is a failure, not ok.
make_fixture pr-failed "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
write_state personal-reporter "{\"date\": \"$FRIDAY\", \"status\": \"failed\"}"
AH_NOW="$SATURDAY 11:00"
run_check pr-failed
assert_finding "a failed Personal Reporter day is reported with its day" \
  "automation:personal-reporter-digest:$FRIDAY" "$OUT"

# 30. Personal Reporter: started but never finished is a failure.
make_fixture pr-unfinished "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
write_state personal-reporter "{\"date\": \"$FRIDAY\", \"status\": \"started\"}"
AH_NOW="$SATURDAY 11:00"
run_check pr-unfinished
assert_finding "an unfinished Personal Reporter day is reported" \
  "automation:personal-reporter-digest:$FRIDAY" "$OUT"

# 31. Personal Reporter: a date older than the expected day
#     means the digest never ran for the expected day.
make_fixture pr-missed "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
write_state personal-reporter "{\"date\": \"2026-12-10\", \"status\": \"completed\"}"
AH_NOW="$SATURDAY 11:00"
run_check pr-missed
assert_finding "a stale Personal Reporter day is reported as missed" \
  "automation:personal-reporter-digest:$FRIDAY" "$OUT"

# 32. Obsidian sync: a stopped service means stale vault data everywhere.
make_fixture obs-inactive "$SATURDAY"
STUB_OBSIDIAN_SYNC_STATE="inactive" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check obs-inactive
assert_finding "an inactive obsidian-sync.service warns" \
  "obsidian-sync:inactive" "$OUT"

# 33. Obsidian sync: a running service that would not survive a reboot.
make_fixture obs-disabled "$SATURDAY"
STUB_OBSIDIAN_SYNC_ENABLED="disabled" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check obs-disabled
assert_finding "a disabled obsidian-sync.service warns" \
  "obsidian-sync:disabled" "$OUT"

# 34. Obsidian sync: auth errors in the service journal, with the latest
#     line quoted in the finding.
make_fixture obs-journal "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
printf '%s\n' \
  "[Sat 09:00] obsidian-sync: vault synced" \
  "[Sat 09:42] obsidian-sync: account logged out; reconnect required" \
  >"$FIXTURE/obs-journal.txt"
STUB_OBSIDIAN_JOURNAL_FILE="$FIXTURE/obs-journal.txt" AH_NOW="$SATURDAY 11:00" \
  run_check obs-journal
assert_finding "sync journal errors warn" "obsidian-sync:journal" "$OUT"
assert_contains "the journal finding quotes the latest error" \
  "logged out" "$(findings_raw)"

# 35. Obsidian sync: disconnects with no successful sync after the last
#     one warn; the routine reconnects on a healthy day must stay quiet.
make_fixture obs-disconnects "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
printf '%s\n' \
  "[Sat 08:00] obsidian-sync: disconnected" \
  "[Sat 09:00] obsidian-sync: disconnected" \
  "[Sat 10:00] obsidian-sync: disconnected" \
  >"$FIXTURE/obs-journal.txt"
STUB_OBSIDIAN_JOURNAL_FILE="$FIXTURE/obs-journal.txt" AH_NOW="$SATURDAY 11:00" \
  run_check obs-disconnects
assert_finding "disconnects with no later sync warn" "obsidian-sync:journal" "$OUT"
printf '%s\n' "[Sat 10:05] obsidian-sync: Fully synced" \
  >>"$FIXTURE/obs-journal.txt"
STUB_OBSIDIAN_JOURNAL_FILE="$FIXTURE/obs-journal.txt" AH_NOW="$SATURDAY 11:00" \
  run_check obs-disconnects
assert_absent_finding "a recovered reconnect is routine, not a finding" \
  "obsidian-sync:journal" "$OUT"

# 35b. A busy vault can go hours without an idle "Fully synced" line;
#      transfer confirmations after the last disconnect prove recovery
#      just as well, so traffic without the idle line must stay quiet.
printf '%s\n' \
  "[Sat 08:00] obsidian-sync: disconnected" \
  "[Sat 09:00] obsidian-sync: disconnected" \
  "[Sat 10:00] obsidian-sync: disconnected" \
  "[Sat 10:05] obsidian-sync: Accepted Computers/AI/AI Strategy.md" \
  "[Sat 10:06] obsidian-sync: Upload complete Computers/AI/AI Strategy.md" \
  >"$FIXTURE/obs-journal.txt"
STUB_OBSIDIAN_JOURNAL_FILE="$FIXTURE/obs-journal.txt" AH_NOW="$SATURDAY 11:00" \
  run_check obs-disconnects
assert_absent_finding "transfer activity after a disconnect proves recovery" \
  "obsidian-sync:journal" "$OUT"

# 36. Obsidian sync: conflict files in the vault are reported with paths.
make_fixture obs-conflicts "$SATURDAY"
make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
mkdir -p "$HOME_DIR/Notes/Computers/AI/Agents/Sale Watch"
printf 'stale copy\n' \
  >"$HOME_DIR/Notes/Computers/AI/Agents/Sale Watch/Sale Watch State (conflicted copy 2026-12-11).md"
AH_NOW="$SATURDAY 11:00"
run_check obs-conflicts
assert_finding "conflicted copy files warn" "obsidian-sync:conflicts" "$OUT"
assert_contains "the conflict finding carries the path" \
  "conflicted copy 2026-12-11" "$(findings_raw)"

# 37. server-update: a missing or inactive upgrade timer warns.
make_fixture upd-inactive "$SATURDAY"
STUB_SERVER_UPDATE_STATE="inactive" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check upd-inactive
assert_finding "an inactive server-update.timer warns" \
  "timer:server-update.timer:inactive" "$OUT"

# 38. server-update: an active timer that is not enabled warns.
make_fixture upd-disabled "$SATURDAY"
STUB_SERVER_UPDATE_ENABLED="disabled" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check upd-disabled
assert_finding "a disabled server-update.timer warns" \
  "timer:server-update.timer:disabled" "$OUT"

# 39. server-update: the last upgrade run failing warns.
make_fixture upd-failed "$SATURDAY"
STUB_SERVER_UPDATE_RESULT="exit-code" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check upd-failed
assert_finding "a failed server-update run warns" "server-update:failed" "$OUT"

# 40. Backstop: a dead backstop timer means a dead daemon goes unnoticed.
make_fixture backstop-inactive "$SATURDAY"
STUB_BACKSTOP_STATE="inactive" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check backstop-inactive
assert_finding "an inactive backstop timer warns" \
  "timer:automation-health-backstop.timer:inactive" "$OUT"

# 41. Backstop: an active timer with no next trigger is wedged.
make_fixture backstop-no-next "$SATURDAY"
STUB_BACKSTOP_NEXT="n/a" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check backstop-no-next
assert_finding "a wedged backstop timer warns" \
  "timer:automation-health-backstop.timer:no-next" "$OUT"

# 42. Backstop: the last backstop fire failing warns.
make_fixture backstop-failed "$SATURDAY"
STUB_BACKSTOP_RESULT="exit-code" make_stubs "$FIXTURE/bin"
seed_baseline
fs_seed_healthy
AH_NOW="$SATURDAY 11:00"
run_check backstop-failed
assert_finding "a failed backstop result warns" \
  "backstop:failed-result" "$OUT"

# Summary
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
rm -rf "$FIXTURE_ROOT"
((FAIL == 0))
