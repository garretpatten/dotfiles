#!/usr/bin/env bash
# Automation Health checker — the deterministic watchdog for the scheduled
# OpenCode automations and the home server. Runs every check itself, writes
# its findings to last-report.json, and exits 10 only when something is
# notify-worthy; the model is involved only to send the alert email (see
# skills/automation-health). Called by run-automation-health.sh; the modes
# and file formats are documented in ../README.md (Automation Health).
#
# Modes:
#   --guard            mark the day started (exit 2 if already completed)
#   --check            run every check; exit 10 when notify-worthy
#   --mark-sent        record notified findings, close the day (after send)
#   --fallback         last-fire fallback: write PENDING-ALERT.txt, journal,
#                      close the day (optional --message for a crash report)
#   --print-email      print SUBJECT/BODY/HTML from last-report.json
#   --dry-run          with --check/--print-email: never write any state
#   --force-alert-test canned finding in an isolated state root
#
# Overrides for tests: AUTOMATION_HEALTH_STATE_ROOT (state directory),
# AUTOMATION_HEALTH_NOW ("YYYY-MM-DD HH:MM[:SS]"),
# AUTOMATION_HEALTH_BACKUP_DIR (backup-manager checkout),
# AUTOMATION_HEALTH_FILES_SYNC_STATE (files-sync state directory),
# AUTOMATION_HEALTH_NOTES_DIR (Obsidian vault root, default ~/Notes).
set -u -o pipefail

ET_TZ="America/New_York"
GRACE_MINUTES=30
HUNG_RUN_SECONDS=$((90 * 60))
LOG_SIZE_LIMIT=$((50 * 1024 * 1024))
REMINDER_AFTER_SECONDS=$((3 * 86400))
# Wait between `opencode mcp list` attempts when the output carries no
# status lines; the tests run with 0 to keep cases fast.
MCP_RETRY_SECONDS="${MCP_RETRY_SECONDS:-5}"

MODE=""
DRY_RUN=0
FORCE_TEST=0
FALLBACK_MESSAGE=""

usage() {
  sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --guard | --check | --mark-sent | --fallback | --print-email)
      MODE="$1"
      ;;
    --dry-run) DRY_RUN=1 ;;
    --force-alert-test) FORCE_TEST=1 ;;
    --message)
      shift
      FALLBACK_MESSAGE="${1:-}"
      ;;
    -h | --help) usage ;;
    *)
      printf 'unknown option: %s\n' "$1" >&2
      usage
      ;;
  esac
  shift
done
[[ -n "$MODE" ]] || usage

# The monthly test runner (run-automation-health-test.sh) exports
# AUTOMATION_HEALTH_TEST=1: every invocation — guard, check, print-email,
# mark-sent — then works against the isolated test state root.
[[ "${AUTOMATION_HEALTH_TEST:-}" == "1" ]] && FORCE_TEST=1

# ---------------------------------------------------------------------------
# Paths and time
# ---------------------------------------------------------------------------

et() { TZ="$ET_TZ" date "$@"; }

if [[ -n "${AUTOMATION_HEALTH_NOW:-}" ]]; then
  NOW_STR="$AUTOMATION_HEALTH_NOW"
else
  NOW_STR="$(et '+%F %T')"
fi
NOW_EPOCH="$(et -d "$NOW_STR" +%s)" || exit 1
TODAY="$(et -d "$NOW_STR" '+%F')" || exit 1

STATE_ROOT="${AUTOMATION_HEALTH_STATE_ROOT:-$HOME/.local/state/automation-health}"
if [[ "$FORCE_TEST" == 1 ]]; then
  STATE_ROOT="$STATE_ROOT/test"
fi
mkdir -p "$STATE_ROOT"
RUN_STATE="$STATE_ROOT/run-state.json"
ALERTS="$STATE_ROOT/alerts.json"
REPORT="$STATE_ROOT/last-report.json"
PENDING="$STATE_ROOT/PENDING-ALERT.txt"
CONFIG="$STATE_ROOT/config.json"

DOTFILES_DIR="$(cat "$HOME/.dotfiles_path" 2>/dev/null || true)"
[[ -n "$DOTFILES_DIR" ]] || DOTFILES_DIR="$HOME/Projects/dotfiles"
SPEC_FILE="$DOTFILES_DIR/config/opencode/scripts/provision-automations.sh"
BACKUP_DIR="${AUTOMATION_HEALTH_BACKUP_DIR:-$HOME/Projects/backup-manager}"
FILES_SYNC_STATE="${AUTOMATION_HEALTH_FILES_SYNC_STATE:-$HOME/.local/state/files-sync}"

# System-source overrides keep the fixture tests deterministic.
APT_CHECK="${AUTOMATION_HEALTH_APT_CHECK:-/usr/lib/update-notifier/apt-check}"
RUN_DIR="${AUTOMATION_HEALTH_RUN_DIR:-/run}"
PROC_DIR="${AUTOMATION_HEALTH_PROC_DIR:-/proc}"

command -v jq >/dev/null 2>&1 || {
  printf 'jq is required\n' >&2
  exit 1
}

WORK="$(mktemp -d "${TMPDIR:-/tmp}/automation-health.XXXXXX")"
FINDINGS="$WORK/findings.jsonl"
AUTOMATIONS="$WORK/automations.jsonl"
TIMERS_DATA="$WORK/timers.jsonl"
MCP_DATA="$WORK/mcp.jsonl"
SYSTEM_DATA="$WORK/system.jsonl"
BACKUPS_DATA="$WORK/backups.json"
FILES_SYNC_DATA="$WORK/files-sync.json"
CHECKS=0
trap 'rm -rf "$WORK"' EXIT

log() { printf '[%s] %s\n' "$(et '+%F %T %z')" "$*" >>"$STATE_ROOT/run.log"; }

# ---------------------------------------------------------------------------
# Config (optional; defaults apply when the file is absent)
# ---------------------------------------------------------------------------

cfg() { # key default
  if [[ -s "$CONFIG" ]]; then
    local v
    # has() rather than "// empty": a false value must survive.
    v="$(jq -r --arg k "$1" 'if has($k) then (.[$k] | tostring) else "" end' \
      "$CONFIG" 2>/dev/null)"
    if [[ -n "$v" && "$v" != "null" ]]; then
      printf '%s' "$v"
      return
    fi
  fi
  printf '%s' "$2"
}
cfg_list() { # key -> newline-separated array items (empty when absent)
  if [[ -s "$CONFIG" ]]; then
    jq -r --arg k "$1" '.[$k] // [] | .[]' "$CONFIG" 2>/dev/null || true
  fi
}
WEEKLY_ALL_CLEAR="$(cfg weekly_all_clear true)"
THRESH_DISK_WARN="$(cfg disk_warn_pct 80)"
THRESH_DISK_CRIT="$(cfg disk_crit_pct 90)"
THRESH_DISK_MIN_FREE_GIB="$(cfg disk_min_free_gib 5)"
THRESH_INODE_WARN="$(cfg inode_warn_pct 90)"
THRESH_INODE_CRIT="$(cfg inode_crit_pct 97)"
THRESH_MEM_WARN="$(cfg mem_warn_pct 15)"
THRESH_MEM_CRIT="$(cfg mem_crit_pct 7)"
THRESH_SWAP_WARN="$(cfg swap_warn_pct 50)"
THRESH_SWAP_CRIT="$(cfg swap_crit_pct 80)"

# ---------------------------------------------------------------------------
# Finding and record helpers
# ---------------------------------------------------------------------------

add_finding() { # id severity title detail hint
  jq -cn --arg id "$1" --arg sev "$2" --arg title "$3" \
    --arg detail "$4" --arg hint "$5" \
    '{id: $id, severity: $sev, title: $title, detail: $detail, hint: $hint}' \
    >>"$FINDINGS"
}

sysfact() { # key value
  jq -cn --arg k "$1" --arg v "$2" '{($k): $v}' >>"$SYSTEM_DATA"
}

check_ran() { CHECKS=$((CHECKS + 1)); }

# Run a check function; a check that itself errors becomes a "could not run"
# warning, never a pass and never a stop for the other checks.
run_check() { # name function
  local name="$1" fn="$2"
  check_ran
  if ! "$fn"; then
    add_finding "check:$name:could-not-run" warning \
      "$name check could not run" \
      "The check itself failed; the rest of the audit still ran, but this area is unverified this run." \
      "Investigate manually; the underlying error is in the checker's log."
    log "check $name failed"
  fi
}

# ---------------------------------------------------------------------------
# Cron handling
# ---------------------------------------------------------------------------

# Print the values a cron field matches, as a space-separated list.
# Supports "*", lists, ranges "a-b", and steps "a/b", "*/b", "a-b/b".
cron_field_values() { # field max
  local field="$1" max="$2" part a b step v out=""
  if [[ "$field" == "*" ]]; then
    seq 0 "$max" | tr '\n' ' '
    return
  fi
  IFS=',' read -ra parts <<<"$field"
  for part in "${parts[@]}"; do
    step=1
    if [[ "$part" == *"*/"* ]]; then
      step="${part#*/}"
      for ((v = 0; v <= max; v += step)); do out+=" $v"; done
    elif [[ "$part" == */* && "$part" != -*/* && "$part" != *-*/ ]]; then
      a="${part%%/*}"
      step="${part#*/}"
      for ((v = a; v <= max; v += step)); do out+=" $v"; done
    elif [[ "$part" == *-* ]]; then
      a="${part%%-*}"
      b="${part#*-}"
      if [[ "$b" == */* ]]; then
        step="${b#*/}"
        b="${b%%/*}"
      fi
      for ((v = a; v <= b; v += step)); do out+=" $v"; done
    else
      out+=" $part"
    fi
  done
  printf '%s\n' "${out# }"
}

cron_field_matches() { # field value
  local list v
  list="$(cron_field_values "$1" 300)"
  for v in $list; do
    [[ "$v" == "$2" ]] && return 0
  done
  return 1
}

cron_field_matches_dow() { # field dval (0=Sunday..6)
  local list v
  list="$(cron_field_values "$1" 7)"
  for v in $list; do
    [[ "$v" == "$2" ]] && return 0
    [[ "$v" == "7" && "$2" == "0" ]] && return 0
  done
  return 1
}

# Last matching hour:minute of a cron entry on a given ET date; empty when
# the day has no matching fire (weekday-only, monthly, and so on).
cron_last_fire_on_day() { # cron date
  local cron="$1" day="$2" mi h dom mon dow
  read -r mi h dom mon dow <<<"$cron"
  local mins hours hh mm dnum mnum wnum
  dnum="$(et -d "$day" '+%-d')"
  mnum="$(et -d "$day" '+%-m')"
  wnum="$(($(et -d "$day" '+%u') % 7))" # Mon..Sun -> 1..6,0
  read -ra mins <<<"$(cron_field_values "$mi" 59)"
  read -ra hours <<<"$(cron_field_values "$h" 23)"
  for hh in $(printf '%s\n' "${hours[@]}" | sort -rn); do
    for mm in $(printf '%s\n' "${mins[@]}" | sort -rn); do
      if cron_field_matches "$dom" "$dnum" && cron_field_matches "$mon" "$mnum" &&
        cron_field_matches_dow "$dow" "$wnum"; then
        printf '%02d:%02d\n' "$hh" "$mm"
        return
      fi
    done
  done
  return 1
}

# The most recent ET date whose *last* scheduled fire plus the grace period
# is already in the past. Walks back far enough for monthly schedules.
expected_day_for() { # cron -> date
  local cron="$1" i d t fire_epoch
  for ((i = 0; i <= 40; i++)); do
    d="$(et -d "$TODAY -$i days" '+%F')"
    t="$(cron_last_fire_on_day "$cron" "$d")" || continue
    # The grace is added in bash arithmetic, not inside the date string:
    # some date builds reject "YYYY-MM-DD HH:MM +30 minutes" outright,
    # which silently turned the grace off and judged evening jobs
    # against a day whose fires had not happened yet.
    fire_epoch="$(et -d "$d $t" +%s)"
    if ((fire_epoch + GRACE_MINUTES * 60 <= NOW_EPOCH)); then
      printf '%s\n' "$d"
      return
    fi
  done
  return 1
}

# Like expected_day_for but starting the walk yesterday, for the watchdog
# judging itself: today's own run is in progress, not missing.
previous_expected_day_for() { # cron -> date
  local cron="$1" i d t fire_epoch
  for ((i = 1; i <= 40; i++)); do
    d="$(et -d "$TODAY -$i days" '+%F')"
    t="$(cron_last_fire_on_day "$cron" "$d")" || continue
    fire_epoch="$(et -d "$d $t" +%s)"
    if ((fire_epoch + GRACE_MINUTES * 60 <= NOW_EPOCH)); then
      printf '%s\n' "$d"
      return
    fi
  done
  return 1
}

# ---------------------------------------------------------------------------
# Automation spec
# ---------------------------------------------------------------------------

# Read the spec array from provision-automations.sh; one "name|cron|tz|runner"
# line per automation. The schedule lives there so new automations are
# watched automatically.
read_spec() {
  sed -n '/^spec=(/,/^)/p' "$SPEC_FILE" 2>/dev/null |
    grep -E '^[[:space:]]*"[^"]+\|[^"]+\|[^"]+\|[^"]+"[[:space:]]*$' |
    sed -E 's/^[[:space:]]*"//; s/"[[:space:]]*$//'
}

automation_slug() { # name -> state-dir-style slug
  printf '%s\n' "${1// /-}" | tr '[:upper:]' '[:lower:]'
}

first_seen_of() { # name -> date (records today when new)
  local name="$1" seen
  if [[ "$DRY_RUN" == 1 ]]; then
    # A dry run never records, so an unseen automation is treated as
    # first-seen today: the same judgment the real first run would make.
    jq -r --arg n "$name" '.firstSeen[$n] // ""' "$ALERTS" 2>/dev/null
    return
  fi
  seen="$(jq -r --arg n "$name" '.firstSeen[$n] // ""' "$ALERTS" 2>/dev/null)"
  if [[ -z "$seen" ]]; then
    seen="$TODAY"
    local tmp="$ALERTS.tmp"
    jq --arg n "$name" --arg d "$TODAY" '.firstSeen[$n] = $d' "$ALERTS" \
      >"$tmp" 2>/dev/null && mv "$tmp" "$ALERTS"
  fi
  printf '%s\n' "$seen"
}

# ---------------------------------------------------------------------------
# Per-automation checks
# ---------------------------------------------------------------------------

# The runner's last "run finished (status N)" line for an ET date; echoes
# the status number, or nothing when the day has no such line.
log_finished_status() { # expected-date state-dir
  local line status
  line="$(grep -E "^\[$1 [0-9:]{8} [+-][0-9]{4}\] .* run finished \(status [0-9]+\)" \
    "$2/run.log" 2>/dev/null | tail -1 || true)"
  [[ -z "$line" ]] && return 0
  status="${line##*status }"
  status="${status%)*}"
  printf '%s\n' "$status"
}

check_automation() { # name cron tz runner
  local name="$1" cron="$2" tz="$3" runner="$4"
  local slug runner_path sd state_file expected
  slug="$(automation_slug "$name")"
  runner_path="$DOTFILES_DIR/config/opencode/scripts/$runner"

  local rec
  rec="$(jq -cn --arg name "$name" --arg cron "$cron" --arg tz "$tz" \
    --arg runner "$runner" \
    '{name: $name, cron: $cron, tz: $tz, runner: $runner,
      expectedDay: null, stateDate: null, stateStatus: null,
      verdict: "unknown", detail: ""}')"

  # Every runner declares its state directory the same way.
  if [[ ! -f "$runner_path" ]]; then
    add_finding "automation:$slug:runner-missing" critical \
      "$name: runner script missing" \
      "The spec in provision-automations.sh names $runner, but it does not exist in the dotfiles checkout." \
      "git pull $DOTFILES_DIR, then run provision-automations.sh"
    jq -c '.verdict = "runner-missing"' <<<"$rec" >>"$AUTOMATIONS"
    return
  fi
  local sd_line
  sd_line="$(grep -m1 -E '^state_dir=' "$runner_path" 2>/dev/null || true)"
  if [[ -z "$sd_line" ]]; then
    add_finding "automation:$slug:no-state-dir" warning \
      "$name: runner has no state_dir" \
      "$runner does not declare a state_dir line, so its state file cannot be located." \
      "Add state_dir=\"\$HOME/.local/state/<name>\" to the runner, following the other runners."
    jq -c '.verdict = "no-state-dir"' <<<"$rec" >>"$AUTOMATIONS"
    return
  fi
  sd="${sd_line#state_dir=}"
  sd="${sd%\"}"
  sd="${sd#\"}"
  sd="${sd//\$HOME/$HOME}"
  state_file="$sd/run-state.json"

  expected="$(expected_day_for "$cron" || true)"
  # The watchdog judges itself on its previous expected day: today's own
  # run is in progress while this check executes.
  if [[ "$slug" == "automation-health" && "$expected" == "$TODAY" ]]; then
    expected="$(previous_expected_day_for "$cron" || true)"
  fi
  if [[ -z "$expected" ]]; then
    add_finding "automation:$slug:no-expected-day" warning \
      "$name: no expected run day found" \
      "No scheduled fire for cron $cron fell within the last 40 days; the schedule may be wrong." \
      "Check the cron expression in provision-automations.sh."
    jq -c '.verdict = "no-expected-day"' <<<"$rec" >>"$AUTOMATIONS"
    return
  fi

  # First-seen baseline: never judge a day before the watchdog first saw
  # the automation. On a dry run nothing is recorded, so an unseen
  # automation is also left unjudged.
  local first_seen
  first_seen="$(first_seen_of "$name")"
  if [[ -z "$first_seen" ]] || [[ -n "$first_seen" && "$expected" < "$first_seen" ]]; then
    jq -c --arg e "$expected" \
      '.expectedDay = $e
      | .verdict = "baseline"
      | .detail = "provisioned after the expected day; no judgment yet"' \
      <<<"$rec" >>"$AUTOMATIONS"
    return
  fi

  rec="$(jq -c --arg e "$expected" '.expectedDay = $e' <<<"$rec")"
  local verdict="ok" detail=""
  local st_date="" st_status="" st_lasterror="" shape="unknown"

  if [[ ! -f "$state_file" ]]; then
    # No state file at all is a missed run, not an unknown shape; the
    # first-seen baseline above keeps a brand-new automation quiet.
    shape="missing"
  elif state_json="$(jq -c . "$state_file" 2>/dev/null)"; then
    if jq -e 'has("date") and
      (.status == "completed" or .status == "failed" or .status == "started")' \
      <<<"$state_json" >/dev/null; then
      # The canonical contract every automation writes (README,
      # Machine-local state). Per-automation extras (weekStart, outcome,
      # lastDigestCompletedAt, notes) ride along without changing the
      # verdict: date is the judged day, status carries it.
      shape="canonical"
      st_date="$(jq -r '.date' <<<"$state_json")"
      st_status="$(jq -r '.status' <<<"$state_json")"
    fi
    st_lasterror="$(jq -r '.lastError // ""' <<<"$state_json")"
  else
    state_json=""
  fi

  case "$shape" in
    missing)
      verdict="missed"
      detail="no run-state file at $state_file after the expected day"
      ;;
    unknown)
      verdict="unrecognized"
      detail="the run-state file is unreadable or not the canonical {date, status} shape; the watchdog cannot verify this automation"
      add_finding "automation:$slug:state-shape" warning \
        "$name: unrecognized run-state shape" \
        "The state file $state_file is missing, unreadable, or not the canonical shape ({\"date\", \"status\": \"started\" | \"completed\" | \"failed\", ...}). A new or drifted automation must never end up silently unwatched." \
        "Check the file by hand and bring the automation back to the canonical contract documented in the dotfiles README."
      ;;
    *)
      if [[ -z "$st_date" ]]; then
        verdict="missed"
        detail="state file has no usable date"
      elif [[ "$st_date" < "$expected" ]]; then
        verdict="missed"
        detail="state shows $st_date; expected a completed run for $expected"
      elif [[ "$st_status" == "started" && "$st_date" != "$expected" ]]; then
        # The state file has already moved on to a newer day — for the
        # watchdog's own run, its guard overwrites the file moments before
        # this check — so it cannot attest the expected day. Judge that day
        # from run.log instead: the runner always logs a "run finished"
        # line, even when the fallback had to close the day.
        local fb_status
        fb_status="$(log_finished_status "$expected" "$sd")"
        if [[ -z "$fb_status" ]]; then
          verdict="missed"
          detail="run.log has no \"run finished\" line for $expected"
        elif [[ "$fb_status" != "0" ]]; then
          verdict="failed"
          detail="run.log shows run finished (status $fb_status) for $expected"
        else
          verdict="ok"
          detail="completed for $expected (per run.log)"
        fi
      elif [[ "$st_status" == "started" ]]; then
        verdict="unfinished"
        detail="state shows the day as started but never finished"
        [[ -n "$st_lasterror" ]] && detail+="; lastError: $st_lasterror"
      elif [[ "$st_status" == "failed" ]]; then
        # A failed status records the day's final attempt failing; a
        # later fire either fixed the day or nothing ran since.
        verdict="failed"
        detail="state shows the day's final attempt failed"
        [[ -n "$st_lasterror" ]] && detail+="; lastError: $st_lasterror"
      elif [[ -n "$st_lasterror" ]]; then
        verdict="failed"
        detail="closed the day after its final attempt failed; lastError: $st_lasterror"
      else
        verdict="ok"
        detail="completed for $expected"
      fi
      ;;
  esac

  case "$verdict" in
    missed | unfinished | failed)
      add_finding "automation:$slug:$expected" critical \
        "$name: no clean completed run for $expected" \
        "$detail" \
        "tail $sd/run.log"
      ;;
    ok)
      # The log cross-check only refines a run the state already calls done.
      local finished_status degraded
      finished_status="$(log_finished_status "$expected" "$sd")"
      if [[ -n "$finished_status" && "$finished_status" != "0" ]]; then
        verdict="failed"
        detail="$detail; last log line: run finished (status $finished_status)"
        add_finding "automation:$slug:$expected" critical \
          "$name: run for $expected exited with status $finished_status" \
          "$detail" \
          "tail $sd/run.log"
      else
        degraded="$(grep -iE "needs re-authorization|invalid_client|no GH_TOKEN|phone push failed|unavailable" \
          "$sd/run.log" 2>/dev/null | grep -F "[$expected" | tail -1 || true)"
        if [[ -n "$degraded" ]]; then
          verdict="degraded"
          detail="$detail; ran but a section was missing: ${degraded#*] }"
          add_finding "automation:$slug:$expected" warning \
            "$name: degraded run for $expected" \
            "$detail" \
            "tail $sd/run.log"
        fi
      fi
      ;;
  esac

  # Hung run: a "run starting" line with no "run finished" after it, older
  # than the hang threshold, while the runner's lock is still held.
  local last_start start_line_no start_ts start_epoch
  last_start="$(grep -n "run starting" "$sd/run.log" 2>/dev/null | tail -1 || true)"
  if [[ -n "$last_start" ]]; then
    start_line_no="${last_start%%:*}"
    start_ts="${last_start#*:}"
    if ! tail -n +"$start_line_no" "$sd/run.log" 2>/dev/null | grep -q "run finished"; then
      start_epoch="$(et -d "${start_ts:1:19} ${start_ts:21:5}" +%s 2>/dev/null || echo 0)"
      if [[ -e "$sd/run.lock" ]] && ! flock -n 3<"$sd/run.lock" 2>/dev/null; then
        if ((start_epoch > 0 && NOW_EPOCH - start_epoch > HUNG_RUN_SECONDS)); then
          add_finding "automation:$slug:hung" critical \
            "$name: run appears hung" \
            "A run logged its start at ${start_ts:1:19} and never logged a finish while the run.lock is still held." \
            "Inspect the stuck process and the log: tail $sd/run.log"
          verdict="hung"
          detail="started ${start_ts:1:19}, never finished, lock still held"
        fi
      fi
    fi
  fi

  # Runners append forever; nothing rotates the logs.
  local log_size
  log_size="$(stat -c %s "$sd/run.log" 2>/dev/null || echo 0)"
  if ((log_size > LOG_SIZE_LIMIT)); then
    add_finding "automation:$slug:log-size" warning \
      "$name: run.log is over 50 MB" \
      "The runner appends with tee -a and nothing rotates the file; it is now $((log_size / 1048576)) MB." \
      "Rotate or truncate $sd/run.log, and consider adding rotation."
  fi

  jq -c --arg v "$verdict" --arg d "$detail" \
    --arg sd "$st_date" --arg ss "$st_status" \
    '.verdict = $v | .detail = $d | .stateDate = $sd | .stateStatus = $ss' \
    <<<"$rec" >>"$AUTOMATIONS"
}

check_automations() {
  local spec_line name cron tz runner
  while IFS= read -r spec_line; do
    [[ -n "$spec_line" ]] || continue
    IFS='|' read -r name cron tz runner <<<"$spec_line"
    if grep -qxF "$name" <(cfg_list ignore_automations); then
      continue
    fi
    check_automation "$name" "$cron" "$tz" "$runner"
  done < <(read_spec)
  [[ -s "$AUTOMATIONS" ]]
}

# The service database must still contain every spec entry, unchanged.
check_automation_list() {
  local raw entries
  if ! raw="$(opencode api experimental.automation.list \
    --param "directory=$DOTFILES_DIR" 2>/dev/null)"; then
    add_finding "automation-list:unreachable" warning \
      "Automation list could not be read" \
      "opencode api experimental.automation.list failed, so the service database cannot be compared with the spec." \
      "Check that opencode.service is running, then re-run provision-automations.sh."
    return 0
  fi
  entries="$(jq -c '.data // .' <<<"$raw" 2>/dev/null)" || entries=""
  if [[ -z "$entries" || "$entries" == "null" ]]; then
    add_finding "automation-list:unparseable" warning \
      "Automation list could not be parsed" \
      "The automation list response did not parse as JSON; the parser is lenient rather than guessing." \
      "Inspect the output of: opencode api experimental.automation.list"
    return 0
  fi
  local spec_line name cron tz runner slug match
  while IFS= read -r spec_line; do
    [[ -n "$spec_line" ]] || continue
    IFS='|' read -r name cron tz runner <<<"$spec_line"
    slug="$(automation_slug "$name")"
    match="$(jq -c --arg name "$name" '[.[] | select(.name == $name)][0] // empty' \
      <<<"$entries")"
    if [[ -z "$match" ]]; then
      add_finding "automation-list:missing:$slug" critical \
        "$name: automation missing from the service" \
        "The spec defines $name but the OpenCode service database has no such automation; the schedule was lost or reset." \
        "Run $DOTFILES_DIR/config/opencode/scripts/provision-automations.sh"
      continue
    fi
    if ! jq -e --arg cron "$cron" --arg tz "$tz" --arg runner "$runner" \
      '.trigger.cron == $cron and .trigger.tz == $tz
        and (.action.command | contains($runner))' <<<"$match" >/dev/null; then
      add_finding "automation-list:drift:$slug" warning \
        "$name: automation drifted from the spec" \
        "The service entry for $name no longer matches cron $cron / tz $tz / runner $runner." \
        "Run $DOTFILES_DIR/config/opencode/scripts/provision-automations.sh to restore it."
    fi
  done < <(read_spec)
  return 0
}

# The MCP servers the automations depend on; gmail is the only email path.
check_mcp() {
  local out line server connected attempt
  # A cold service (restart, or the idle eviction before this session's
  # first automation) re-establishes MCP connections over roughly a second
  # and `opencode mcp list` can return an empty table inside that window
  # (seen 2026-12-13 13:00 ET: exit 0, no server lines, so every server
  # read as "unknown" and the alert cried wolf). Retry briefly before
  # declaring anything.
  for attempt in 1 2 3; do
    out="$(opencode mcp list 2>/dev/null)" || out=""
    if grep -q "connected" <<<"$out"; then
      break
    fi
    ((attempt < 3)) && sleep "$MCP_RETRY_SECONDS"
  done
  if [[ -z "$out" ]]; then
    add_finding "mcp:unreachable" warning \
      "MCP status could not be read" \
      "opencode mcp list failed on every attempt; the MCP connections are unverified this run." \
      "Check that opencode.service is running."
    return 0
  fi
  for server in calendar tasks github gmail; do
    line="$(grep -E "^[^ ]+[[:space:]]+${server}[[:space:]]" <<<"$out" | head -1 || true)"
    if [[ -z "$line" ]]; then
      connected="unknown"
    elif grep -q "connected" <<<"$line"; then
      connected="yes"
    else
      connected="no"
    fi
    jq -cn --arg s "$server" --arg c "$connected" '{server: $s, connected: $c}' \
      >>"$MCP_DATA"
    if [[ "$connected" != "yes" ]]; then
      if [[ "$server" == "gmail" ]]; then
        add_finding "mcp:gmail:down" critical \
          "Gmail MCP server is not connected" \
          "The machine-local Gmail server is the only way the automations (and this alert) can send email." \
          "Check opencode mcp list, then re-run the /mcps sign-in for gmail."
      else
        add_finding "mcp:$server:down" warning \
          "$server MCP server is not connected" \
          "Automations that use it will run degraded or fail." \
          "Check opencode mcp list, then re-run the /mcps sign-in for $server."
      fi
    fi
  done
  if ! grep -q "connected" <<<"$out"; then
    # Keep the raw output so the next investigation starts with evidence.
    printf '%s\n' "$out" >"$STATE_ROOT/mcp-raw.txt"
    add_finding "mcp:unparseable" warning \
      "MCP status could not be parsed" \
      "opencode mcp list produced no recognizable lines on 3 attempts; the parser is lenient rather than guessing." \
      "Inspect the saved output: $STATE_ROOT/mcp-raw.txt"
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Service and system checks
# ---------------------------------------------------------------------------

CRITICAL_UNITS="opencode.service tailscaled.service docker.service cron.service reboot-window.timer reboot-window.service"

check_service() {
  local state restarts daemon_pids daemon
  state="$(systemctl --user is-active opencode.service 2>/dev/null)" || true
  daemon="absent"
  if [[ "$state" == "active" ]]; then
    daemon="supervised"
  else
    # The unit can be inactive while the daemon still runs: an OpenCode
    # launch, update, or `opencode service start` replaces the
    # systemd-tracked daemon with one forked into the background, so the
    # unit shows inactive while every automation keeps firing. pgrep
    # decides which of the two inactive states this is.
    daemon_pids="$(pgrep -f -- 'opencode serve --service' 2>/dev/null || true)"
    if [[ -n "$daemon_pids" ]]; then
      daemon="running-detached"
    fi
  fi
  sysfact serviceState "$state"
  sysfact serviceDaemon "$daemon"
  if [[ "$daemon" == "supervised" ]]; then
    :
  elif [[ "$daemon" == "running-detached" ]]; then
    add_finding "service:opencode:detached" warning \
      "opencode.service is $state but the daemon is running" \
      "The OpenCode daemon (pgrep: $daemon_pids) runs outside systemd: automations still fire, but the daemon has no Restart=on-failure crash protection and no boot supervision until reconciled. OpenCode launches, updates, and opencode service start leave it detached like this." \
      "Reconcile: opencode service stop && systemctl --user start opencode.service"
  else
    add_finding "service:opencode:inactive" critical \
      "opencode.service is $state and no daemon is running" \
      "Every scheduled automation runs inside this service; with no daemon, nothing fires. The watchdog is inside it too, so only the independent backstop timer would notice." \
      "Start it with: systemctl --user start opencode.service"
  fi
  restarts="$(systemctl --user show opencode.service -p NRestarts --value 2>/dev/null)" ||
    restarts=""
  sysfact serviceRestarts "${restarts:-unknown}"
  case "$restarts" in
    '' | *[!0-9]*)
      add_finding "service:opencode:restarts-unknown" warning \
        "opencode.service restart count unreadable" \
        "systemctl --user show -p NRestarts did not return a number." \
        "Check the unit state: systemctl --user status opencode.service"
      ;;
    0) ;;
    1 | 2)
      add_finding "service:opencode:restarts" warning \
        "opencode.service has restarted $restarts time(s)" \
        "Restart=on-failure means a crash loop can still look active; three or more restarts is critical." \
        "journalctl --user -u opencode.service -n 50"
      ;;
    *)
      add_finding "service:opencode:restarts-critical" critical \
        "opencode.service has restarted $restarts times" \
        "A crash loop looks like an active service under Restart=on-failure." \
        "journalctl --user -u opencode.service -n 50"
      ;;
  esac
  return 0
}

check_failed_units() {
  local scope units unit critical_line="" other_lines="" n=0
  for scope in "" "--user"; do
    units="$(systemctl $scope --failed --no-legend --plain 2>/dev/null |
      awk '$3 == "failed" {print $1}')" || units=""
    while IFS= read -r unit; do
      [[ -n "$unit" ]] || continue
      n=$((n + 1))
      if grep -qxF "$unit" <(cfg_list ignore_units); then
        continue
      fi
      if grep -qw "$unit" <<<"$CRITICAL_UNITS"; then
        critical_line+="$unit "
      else
        other_lines+="$unit "
      fi
    done <<<"$units"
  done
  sysfact failedUnits "$n"
  if [[ -n "$critical_line" ]]; then
    add_finding "system:failed-units:critical" critical \
      "Critical unit(s) failed: $critical_line" \
      "A core unit (opencode, Tailscale, Docker, cron, or the reboot-window timer) is in a failed state." \
      "systemctl --failed; systemctl --user --failed"
  fi
  if [[ -n "$other_lines" ]]; then
    add_finding "system:failed-units" warning \
      "Failed unit(s): $other_lines" \
      "systemd reports these units in a failed state." \
      "systemctl --failed; systemctl --user --failed"
  fi
  return 0
}

# Disk on /, /home, and every other real mounted filesystem; the external
# backup drive counts only while mounted.
REAL_FS_EXCLUDE="^(tmpfs|devtmpfs|efivarfs|overlay|squashfs|iso9660|vfat|fusectl|fuse.*|cgroup.*)$"

df_rows() { # mode: -k|-i  -> TSV fs type total used avail mount (dedup by mount)
  local mode="$1" out
  out="$(df -PT "$mode" 2>/dev/null)" || return 1
  awk -v mode="$mode" 'NR > 1 && !seen[$NF]++ {print}' <<<"$out" |
    awk '{
        fs=$1; type=$2; total=$3; used=$4; avail=$5;
        $1=""; $2=""; $3=""; $4=""; $5=""; $6="";
        sub(/^ +/, "");
        print fs "\t" type "\t" total "\t" used "\t" avail "\t" $0;
      }'
}

collect_mounts() { # mode: disk|inodes -> JSONL per mount
  local mode="$1" flag="-k"
  if [[ "$mode" == "inodes" ]]; then
    flag="-i"
  fi
  local type total used avail mount pct extra_mounts
  extra_mounts="$(cfg_list extra_mounts)"
  while IFS=$'\t' read -r _fs type total used avail mount; do
    [[ -n "$mount" ]] || continue
    if [[ "$type" =~ $REAL_FS_EXCLUDE ]]; then
      grep -qxF "$mount" <<<"$extra_mounts" || continue
    fi
    used=${used:-0}
    avail=${avail:-0}
    if ((used + avail <= 0)); then
      continue
    fi
    pct=$((used * 100 / (used + avail)))
    if [[ "$mode" == "disk" ]]; then
      jq -cn --arg m "$mount" --arg t "$type" --argjson p "$pct" \
        --argjson free "$((avail / 1048576))" \
        --argjson total "$((total / 1048576))" \
        '{mount: $m, type: $t, usedPct: $p, freeGiB: $free, totalGiB: $total}'
    else
      jq -cn --arg m "$mount" --arg t "$type" --argjson p "$pct" \
        '{mount: $m, type: $t, usedPct: $p}'
    fi
  done < <(df_rows "$flag")
}

check_disk() {
  local json pct free mount total
  json="$(collect_mounts disk)" || return 1
  while IFS= read -r json; do
    [[ -n "$json" ]] || continue
    mount="$(jq -r '.mount' <<<"$json")"
    pct="$(jq -r '.usedPct' <<<"$json")"
    free="$(jq -r '.freeGiB' <<<"$json")"
    total="$(jq -r '.totalGiB' <<<"$json")"
    jq -c . <<<"$json" >>"$WORK/disk.jsonl"
    # The 5 GiB floor only applies to real data volumes; a 2 GB /boot
    # partition would otherwise read as critical every single day.
    local floor_applies=1
    ((total < 8)) && floor_applies=0
    if { ((pct >= THRESH_DISK_CRIT)); } ||
      { ((floor_applies == 1)) && ((free < THRESH_DISK_MIN_FREE_GIB)); }; then
      add_finding "disk:$mount:critical" critical \
        "Disk $mount is $pct% full ($free GB free)" \
        "$mount crossed the $THRESH_DISK_CRIT%-full or $THRESH_DISK_MIN_FREE_GIB-free floor." \
        "du -xh --max-depth=2 / 2>/dev/null | sort -rh | head -20"
    elif ((pct >= THRESH_DISK_WARN)); then
      add_finding "disk:$mount:warning" warning \
        "Disk $mount is $pct% full ($free GB free)" \
        "$mount crossed the $THRESH_DISK_WARN% warning threshold." \
        "du -xh --max-depth=2 / 2>/dev/null | sort -rh | head -20"
    fi
  done <<<"$json"
  jq -sc '{disk: .}' "$WORK/disk.jsonl" 2>/dev/null >>"$SYSTEM_DATA" || true
  return 0
}

check_inodes() {
  local json pct mount
  json="$(collect_mounts inodes)" || return 1
  while IFS= read -r json; do
    [[ -n "$json" ]] || continue
    mount="$(jq -r '.mount' <<<"$json")"
    pct="$(jq -r '.usedPct' <<<"$json")"
    if ((pct >= THRESH_INODE_CRIT)); then
      add_finding "inodes:$mount:critical" critical \
        "Inodes on $mount are $pct% used" \
        "$mount crossed the $THRESH_INODE_CRIT% inode threshold; the disk can act full even with free space." \
        "df -i; du --inodes -x / | sort -n | tail"
    elif ((pct >= THRESH_INODE_WARN)); then
      add_finding "inodes:$mount:warning" warning \
        "Inodes on $mount are $pct% used" \
        "$mount crossed the $THRESH_INODE_WARN% inode warning threshold." \
        "df -i; du --inodes -x / | sort -n | tail"
    fi
  done <<<"$json"
  return 0
}

check_memory() {
  local total avail pct
  total="$(awk '/^MemTotal:/ {print $2}' "$PROC_DIR/meminfo" 2>/dev/null)" || return 1
  avail="$(awk '/^MemAvailable:/ {print $2}' "$PROC_DIR/meminfo" 2>/dev/null)" || return 1
  [[ -n "$total" && "$total" -gt 0 && -n "$avail" ]] || return 1
  pct=$((avail * 100 / total))
  sysfact memAvailPct "$pct"
  if ((pct < THRESH_MEM_CRIT)); then
    add_finding "memory:critical" critical \
      "Memory available is ${pct}% of total" \
      "MemAvailable fell under the $THRESH_MEM_CRIT% floor; the OOM log check covers brief spikes." \
      "free -h; ps aux --sort=-%mem | head"
  elif ((pct < THRESH_MEM_WARN)); then
    add_finding "memory:warning" warning \
      "Memory available is ${pct}% of total" \
      "MemAvailable fell under the $THRESH_MEM_WARN% floor." \
      "free -h; ps aux --sort=-%mem | head"
  fi
  return 0
}

check_swap() {
  local total free used pct
  total="$(awk '/^SwapTotal:/ {print $2}' "$PROC_DIR/meminfo" 2>/dev/null)" || return 1
  free="$(awk '/^SwapFree:/ {print $2}' "$PROC_DIR/meminfo" 2>/dev/null)" || return 1
  [[ -n "$total" && "$total" -gt 0 && -n "$free" ]] || return 0 # no swap
  used=$((total - free))
  pct=$((used * 100 / total))
  sysfact swapUsedPct "$pct"
  if ((pct > THRESH_SWAP_CRIT)); then
    add_finding "swap:critical" critical \
      "Swap is ${pct}% used" \
      "Swap use passed the $THRESH_SWAP_CRIT% line; the box is under sustained memory pressure." \
      "free -h; ps aux --sort=-%mem | head"
  elif ((pct > THRESH_SWAP_WARN)); then
    add_finding "swap:warning" warning \
      "Swap is ${pct}% used" \
      "Swap use passed the $THRESH_SWAP_WARN% line." \
      "free -h; ps aux --sort=-%mem | head"
  fi
  return 0
}

# The journal needs the adm or systemd-journal group; if it is missing, the
# log-based checks are reported as "not checked", never as healthy.
check_oom() {
  local count
  count="$(journalctl -k --since "24 hours ago" --no-pager 2>/dev/null |
    grep -icE "out of memory|oom-kill|killed process" || true)"
  if [[ -z "$count" ]]; then
    add_finding "oom:not-checked" warning \
      "Kernel journal unreadable; OOM check skipped" \
      "journalctl -k could not be read (the user is likely not in the adm or systemd-journal group), so out-of-memory kills are not checked." \
      "Add the user to the group: sudo usermod -aG systemd-journal $USER"
    return 0
  fi
  sysfact oomEvents24h "$count"
  if ((count >= 3)); then
    add_finding "oom:critical" critical \
      "$count out-of-memory events in the last 24 hours" \
      "The kernel killed processes repeatedly; something is exhausting memory." \
      "journalctl -k --since '24 hours ago' | grep -iE 'out of memory|killed process'"
  elif ((count >= 1)); then
    add_finding "oom:warning" warning \
      "$count out-of-memory event(s) in the last 24 hours" \
      "The kernel logged out-of-memory activity in the last day." \
      "journalctl -k --since '24 hours ago' | grep -iE 'out of memory|killed process'"
  fi
  return 0
}

# Pending security updates are judged by how many consecutive days the
# same set has stayed pending, not by whether the list is non-empty:
# unattended-upgrades should be landing security fixes nightly, so a set
# that persists across days means the update pipeline stalled.
check_security_updates() {
  local sec_count="" set_now="" set_old="" streak tmp n
  if [[ -x $APT_CHECK ]]; then
    sec_count="$("$APT_CHECK" 2>/dev/null | cut -d';' -f1)"
  fi
  set_now="$(apt list --upgradable 2>/dev/null | tail -n +2 | cut -d'/' -f1 | sort)" || set_now=""
  if [[ -z "$set_now" ]]; then
    if [[ -n "$sec_count" && "$sec_count" != "0" ]]; then
      add_finding "updates:list-unavailable" warning \
        "Upgradable package list unavailable" \
        "apt-check reports $sec_count pending security update(s), but apt list --upgradable returned nothing to compare." \
        "Run: apt list --upgradable 2>/dev/null | head"
    fi
    sysfact securityUpdatesPending 0
    return 0
  fi
  n="$(wc -l <<<"$set_now")"
  set_old="$(jq -r '.securityUpdates.set // [] | join("\n")' "$ALERTS" 2>/dev/null)" ||
    set_old=""
  streak="$(jq -r '.securityUpdates.streak // 0' "$ALERTS" 2>/dev/null)" || streak=0
  if [[ "$set_now" == "$set_old" ]]; then
    streak=$((streak + 1))
  else
    streak=1
  fi
  sysfact securityUpdatesPending "$n"
  sysfact securityUpdatesStreakDays "$streak"
  if [[ "$DRY_RUN" != 1 ]]; then
    tmp="$ALERTS.tmp"
    jq --argjson old "$(jq -c . "$ALERTS" 2>/dev/null || echo '{}')" \
      --argjson set "$(jq -Rn '[inputs]' <<<"$set_now")" \
      --argjson streak "$streak" \
      '$old * {securityUpdates: {set: $set, streak: $streak}}' >"$tmp" \
      2>/dev/null && mv "$tmp" "$ALERTS"
  fi
  if ((streak >= 7)); then
    add_finding "updates:critical" critical \
      "Security updates pending for $streak consecutive days ($n packages)" \
      "The same set of security updates has stayed pending for a week; the guarded reboot window has not cleared them." \
      "apt list --upgradable 2>/dev/null; sudo apt-get upgrade; then let the 04:30 reboot window run."
  elif ((streak >= 3)); then
    add_finding "updates:warning" warning \
      "Security updates pending for $streak consecutive days ($n packages)" \
      "The same set of security updates has now been pending for $streak daily checks." \
      "apt list --upgradable 2>/dev/null; sudo apt-get upgrade; then let the 04:30 reboot window run."
  fi
  return 0
}

check_reboot_required() {
  local pkgs hours days pkgs_txt=""
  if [[ ! -f $RUN_DIR/reboot-required ]]; then
    sysfact rebootPendingDays 0
    return 0
  fi
  hours=$(((NOW_EPOCH - $(stat -c %Y "$RUN_DIR/reboot-required" 2>/dev/null ||
    echo "$NOW_EPOCH")) / 3600))
  days=$((hours / 24))
  if [[ -f $RUN_DIR/reboot-required.pkgs ]]; then
    pkgs="$(tr '\n' ' ' <"$RUN_DIR/reboot-required.pkgs" 2>/dev/null)"
    pkgs_txt=" (packages: $pkgs)"
  fi
  sysfact rebootPendingDays "$days"
  # A file that appeared after the 04:30 reboot window is normally still
  # present at 11:00; only an old file means the next window failed to reboot.
  if ((hours > 96)); then
    add_finding "reboot:critical" critical \
      "Reboot pending for $days days$pkgs_txt" \
      "/run/reboot-required is over 4 days old; the guarded 04:30 reboot window has not cleared it." \
      "Check /run/reboot-required.pkgs and the reboot-window timer; reboot manually if protected jobs permit."
  elif ((hours > 36)); then
    add_finding "reboot:warning" warning \
      "Reboot pending for $days day(s)$pkgs_txt" \
      "/run/reboot-required is over 36 hours old; the next 04:30 reboot window may be deferred." \
      "Check the reboot-window timer and /run/reboot-required.pkgs."
  fi
  return 0
}

check_timers() {
  local t active last next scope
  for t in reboot-window.timer server-maintenance.timer apt-daily-upgrade.timer server-update.timer; do
    scope=""
    active="$(systemctl is-active "$t" 2>/dev/null)" || true
    last="$(systemctl show "$t" -p LastTriggerUSec --value 2>/dev/null)" || last=""
    next="$(systemctl show "$t" -p NextElapseUSecRealtime --value 2>/dev/null)" ||
      next=""
    jq -cn --arg n "$t" --arg a "${active:-unknown}" --arg l "${last:-}" \
      --arg x "${next:-}" \
      '{name: $n, scope: "system", active: $a, lastTrigger: $l, nextTrigger: $x}' \
      >>"$TIMERS_DATA"
    if [[ "$active" != "active" ]]; then
      add_finding "timer:$t:inactive" warning \
        "Timer $t is ${active:-missing}" \
        "A scheduled maintenance timer is missing or inactive." \
        "systemctl status $t; systemctl list-timers"
    elif [[ -z "$last" || "$last" == "n/a" ]] &&
      [[ -z "$next" || "$next" == "n/a" ]]; then
      add_finding "timer:$t:never-triggered" warning \
        "Timer $t has never triggered and shows no next trigger" \
        "The timer is active but has neither a last-trigger nor a scheduled next trigger; it may be wedged. A newly provisioned timer with a future next trigger is healthy and stays quiet until it first fires." \
        "systemctl status $t; systemctl list-timers"
    fi
  done
  # User timer: the daily projects sync is how fixes to these skills and
  # scripts reach the server.
  t="projects-sync.timer"
  active="$(systemctl --user is-active "$t" 2>/dev/null)" || true
  jq -cn --arg n "$t" --arg a "${active:-unknown}" \
    '{name: $n, scope: "user", active: $a, lastTrigger: ""}' >>"$TIMERS_DATA"
  if [[ "$active" != "active" ]]; then
    add_finding "timer:$t:inactive" warning \
      "Timer $t is ${active:-missing}" \
      "The daily projects sync timer is missing or inactive; fixes to skills and scripts will not reach the server." \
      "systemctl --user status $t"
  fi
  # User timer: the weekly Files Sync (ubuntu-setup-scripts
  # config/server/files-sync.sh) keeps the T7 Shield SSD copy of the
  # Proton Drive folders current.
  t="files-sync.timer"
  active="$(systemctl --user is-active "$t" 2>/dev/null)" || true
  jq -cn --arg n "$t" --arg a "${active:-unknown}" \
    '{name: $n, scope: "user", active: $a, lastTrigger: ""}' >>"$TIMERS_DATA"
  if [[ "$active" != "active" ]]; then
    add_finding "timer:$t:inactive" warning \
      "Timer $t is ${active:-missing}" \
      "The weekly Files Sync timer is missing or inactive; Proton Drive uploads stop reaching the T7 Shield SSD." \
      "systemctl --user status $t; re-run the server extras provisioning"
  fi
  # User timer: the weekly Watchtower pass (ubuntu-setup-scripts
  # config/server/watchtower.sh) keeps running containers on their
  # latest tags. Its timer being active is the schedule signal; the
  # last run's result is the real one — a failed run-once pass means
  # containers drift from their tags until it is noticed.
  local wt_active wt_result
  wt_active="$(systemctl --user is-active watchtower.timer 2>/dev/null)" || true
  jq -cn --arg n "watchtower.timer" --arg a "${wt_active:-unknown}" \
    '{name: $n, scope: "user", active: $a, lastTrigger: ""}' >>"$TIMERS_DATA"
  if [[ "$wt_active" != "active" ]]; then
    add_finding "timer:watchtower.timer:inactive" warning \
      "Timer watchtower.timer is ${wt_active:-missing}" \
      "The weekly Watchtower timer is missing or inactive; running containers stop tracking their tags' current state." \
      "systemctl --user status watchtower.timer; re-run the server extras provisioning"
  fi
  wt_result="$(systemctl --user show watchtower.service -p Result --value 2>/dev/null)" ||
    wt_result=""
  case "$wt_result" in
    "" | success | no) ;; # no = never fired yet; the timer check covers that
    *)
      add_finding "watchtower:failed" warning \
        "watchtower.service last result is $wt_result" \
        "The last weekly container update did not succeed; containers drift from their tags (e.g. an abandoned or incompatible image)." \
        "systemctl --user status watchtower.service; journalctl --user -u watchtower.service -n 50"
      ;;
  esac
  # User timer: the daemon self-heal (ubuntu-setup-scripts provisions
  # opencode-reconcile.timer) re-applies the supervised-service reconcile
  # every 15 minutes when the machine is quiet — it is the mechanism the
  # forked-daemon warning's hint points at, so its schedule failing
  # silently lets the daemon drift back outside the unit unnoticed.
  # The timer is monotonic (OnBootSec/OnUnitActiveSec), so its next fire
  # lives in NextElapseUSecMonotonic, not NextElapseUSecRealtime; either
  # one scheduled counts as healthy.
  local rec_active rec_enabled rec_next_rt rec_next_mono rec_result
  rec_active="$(systemctl --user is-active opencode-reconcile.timer 2>/dev/null)" || true
  rec_enabled="$(systemctl --user is-enabled opencode-reconcile.timer 2>/dev/null)" || true
  rec_next_rt="$(systemctl --user show opencode-reconcile.timer -p NextElapseUSecRealtime --value \
    2>/dev/null)" || rec_next_rt=""
  rec_next_mono="$(systemctl --user show opencode-reconcile.timer -p NextElapseUSecMonotonic --value \
    2>/dev/null)" || rec_next_mono=""
  rec_result="$(systemctl --user show opencode-reconcile.service -p Result --value 2>/dev/null)" ||
    rec_result=""
  jq -cn --arg n "opencode-reconcile.timer" --arg a "${rec_active:-unknown}" \
    '{name: $n, scope: "user", active: $a, lastTrigger: ""}' >>"$TIMERS_DATA"
  if [[ "$rec_active" != "active" ]]; then
    add_finding "timer:opencode-reconcile.timer:inactive" warning \
      "Timer opencode-reconcile.timer is ${rec_active:-missing}" \
      "The daemon self-heal timer is missing or inactive; a forked daemon stays outside the supervised unit until someone notices." \
      "systemctl --user status opencode-reconcile.timer; re-run the ubuntu-setup-scripts provisioning"
  elif [[ "$rec_enabled" != "enabled" ]]; then
    add_finding "timer:opencode-reconcile.timer:disabled" warning \
      "opencode-reconcile.timer is active but not enabled" \
      "The daemon self-heal timer would not come back after a reboot." \
      "systemctl --user enable opencode-reconcile.timer"
  elif [[ -z "$rec_next_rt" || "$rec_next_rt" == "n/a" ]] &&
    [[ -z "$rec_next_mono" || "$rec_next_mono" == "n/a" ]]; then
    add_finding "timer:opencode-reconcile.timer:no-next" warning \
      "opencode-reconcile.timer is active but shows no next trigger" \
      "The self-heal timer has no scheduled next fire; it may be wedged." \
      "systemctl --user list-timers opencode-reconcile.timer"
  fi
  case "$rec_result" in
    "" | success | no) ;; # no = never fired yet; the timer check covers that
    *)
      add_finding "opencode-reconcile:failed" warning \
        "opencode-reconcile.service last result is $rec_result" \
        "The last self-heal pass did not succeed; a forked daemon can stay outside the supervised unit." \
        "systemctl --user status opencode-reconcile.service; journalctl --user -u opencode-reconcile.service -n 50"
      ;;
  esac
  # System service: the daily full system upgrade (server-update.timer,
  # 7:30 PM ET). The loop above covers the timer's schedule; here the
  # enablement and the last run's result are the real signal — a failed
  # upgrade leaves security updates pending for the guarded reboot
  # window, and an unenabled timer does not survive a reboot.
  local upd_active upd_enabled upd_result
  upd_active="$(systemctl is-active server-update.timer 2>/dev/null)" || true
  upd_enabled="$(systemctl is-enabled server-update.timer 2>/dev/null)" || true
  upd_result="$(systemctl show server-update.service -p Result --value 2>/dev/null)" ||
    upd_result=""
  if [[ "$upd_active" == "active" && "$upd_enabled" != "enabled" ]]; then
    add_finding "timer:server-update.timer:disabled" warning \
      "server-update.timer is active but not enabled" \
      "The daily upgrade timer would not come back after a reboot." \
      "sudo systemctl enable server-update.timer"
  fi
  case "$upd_result" in
    "" | success | no) ;; # no = never fired yet; the timer checks cover that
    *)
      add_finding "server-update:failed" warning \
        "server-update.service last result is $upd_result" \
        "The last daily upgrade run did not succeed; pending packages pile up and can block the guarded reboot window." \
        "systemctl status server-update.service; journalctl -u server-update.service -n 50"
      ;;
  esac
  # User timer: the Automation Health backstop is the only alarm path
  # outside opencode.service — a dead daemon is unreported without it.
  t="automation-health-backstop.timer"
  active="$(systemctl --user is-active "$t" 2>/dev/null)" || true
  next="$(systemctl --user show "$t" -p NextElapseUSecRealtime --value 2>/dev/null)" ||
    next=""
  local bs_result
  bs_result="$(systemctl --user show automation-health-backstop.service -p Result --value \
    2>/dev/null)" || bs_result=""
  jq -cn --arg n "$t" --arg a "${active:-unknown}" \
    '{name: $n, scope: "user", active: $a, lastTrigger: ""}' >>"$TIMERS_DATA"
  if [[ "$active" != "active" ]]; then
    add_finding "timer:$t:inactive" warning \
      "Timer $t is ${active:-missing}" \
      "The backstop is the only thing that can report a dead OpenCode service; without it a dead daemon goes unnoticed until the next reboot." \
      "systemctl --user status $t; re-run config/opencode/scripts/provision-automation-backstop.sh"
  elif [[ -z "$next" || "$next" == "n/a" ]]; then
    add_finding "timer:$t:no-next" warning \
      "Timer $t is active but shows no next trigger" \
      "The backstop timer has no scheduled next fire; it may be wedged." \
      "systemctl --user list-timers; re-run config/opencode/scripts/provision-automation-backstop.sh"
  fi
  case "$bs_result" in
    "" | success | no) ;;
    *)
      add_finding "backstop:failed-result" warning \
        "automation-health-backstop.service last result is $bs_result" \
        "The last backstop fire did not finish cleanly; a dead daemon may already be unreported." \
        "systemctl --user status automation-health-backstop.service; tail ~/.local/state/automation-health/backstop.log"
      ;;
  esac
  # projects-sync.log is written by every timer run; dotfiles-sync.log is
  # only written when the dotfiles convergence job actually runs, so it
  # legitimately goes quiet when that job is skipped.
  local sync_log="$HOME/.local/state/projects-sync.log"
  if [[ -f "$sync_log" ]]; then
    local age_days
    age_days=$(((NOW_EPOCH - $(stat -c %Y "$sync_log" 2>/dev/null ||
      echo "$NOW_EPOCH")) / 86400))
    sysfact projectsSyncLogAgeDays "$age_days"
    if ((age_days > 3)); then
      add_finding "projects-sync:stale" warning \
        "projects-sync.log is $age_days days old" \
        "The daily projects sync has not written its log for more than 3 days." \
        "systemctl --user status projects-sync.timer; tail $sync_log"
    fi
  else
    add_finding "projects-sync:no-log" warning \
      "projects-sync.log is missing" \
      "The daily projects sync has never logged; the server may be running stale skills and scripts." \
      "systemctl --user status projects-sync.timer"
  fi
  return 0
}

check_docker() {
  local out name status unhealthy="" running=0
  if ! command -v docker >/dev/null 2>&1; then
    sysfact docker "not installed"
    return 0
  fi
  if ! out="$(docker ps -a --format '{{.Names}}|{{.Status}}' 2>/dev/null)"; then
    add_finding "docker:unreachable" warning \
      "Docker status could not be read" \
      "docker ps failed; the Docker socket may be unreadable or the daemon down." \
      "systemctl status docker; docker ps"
    sysfact docker "unreachable"
    return 0
  fi
  while IFS='|' read -r name status; do
    [[ -n "$name" ]] || continue
    if [[ "$status" == Up* ]]; then
      running=$((running + 1))
      continue
    fi
    if [[ "$status" == Exited* ]]; then
      unhealthy+="$name (exited) "
    elif grep -q "unhealthy" <<<"$status"; then
      unhealthy+="$name (unhealthy) "
    fi
  done <<<"$out"
  sysfact dockerContainersRunning "$running"
  if [[ -n "$unhealthy" ]]; then
    add_finding "docker:containers" warning \
      "Docker container(s) not healthy: $unhealthy" \
      "Containers that should be running (restart: unless-stopped) are exited or unhealthy." \
      "docker ps -a; docker logs <name>"
  fi
  return 0
}

check_tailscale() {
  local state
  if ! command -v tailscale >/dev/null 2>&1; then
    add_finding "tailscale:missing" critical \
      "tailscale CLI is missing" \
      "Tailscale is the only way into the box; there is no public SSH." \
      "Reinstall tailscale per the setup-scripts repo."
    sysfact tailscaleState "missing"
    return 0
  fi
  state="$(tailscale status --json 2>/dev/null | jq -r '.BackendState // empty' \
    2>/dev/null)" || state=""
  sysfact tailscaleState "${state:-down}"
  if [[ -z "$state" ]]; then
    add_finding "tailscale:down" critical \
      "Tailscale daemon is down" \
      "tailscale status failed; without it the server is unreachable." \
      "systemctl status tailscaled; sudo tailscale up"
  elif [[ "$state" != "Running" ]]; then
    add_finding "tailscale:state" warning \
      "Tailscale backend state is $state" \
      "The CLI answers but the backend is not Running." \
      "tailscale status; systemctl status tailscaled"
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Backups
# ---------------------------------------------------------------------------

check_backups() {
  local bj="$BACKUP_DIR/logs/backups-last-run.json"
  local outcome last_success days steps failed_steps=""
  if [[ ! -f "$bj" ]] ||
    ! outcome="$(jq -r '.outcome // empty' "$bj" 2>/dev/null)" ||
    [[ -z "$outcome" ]]; then
    add_finding "backup:no-report" warning \
      "backup-manager result file is missing or unreadable" \
      "$bj does not exist or is not readable JSON; the last run outcome is unknown." \
      "Check $BACKUP_DIR and its cron entry."
    printf '{"available": false}\n' >"$BACKUPS_DATA"
    return 0
  fi
  steps="$(jq -r '.steps // [] | .[] | select(.status == "FAILED") | .name' \
    "$bj" 2>/dev/null)" || steps=""
  [[ -z "$steps" ]] || failed_steps="$(tr '\n' ' ' <<<"$steps")"
  last_success="$(jq -r '.lastSuccessAt // empty' "$bj" 2>/dev/null)" || last_success=""
  local last_epoch=0
  [[ -n "$last_success" ]] && last_epoch="$(date -u -d "$last_success" +%s 2>/dev/null)" ||
    last_epoch=0
  days=0
  ((last_epoch > 0)) && days=$(((NOW_EPOCH - last_epoch) / 86400))
  jq -n --arg outcome "$outcome" --arg last "$last_success" --argjson days "$days" \
    --argjson steps "$(jq -c '.steps // []' "$bj" 2>/dev/null || echo '[]')" \
    '{available: true, outcome: $outcome, lastSuccessAt: $last,
      daysSinceSuccess: $days, steps: $steps}' >"$BACKUPS_DATA"
  if [[ "$outcome" == "failed" || -n "$failed_steps" ]]; then
    add_finding "backup:failed" critical \
      "Backup failed: outcome=$outcome${failed_steps:+; failed steps: $failed_steps}" \
      "The last backup-manager run reports a failure; check the per-step status." \
      "cd $BACKUP_DIR && npm run status 2>/dev/null; tail logs/cron.log"
  fi
  if ((days > 15)); then
    add_finding "backup:stale-critical" critical \
      "Last successful backup was $days days ago" \
      "backups-last-run.json lastSuccessAt is more than 15 days old (weekly plus generous slack)." \
      "Run the backup by hand: cd $BACKUP_DIR && ./run-all.sh --upload-proton"
  elif ((days > 8)); then
    add_finding "backup:stale" warning \
      "Last successful backup was $days days ago" \
      "backups-last-run.json lastSuccessAt is more than 8 days old (weekly plus slack)." \
      "Run the backup by hand: cd $BACKUP_DIR && ./run-all.sh --upload-proton"
  fi
  check_backup_mount_log "$last_epoch"
  return 0
}

# Errors in the mount log newer than the last successful backup mean the
# drive was not attached when it should have been.
check_backup_mount_log() { # last_success_epoch
  local mlog="$HOME/.local/state/backup-mount.log"
  local last_success="$1" line ts epoch errs=0 sample=""
  [[ -f "$mlog" ]] || return 0
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    ts="${line:1:19}"
    [[ -n "$ts" ]] || continue
    epoch="$(date -d "$ts +0000" +%s 2>/dev/null || echo 0)"
    if ((last_success > 0 && epoch > 0 && epoch < last_success)); then
      continue
    fi
    if grep -qiE "error|fail|unable|not mounted" <<<"$line"; then
      errs=$((errs + 1))
      [[ -z "$sample" ]] && sample="$line"
    fi
  done <"$mlog"
  if ((errs > 0)); then
    add_finding "backup:mount-errors" warning \
      "$errs backup-mount error(s) since the last successful backup" \
      "Latest: $sample" \
      "tail $mlog"
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Files Sync
# ---------------------------------------------------------------------------

# The weekly Files Sync (provisioned by ubuntu-setup-scripts
# config/server/files-sync.sh) copies Proton Drive folders down to the
# T7 Shield SSD. It is a deterministic systemd user timer, not an OpenCode
# automation, so it is watched directly: last-run.json carries the same
# read-the-result-file contract as backup-manager's backups-last-run.json.
# A failed run is critical; partial or skipped warns; any size conflict
# warns (the Proton version was downloaded beside the SSD copy with a
# dated suffix, and both stay until one side is resolved by hand); the
# last success older than 8 days warns, 15 days is critical.
# GitHub credentials: the gh CLI's token store is this machine's only
# durable git credential provider (the headless keyring has no persistent
# collection — issue #141 in ubuntu-setup-scripts), and it drives every
# GitHub fetch and push: the daily projects-sync and dotfiles pulls, and
# every agent push. `gh auth status` validates the token live against the
# API, so a revoked or expired token is caught the morning it breaks.
check_gh_auth() {
  local rc=0
  gh auth status >/dev/null 2>&1 || rc=$?
  case "$rc" in
    0) ;;
    127)
      add_finding "gh-auth:unauthenticated" warning \
        "the gh CLI is not installed" \
        "Every GitHub fetch and push on this machine fails — the daily projects-sync and dotfiles pulls, and every agent push." \
        "install gh (see the dotfiles README); gh auth login"
      ;;
    *)
      add_finding "gh-auth:unauthenticated" warning \
        "gh auth status failed (exit $rc)" \
        "The GitHub token is expired or revoked; every GitHub fetch and push fails — the daily projects-sync and dotfiles pulls, and every agent push — until re-authenticated." \
        "gh auth status; gh auth refresh (or gh auth login)"
      ;;
  esac
}

# ---------------------------------------------------------------------------
# Push callbacks
# ---------------------------------------------------------------------------

# The failure alerts of the dedicated runner sessions reach the phone
# through a push callback attached to the session, and the callback
# expires 30 days after the last message sent to that session from the
# phone. Phone-originated messages carry a notification callbackURL in
# their metadata; runner-injected and scheduled messages do not, so that
# field is the reliable "last message from the phone" signal. The lookup
# runs through one python3 call (the sqlite3 CLI is not a dependency of
# the server); AUTOMATION_HEALTH_SESSION_DB keeps fixture tests
# deterministic. Sessions are "id:Label" entries, comma-separated.
SESSION_DB="${AUTOMATION_HEALTH_SESSION_DB:-$HOME/.local/share/opencode/opencode.db}"
PUSH_SESSIONS="${AUTOMATION_HEALTH_PUSH_SESSIONS:-ses_github_fixer:GitHub Fixer,ses_note_taker:Note Taker,ses_gmail_manager:Gmail Cleanup}"
PUSH_CALLBACK_WARN_DAYS="${AUTOMATION_HEALTH_PUSH_WARN_DAYS:-25}"

push_callbacks_last_phone_ms() { # -> {sessionId: epochMillis|null}
  python3 - "$SESSION_DB" "$PUSH_SESSIONS" <<'PY'
import json, sqlite3, sys

out = {}
try:
    con = sqlite3.connect("file:" + sys.argv[1] + "?mode=ro", uri=True)
    for spec in sys.argv[2].split(","):
        sid = spec.split(":", 1)[0]
        row = con.execute(
            "select max(time_created) from session_message"
            " where session_id = ? and type = 'user'"
            " and data like '%callbackURL%'", (sid,)).fetchone()
        out[sid] = row[0] if row and row[0] else None
    print(json.dumps(out))
except Exception:
    sys.exit(1)
PY
}

check_push_callbacks() {
  local data spec sid label ms days last_date
  if ! data="$(push_callbacks_last_phone_ms)"; then
    add_finding "push-callback:unavailable" warning \
      "Push-callback check could not read the session store" \
      "$SESSION_DB is missing, locked, or unreadable; the phone push callback ages of the dedicated runner sessions are unverified this run." \
      "Check that opencode.service is running and the OpenCode database exists; the check retries next run."
    sysfact pushCallbacks "unavailable"
    return 0
  fi
  IFS=',' read -ra specs <<<"$PUSH_SESSIONS"
  for spec in "${specs[@]}"; do
    sid="${spec%%:*}"
    label="${spec#*:}"
    ms="$(jq -r --arg s "$sid" '.[$s] // empty' <<<"$data" 2>/dev/null)"
    if [[ -z "$ms" || "$ms" == "null" ]]; then
      add_finding "push-callback:$sid:unknown" warning \
        "No phone message on record for $label ($sid)" \
        "The OpenCode session store has no phone-originated message for this session, so its push callback cannot be dated. If the session was re-imported, older messages may not have survived; if no message was ever sent from the phone, no callback is attached yet. Either way its failure alert may not reach the phone." \
        "Open the session in the OpenCode mobile app and send it one message; that attaches the push callback the failure alert needs (it expires 30 days after the last phone message)."
      sysfact "pushCallback_$sid" "unknown"
      continue
    fi
    days=$(((NOW_EPOCH * 1000 - ms) / 86400000))
    last_date="$(et -d "@$((ms / 1000))" '+%F')"
    if ((days >= 30)); then
      add_finding "push-callback:$sid:age" critical \
        "$label push callback expired ($days days since the last phone message)" \
        "The phone push callback attached to $sid expires 30 days after the last message sent to it from the phone (last one $last_date); the failure alert of its automation can no longer reach the phone." \
        "Open the session in the OpenCode mobile app and send it one message; that attaches a fresh callback for another 30 days."
    elif ((days >= PUSH_CALLBACK_WARN_DAYS)); then
      add_finding "push-callback:$sid:age" warning \
        "$label push callback near expiry ($days days since the last phone message)" \
        "The phone push callback attached to $sid expires 30 days after the last message sent to it from the phone (last one $last_date); after day 30 its failure alert cannot reach the phone." \
        "Open the session in the OpenCode mobile app and send it one message; that attaches a fresh callback for another 30 days."
    fi
    sysfact "pushCallback_$sid" "${days}d since $last_date"
  done
}

check_files_sync() {
  local fj="$FILES_SYNC_STATE/last-run.json"
  local outcome last_success days conflicts copied failed
  if [[ ! -f "$fj" ]] ||
    ! outcome="$(jq -r '.outcome // empty' "$fj" 2>/dev/null)" ||
    [[ -z "$outcome" ]]; then
    add_finding "files-sync:no-report" warning \
      "Files Sync result file is missing or unreadable" \
      "$fj does not exist or is not readable JSON; the last sync outcome is unknown. A fresh install before its first Sunday run also lands here." \
      "systemctl --user status files-sync.timer; run ~/.local/bin/files-sync --dry-run"
    printf '{"available": false}\n' >"$FILES_SYNC_DATA"
    return 0
  fi
  conflicts="$(jq -r '.counts.conflicts // 0' "$fj" 2>/dev/null)" || conflicts=0
  copied="$(jq -r '.counts.copied // 0' "$fj" 2>/dev/null)" || copied=0
  failed="$(jq -r '.counts.failed // 0' "$fj" 2>/dev/null)" || failed=0
  last_success="$(jq -r '.lastSuccessAt // empty' "$fj" 2>/dev/null)" || last_success=""
  local last_epoch=0
  if [[ -n "$last_success" ]]; then
    last_epoch="$(et -d "$last_success" +%s 2>/dev/null)" || last_epoch=0
  fi
  days=0
  ((last_epoch > 0)) && days=$(((NOW_EPOCH - last_epoch) / 86400))
  jq -n --arg outcome "$outcome" --arg last "$last_success" --argjson days "$days" \
    --argjson conflicts "$conflicts" --argjson copied "$copied" \
    --argjson failed "$failed" \
    '{available: true, outcome: $outcome, lastSuccessAt: $last,
      daysSinceSuccess: $days, copied: $copied, failed: $failed,
      conflicts: $conflicts}' >"$FILES_SYNC_DATA"
  case "$outcome" in
    failed)
      local reason
      reason="$(jq -r '.reason // "unknown"' "$fj" 2>/dev/null)" || reason="unknown"
      add_finding "files-sync:failed" critical \
        "Files Sync run failed (reason: $reason)" \
        "The last weekly Proton Drive to T7 Shield sync did not complete; new uploads are not reaching the SSD copy." \
        "tail $FILES_SYNC_STATE/run.log; run ~/.local/bin/files-sync --dry-run"
      ;;
    partial)
      add_finding "files-sync:partial" warning \
        "Files Sync run was partial ($failed file(s) failed)" \
        "The last sync copied what it could but some files failed; the SSD copy stays incomplete until a later run retries them." \
        "tail $FILES_SYNC_STATE/run.log"
      ;;
    skipped)
      add_finding "files-sync:skipped" warning \
        "Files Sync run was skipped (lock held)" \
        "A previous run was still in flight when the timer fired; the sync may be running very long or wedged." \
        "systemctl --user status files-sync.service; tail $FILES_SYNC_STATE/run.log"
      ;;
  esac
  if ((conflicts > 0)); then
    add_finding "files-sync:conflicts" warning \
      "Files Sync has $conflicts size conflict(s)" \
      "File(s) exist on both sides with different sizes; the Proton version was downloaded beside the SSD copy with a dated suffix, and both copies stay until one side is resolved by hand." \
      "jq -r '.conflicts[]' $fj"
  fi
  if ((days > 15)); then
    add_finding "files-sync:stale-critical" critical \
      "Last successful Files Sync was $days days ago" \
      "lastSuccessAt in last-run.json is more than 15 days old (weekly plus generous slack)." \
      "systemctl --user list-timers files-sync.timer; run ~/.local/bin/files-sync"
  elif ((days > 8)); then
    add_finding "files-sync:stale" warning \
      "Last successful Files Sync was $days days ago" \
      "lastSuccessAt in last-run.json is more than 8 days old (weekly plus slack)." \
      "systemctl --user list-timers files-sync.timer; run ~/.local/bin/files-sync"
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Obsidian Sync
# ---------------------------------------------------------------------------

# Obsidian Headless keeps ~/Notes in sync with Obsidian Sync through the
# obsidian-sync.service user service (ubuntu-setup-scripts issue #118).
# Sale Watch writes the sales list Morning Brief shows, edits from other
# devices reach the server through it, and the Personal Reporter's
# no-repeat log syncs back the same way — a stopped or failing sync
# quietly serves stale data everywhere. Conflict files ("conflicted
# copy") mean two devices wrote the same note and one copy needs
# resolving by hand.
check_obsidian_sync() {
  local notes_dir="${AUTOMATION_HEALTH_NOTES_DIR:-$HOME/Notes}"
  local state enabled jout auth_errs last_disc sample conflicts n=0 paths="" f
  state="$(systemctl --user is-active obsidian-sync.service 2>/dev/null)" || true
  enabled="$(systemctl --user is-enabled obsidian-sync.service 2>/dev/null)" || true
  jq -cn --arg n "obsidian-sync.service" --arg a "${state:-unknown}" \
    '{name: $n, scope: "user", active: $a, lastTrigger: ""}' >>"$TIMERS_DATA"
  if [[ "$state" != "active" ]]; then
    add_finding "obsidian-sync:inactive" warning \
      "obsidian-sync.service is ${state:-missing}" \
      "The Obsidian Sync service is not running: Sale Watch State goes stale for Morning Brief, edits from other devices stop reaching the server, and the Personal Reporter log stops syncing back." \
      "systemctl --user status obsidian-sync.service; journalctl --user -u obsidian-sync.service -n 50"
  elif [[ "$enabled" != enabled* ]]; then
    add_finding "obsidian-sync:disabled" warning \
      "obsidian-sync.service is running but not enabled" \
      "The sync service would not come back after a reboot." \
      "systemctl --user enable obsidian-sync.service; systemctl --user status obsidian-sync.service"
  fi
  # The journal is the only place sync auth failures show up: a service
  # can look active while logged out or failing its encryption password.
  # A lone "Disconnected" line is routine reconnect noise — the healthy
  # journal logs one every few hours between "Fully synced" lines — so
  # disconnects only count when no successful sync line follows the
  # last one, which is the real not-staying-current signal.
  jout="$(journalctl --user -u obsidian-sync.service --since "24 hours ago" \
    --no-pager 2>/dev/null)" || jout=""
  if [[ -n "$jout" ]]; then
    auth_errs="$(grep -icE "logged[- ]out|encryption password" <<<"$jout" || true)"
    if [[ -n "$auth_errs" && "$auth_errs" -gt 0 ]]; then
      sample="$(grep -iE "logged[- ]out|encryption password" <<<"$jout" | tail -1 || true)"
      add_finding "obsidian-sync:journal" warning \
        "obsidian-sync.service logged sync errors in the last 24 hours" \
        "Latest: $sample" \
        "systemctl --user status obsidian-sync.service; journalctl --user -u obsidian-sync.service -n 50"
    else
      last_disc="$(grep -in "disconnect" <<<"$jout" | tail -1 || true)"
      if [[ -n "$last_disc" ]]; then
        # "Fully synced" only prints when the watcher is idle, so hours
        # of healthy change traffic can pass without it. Transfer
        # confirmations after the last disconnect — an accepted push, a
        # finished upload, a landed download — are equally proof the
        # sync recovered, so accept any of them.
        if ! tail -n +"${last_disc%%:*}" <<<"$jout" |
          grep -qiE "fully synced|accepted|upload complete|downloaded"; then
          sample="${last_disc#*:}"
          add_finding "obsidian-sync:journal" warning \
            "obsidian-sync.service has not completed a sync since its last disconnect" \
            "Repeated disconnects with no successful sync after the last one; the vault is not staying current. Latest: $sample" \
            "journalctl --user -u obsidian-sync.service -n 50"
        fi
      fi
    fi
  fi
  if [[ -d "$notes_dir" ]]; then
    while IFS= read -r -d '' f; do
      n=$((n + 1))
      ((n <= 5)) && paths+="$f "
    done < <(find "$notes_dir" -iname '*conflicted copy*' -print0 2>/dev/null)
    sysfact obsidianConflicts "$n"
    if ((n > 0)); then
      add_finding "obsidian-sync:conflicts" warning \
        "$n Obsidian conflict file(s) under $notes_dir" \
        "Two devices wrote the same note and the vault keeps both copies until one side is resolved by hand. First: ${paths% }" \
        "Resolve or delete the losing copies under $notes_dir, then let sync settle."
    fi
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Guard / state
# ---------------------------------------------------------------------------

state_attempts_for_today() {
  jq -r --arg d "$TODAY" \
    'if .date == $d then (.attempts // 0) else 0 end' "$RUN_STATE" 2>/dev/null ||
    echo 0
}

write_state() { # status outcome lastError
  if [[ "$DRY_RUN" == 1 ]]; then
    return 0
  fi
  local tmp="$RUN_STATE.tmp"
  jq -n --arg date "$TODAY" --arg status "$1" --arg outcome "$2" \
    --arg lastError "$3" --arg updatedAt "$(et '+%F %T')" \
    --argjson attempts "$(state_attempts_for_today)" \
    '{date: $date, status: $status, outcome: $outcome,
      attempts: ($attempts + 1),
      lastError: (if $lastError == "" then null else $lastError end),
      updatedAt: $updatedAt}' >"$tmp" && mv "$tmp" "$RUN_STATE"
}

cmd_guard() {
  if [[ -s "$RUN_STATE" ]]; then
    local d s
    d="$(jq -r '.date // ""' "$RUN_STATE" 2>/dev/null)"
    s="$(jq -r '.status // ""' "$RUN_STATE" 2>/dev/null)"
    if [[ "$d" == "$TODAY" && "$s" == "completed" ]]; then
      printf 'Automation Health: today (%s) already completed; nothing to do.\n' "$TODAY"
      exit 2
    fi
  fi
  local prev_attempts=0 prev_last_error=""
  if [[ -s "$RUN_STATE" ]]; then
    prev_attempts="$(state_attempts_for_today)"
    prev_last_error="$(jq -r --arg d "$TODAY" \
      'if .date == $d then (.lastError // "") else "" end' "$RUN_STATE" 2>/dev/null)"
  fi
  local tmp="$RUN_STATE.tmp"
  jq -n --arg date "$TODAY" --arg lastError "$prev_last_error" \
    --argjson attempts "$prev_attempts" --arg updatedAt "$(et '+%F %T')" \
    '{date: $date, status: "started", outcome: null,
      attempts: ($attempts + 1),
      lastError: (if $lastError == "" then null else $lastError end),
      updatedAt: $updatedAt}' >"$tmp" && mv "$tmp" "$RUN_STATE"
  printf 'Automation Health: guard passed; starting run for %s (attempt %s).\n' \
    "$TODAY" "$((prev_attempts + 1))"
}

# ---------------------------------------------------------------------------
# Alert memory: dedup, escalation, resolution
# ---------------------------------------------------------------------------

alerts_resolve_cleared() {
  [[ "$DRY_RUN" == 1 ]] && return 0
  [[ -s "$FINDINGS" ]] || return 0
  local tmp="$ALERTS.tmp"
  jq -s --argjson old "$(jq -c . "$ALERTS" 2>/dev/null || echo '{}')" \
    --arg now "$(et '+%F %T')" '
    (map(.id) | unique) as $today_ids |
    $old
    | .resolved = ((.resolved // [])
        + [(.open // {}) | to_entries[]
            | select(.key as $k | ($today_ids | index($k)) == null)
            | {id: .key, severity: .value.severity, resolvedAt: $now}])
    | .open = (.open // {} | with_entries(
        select(.key as $k | ($today_ids | index($k)) != null)))' \
    "$FINDINGS" >"$tmp" 2>/dev/null && mv "$tmp" "$ALERTS"
}

alerts_upsert_open() {
  [[ "$DRY_RUN" == 1 ]] && return 0
  [[ -s "$FINDINGS" ]] || return 0
  local now tmp="$ALERTS.tmp" id sev
  now="$(et '+%F %T')"
  while IFS='|' read -r id sev; do
    [[ -n "$id" ]] || continue
    jq --arg id "$id" --arg sev "$sev" --arg now "$now" '
      .open[$id] = ((.open[$id]
        // {firstSeen: $now, severity: $sev, lastNotified: null})
        | .severity = $sev)' "$ALERTS" >"$tmp" 2>/dev/null && mv "$tmp" "$ALERTS"
  done < <(jq -r '.id + "|" + .severity' "$FINDINGS")
}

# Bash-side evaluation of the notify rules (the three-day reminder needs
# real epoch arithmetic): notify when never notified, when the severity
# increased, or when still open with the last notification older than
# 3 days (one reminder).
notify_worthy() { # id severity -> 0 when notify-worthy
  local id="$1" sev="$2"
  local stored_sev last_notified
  stored_sev="$(jq -r --arg id "$id" '.open[$id].severity // ""' "$ALERTS" 2>/dev/null)"
  last_notified="$(jq -r --arg id "$id" '.open[$id].lastNotified // ""' "$ALERTS" 2>/dev/null)"
  if [[ -z "$stored_sev" ]]; then
    return 0 # never seen
  fi
  if [[ "$sev" == "critical" && "$stored_sev" != "critical" ]]; then
    return 0 # escalated
  fi
  if [[ -n "$last_notified" ]]; then
    local ln_epoch
    ln_epoch="$(et -d "$last_notified" +%s 2>/dev/null || echo 0)"
    if ((ln_epoch > 0 && NOW_EPOCH - ln_epoch > REMINDER_AFTER_SECONDS)); then
      return 0 # one reminder after 3 days
    fi
  fi
  return 1
}

alerts_record_notified() {
  # --mark-sent runs as its own process, after this script's temp
  # findings file is gone: the findings come from last-report.json, the
  # same report the email was composed from (empty on an all-clear day,
  # which still advances lastAlertedAt and prunes the resolved list
  # below — an all-clear is a send too).
  [[ "$DRY_RUN" == 1 ]] && return 0
  [[ -s "$REPORT" ]] || return 0
  local now tmp="$ALERTS.tmp" id sev
  now="$(et '+%F %T')"
  while IFS='|' read -r id sev; do
    [[ -n "$id" ]] || continue
    jq --arg id "$id" --arg sev "$sev" --arg now "$now" '
      .open[$id] = ((.open[$id]
        // {firstSeen: $now, severity: $sev, lastNotified: null})
        | .severity = $sev | .lastNotified = $now)' \
      "$ALERTS" >"$tmp" 2>/dev/null && mv "$tmp" "$ALERTS"
  done < <(jq -r '.findings[]? | .id + "|" + .severity' "$REPORT")
  # Prune resolved entries that were already shown in a previous alert;
  # keep only ones resolved since the last alert went out. Without the
  # lastAlertedAt stamp, every ever-resolved finding would ride along
  # in every future email's "cleared" list forever.
  jq --arg now "$now" '
    .resolved = [(.resolved // [])[]
      | select(.resolvedAt > (.lastAlertedAt // "0000-00-00 00:00:00"))]
    | .lastAlertedAt = $now' "$ALERTS" >"$tmp" 2>/dev/null && mv "$tmp" "$ALERTS"
}

# ---------------------------------------------------------------------------
# Report assembly
# ---------------------------------------------------------------------------

assemble_report() { # kind (report|all-clear|test)
  local kind="${1:-report}" n_findings
  jq -n \
    --arg generatedAt "$(et -d "$NOW_STR" '+%F %T')" \
    --arg today "$TODAY" \
    --arg kind "$kind" \
    --argjson automations "$(jq -sc '.' "$AUTOMATIONS" 2>/dev/null || echo '[]')" \
    --argjson findings "$(jq -sc '.' "$FINDINGS" 2>/dev/null || echo '[]')" \
    --argjson timers "$(jq -sc '.' "$TIMERS_DATA" 2>/dev/null || echo '[]')" \
    --argjson mcp "$(jq -sc '.' "$MCP_DATA" 2>/dev/null || echo '[]')" \
    --argjson system "$(jq -sc 'add // {}' "$SYSTEM_DATA" 2>/dev/null || echo '{}')" \
    --argjson backups "$(cat "$BACKUPS_DATA" 2>/dev/null || echo '{}')" \
    --argjson filesSync "$(cat "$FILES_SYNC_DATA" 2>/dev/null || echo '{}')" \
    --arg undelivered "$([[ -f "$PENDING" ]] &&
      et -d "@$(stat -c %Y "$PENDING" 2>/dev/null || echo "$NOW_EPOCH")" '+%F' || echo '')" \
    --argjson summary "$(jq -cn --argjson c "$CHECKS" --argjson a \
      "$(jq -s 'length' "$AUTOMATIONS" 2>/dev/null || echo 0)" --argjson f \
      "$(jq -s 'length' "$FINDINGS" 2>/dev/null || echo 0)" --argjson crit \
      "$(jq -s '[.[] | select(.severity == "critical")] | length' "$FINDINGS" 2>/dev/null || echo 0)" \
      '{checks: $c, automations: $a, findings: $f, critical: $crit,
        warnings: ($f - $crit)}')" \
    '{generatedAt: $generatedAt, today: $today, kind: $kind,
      automations: $automations, findings: $findings, timers: $timers,
      mcp: $mcp, system: $system, backups: $backups,
      filesSync: $filesSync, summary: $summary,
      undelivered: (if $undelivered == "" then null else $undelivered end)}' \
    >"$REPORT"
  n_findings="$(jq '.summary.findings' "$REPORT")"
  printf '%s\n' "$n_findings"
}

cmd_check() {
  : >"$FINDINGS"
  : >"$AUTOMATIONS"
  : >"$TIMERS_DATA"
  : >"$MCP_DATA"
  : >"$SYSTEM_DATA"
  printf '{}\n' >"$BACKUPS_DATA"
  printf '{}\n' >"$FILES_SYNC_DATA"
  if [[ "$FORCE_TEST" == 1 ]]; then
    add_finding "test:canned" warning \
      "This is a test alert from Automation Health" \
      "A canned finding produced by --force-alert-test to verify the email path end to end. No real state was touched." \
      "Nothing to do; this is only a test."
    assemble_report "test" >/dev/null
    log "test mode: canned finding; exiting 10"
    exit 10
  fi

  [[ -s "$ALERTS" ]] || printf '{}\n' >"$ALERTS"

  run_check automations check_automations
  run_check automation-list check_automation_list
  run_check mcp check_mcp
  run_check service check_service
  run_check failed-units check_failed_units
  run_check disk check_disk
  run_check inodes check_inodes
  run_check memory check_memory
  run_check swap check_swap
  run_check oom check_oom
  run_check security-updates check_security_updates
  run_check reboot-required check_reboot_required
  run_check timers check_timers
  run_check obsidian-sync check_obsidian_sync
  run_check docker check_docker
  run_check tailscale check_tailscale
  run_check backups check_backups
  run_check files-sync check_files_sync
  run_check gh-auth check_gh_auth
  run_check push-callbacks check_push_callbacks

  local n_findings
  n_findings="$(assemble_report report)"

  if [[ "$DRY_RUN" == 1 ]]; then
    printf 'dry run: %s finding(s); run state untouched\n' "$n_findings"
    exit 0
  fi

  # Undelivered alert from a previous day's failed send is part of today's
  # report and never silently dropped.
  if [[ -f "$PENDING" ]]; then
    add_finding "undelivered" warning \
      "Undelivered alert from an earlier day" \
      "The alert of $(et -d "@$(stat -c %Y "$PENDING" 2>/dev/null || echo "$NOW_EPOCH")" '+%F') could not be emailed and is still waiting in $PENDING; its text is included in the next successful alert." \
      "Verify email works (opencode mcp list: gmail connected); the alert is delivered with the next send."
    n_findings="$(assemble_report report)"
  fi

  # Notify decision against the alert memory, before any state updates:
  # never notified, severity increased, or one reminder after 3 days.
  local notify=0 id sev
  if [[ -s "$FINDINGS" ]]; then
    while IFS='|' read -r id sev; do
      [[ -n "$id" ]] || continue
      if notify_worthy "$id" "$sev"; then
        notify=1
        break
      fi
    done < <(jq -r '.id + "|" + .severity' "$FINDINGS")
  fi

  # A healthy day with the Sunday all-clear on is its own email.
  local weekday all_clear=0
  weekday="$(et -d "$TODAY" '+%u')" # 7 = Sunday
  if ((notify == 0)) && [[ "$n_findings" == "0" ]] &&
    [[ "$weekday" == "7" && "$WEEKLY_ALL_CLEAR" == "true" ]]; then
    all_clear=1
    notify=1
  fi

  if ((notify == 0)); then
    log "no notify-worthy findings; day marked completed"
    printf 'no notify-worthy findings (%s total); day marked completed\n' \
      "$n_findings"
    write_state "completed" "ok" ""
    exit 0
  fi

  if ((all_clear == 1)); then
    assemble_report "all-clear" >/dev/null
    log "healthy; sending the Sunday all-clear"
    printf 'all clear; sending the Sunday all-clear email\n'
  else
    # Record cleared findings and open/escalated ones, then hand over to the
    # skill, which sends the email and runs --mark-sent.
    alerts_resolve_cleared
    alerts_upsert_open
    log "notify-worthy findings; exiting 10 for the email step"
    printf '%s finding(s) to report; exiting 10\n' "$n_findings"
  fi
  exit 10
}

# ---------------------------------------------------------------------------
# Email composition (the single input to the skill's send)
# ---------------------------------------------------------------------------

pretty_date() { # date -> "Tuesday, December 8"
  et -d "$1" '+%A, %B %-d'
}

email_subject() {
  local kind crit n
  kind="$(jq -r '.kind' "$REPORT")"
  crit="$(jq '[.findings[] | select(.severity == "critical")] | length' "$REPORT")"
  n="$(jq '.findings | length' "$REPORT")"
  if [[ "$kind" == "test" ]]; then
    printf '[Test] Automation Health'
  elif [[ "$kind" == "all-clear" ]]; then
    printf 'Automation Health — All clear, week of %s' \
      "$(et -d "$(jq -r '.today' "$REPORT")" '+%B %-d')"
  elif ((crit > 0)); then
    printf 'Automation Health — Action needed, %s' \
      "$(pretty_date "$(jq -r '.today' "$REPORT")")"
  elif ((n > 0)); then
    printf 'Automation Health — Heads up, %s' \
      "$(pretty_date "$(jq -r '.today' "$REPORT")")"
  else
    printf 'Automation Health — %s' "$(pretty_date "$(jq -r '.today' "$REPORT")")"
  fi
}

email_resolved_plain() {
  jq -r --argjson alerts "$(jq -c . "$ALERTS" 2>/dev/null || echo '{}')" \
    '.resolved // [] | .[] | select(.resolvedAt > (.lastAlertedAt // "0000")) | "- " + .id' \
    "$ALERTS" 2>/dev/null || true
}

email_resolved_html() {
  jq -r --argjson alerts "$(jq -c . "$ALERTS" 2>/dev/null || echo '{}')" \
    '.resolved // [] | .[] | select(.resolvedAt > (.lastAlertedAt // "0000")) | .id' \
    "$ALERTS" 2>/dev/null || true
}

fmt_findings_plain() { # findings-json-array -> indented plain-text block
  local json="$1" out="" count total title detail hint
  total="$(jq 'length' <<<"$json")"
  count=0
  while IFS=$'\t' read -r title detail hint; do
    count=$((count + 1))
    out+=" - $title"$'\n'
    [[ -n "$detail" ]] && out+="   $detail"$'\n'
    [[ -n "$hint" ]] && out+="   Try: $hint"$'\n'
    # More than about eight findings: list the critical ones (the subject
    # already groups them) and count the rest.
    if ((count >= 8 && count < total)); then
      out+=" - ...and $((total - count)) more finding(s); see $REPORT"
      break
    fi
  done < <(jq -r '.[] | [.title, (.detail // ""), (.hint // "")] | @tsv' \
    <<<"$json")
  printf '%s' "$out"
}

fmt_findings_html() { # findings-json-array -> <li> block
  local json="$1" out="" count total title detail hint
  total="$(jq 'length' <<<"$json")"
  count=0
  while IFS=$'\t' read -r title detail hint; do
    count=$((count + 1))
    out+="<li>$(html_esc "$title")"
    [[ -n "$detail" ]] && out+="<br>$(html_esc "$detail")"
    [[ -n "$hint" ]] && out+="<br>Try: $(html_esc "$hint")"
    out+="</li>"
    if ((count >= 8 && count < total)); then
      out+="<li>...and $((total - count)) more finding(s)</li>"
      break
    fi
  done < <(jq -r '.[] | [.title, (.detail // ""), (.hint // "")] | @tsv' \
    <<<"$json")
  printf '%s' "$out"
}

html_esc() {
  # With no argument, escape stdin instead — the inventory and pending
  # HTML builders pipe into this (argless calls hit `$1: unbound
  # variable` under set -u and silently emptied the Sunday all-clear).
  local s
  if (($#)); then s="$1"; else s="$(cat)"; fi
  sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g' <<<"$s"
}

# One line per item for the Sunday all-clear inventory. Every number and
# verdict comes from last-report.json, never from a live command.
fmt_inventory() {
  local out="" line
  out+="OpenCode automations ($(jq '.summary.automations' "$REPORT")):"$'\n'
  while IFS=$'\t' read -r name cron verdict state_date detail; do
    line=" - $name ($cron)"
    case "$verdict" in
      ok) line+=" — OK$([[ -n "$state_date" && "$state_date" != "null" ]] &&
        printf ' (last completed %s)' "$state_date")" ;;
      baseline) line+=" — not yet due (provisioned this week)" ;;
      *) line+=" — $verdict: $detail" ;;
    esac
    out+="$line"$'\n'
  done < <(jq -r '.automations[] | [.name, .cron, .verdict, (.stateDate // ""), .detail] | @tsv' \
    "$REPORT")
  out+=$'\n'"Timers:"$'\n'
  while IFS=$'\t' read -r name scope active last; do
    out+=" - $name (${scope}): $active"$'\n'
  done < <(jq -r '.timers[] | [.name, .scope, .active] | @tsv' "$REPORT")
  out+=$'\n'"Server:"$'\n'
  out+=" - opencode.service: $(jq -r '.system.serviceState // "unknown"' "$REPORT") ($(jq -r '.system.serviceRestarts // "0"' "$REPORT") restarts, daemon $(jq -r '.system.serviceDaemon // "unknown"' "$REPORT"))"$'\n'
  out+=" - Disk: $(jq -r '[.system.disk // [] | .[] | "\(.mount) \(.usedPct)% used"] | join("; ")' "$REPORT")"$'\n'
  out+=" - Memory available: $(jq -r '.system.memAvailPct // "unknown"' "$REPORT")% of total"$'\n'
  out+=" - Tailscale: $(jq -r '.system.tailscaleState // "unknown"' "$REPORT")"$'\n'
  out+=" - Failed units: $(jq -r '.system.failedUnits // "0"' "$REPORT")"$'\n'
  out+=" - Security updates: $(jq -r '.system.securityUpdatesPending // "0"' "$REPORT") pending ($(jq -r '.system.securityUpdatesStreakDays // "0"' "$REPORT")-day streak)"$'\n'
  out+=$'\n'"Backups:"$'\n'
  out+=" - Last success: $(jq -r '.backups.lastSuccessAt // "unknown"' "$REPORT") ($(jq -r '.backups.outcome // "unknown"' "$REPORT"), $(jq -r '.backups.daysSinceSuccess // "?"' "$REPORT") day(s) ago)"$'\n'
  out+=$'\n'"Files Sync:"$'\n'
  if [[ "$(jq -r '.filesSync.available // false' "$REPORT")" == "true" ]]; then
    out+=" - Last run: $(jq -r '.filesSync.outcome // "unknown"' "$REPORT") — $(jq -r '.filesSync.copied // "?"' "$REPORT") copied, $(jq -r '.filesSync.failed // "?"' "$REPORT") failed, $(jq -r '.filesSync.conflicts // "?"' "$REPORT") conflict(s)"$'\n'
    out+=" - Last success: $(jq -r '.filesSync.lastSuccessAt // "unknown"' "$REPORT")"
  else
    out+=" - No report yet (first run pending or timer not provisioned)"
  fi
  printf '%s' "$out"
}

email_body() { # plain text
  local out="" crits warns resolved undelivered
  crits="$(jq -c '[.findings[] | select(.severity == "critical")]' "$REPORT")"
  warns="$(jq -c '[.findings[] | select(.severity == "warning")]' "$REPORT")"
  if jq -e 'length > 0' <<<"$crits" >/dev/null; then
    out+="Needs action"$'\n'"$(fmt_findings_plain "$crits")"
  fi
  if jq -e 'length > 0' <<<"$warns" >/dev/null; then
    [[ -n "$out" ]] && out+=$'\n'
    out+="Heads up"$'\n'"$(fmt_findings_plain "$warns")"
  fi
  resolved="$(email_resolved_plain)"
  if [[ -n "$resolved" ]]; then
    [[ -n "$out" ]] && out+=$'\n'
    out+="Cleared since the last alert"$'\n'"$resolved"
  fi
  if [[ "$(jq -r '.kind' "$REPORT")" == "all-clear" ]]; then
    [[ -n "$out" ]] && out+=$'\n'
    out+="All clear"$'\n'"$(fmt_inventory)"
  fi
  undelivered="$(jq -r '.undelivered // empty' "$REPORT")"
  if [[ -n "$undelivered" ]]; then
    [[ -n "$out" ]] && out+=$'\n'
    out+="Undelivered alert from $undelivered:"$'\n'"$(cat "$PENDING" 2>/dev/null || true)"
  fi
  out+=$'\n'"Checked $(jq '.summary.automations' "$REPORT") automations and $(jq '.summary.checks' "$REPORT") system checks at $(et -d "$(jq -r '.generatedAt' "$REPORT")" '+%H:%M') ET."
  printf '%s' "$out"
}

email_html() {
  local out="" crits warns resolved r undelivered
  crits="$(jq -c '[.findings[] | select(.severity == "critical")]' "$REPORT")"
  warns="$(jq -c '[.findings[] | select(.severity == "warning")]' "$REPORT")"
  if jq -e 'length > 0' <<<"$crits" >/dev/null; then
    out+="<p><strong>Needs action</strong></p><ul>$(fmt_findings_html "$crits")</ul>"
  fi
  if jq -e 'length > 0' <<<"$warns" >/dev/null; then
    out+="<p><strong>Heads up</strong></p><ul>$(fmt_findings_html "$warns")</ul>"
  fi
  resolved="$(email_resolved_html)"
  if [[ -n "$resolved" ]]; then
    out+="<p><strong>Cleared since the last alert</strong></p><ul>"
    while IFS= read -r r; do
      out+="<li>$(html_esc "$r")</li>"
    done <<<"$resolved"
    out+="</ul>"
  fi
  if [[ "$(jq -r '.kind' "$REPORT")" == "all-clear" ]]; then
    local inv_html
    inv_html="$(fmt_inventory | html_esc | awk 'BEGIN{ORS=""} {print $0 "<br>\n"}')"
    out+="<p><strong>All clear</strong></p><p>$inv_html</p>"
  fi
  undelivered="$(jq -r '.undelivered // empty' "$REPORT")"
  if [[ -n "$undelivered" ]]; then
    local pend_html
    pend_html="$(cat "$PENDING" 2>/dev/null | html_esc |
      awk 'BEGIN{ORS=""} {print $0 "<br>"}')"
    out+="<p><strong>Undelivered alert from $undelivered</strong></p><p>$pend_html</p>"
  fi
  out+="<p>Checked $(jq '.summary.automations' "$REPORT") automations and $(jq '.summary.checks' "$REPORT") system checks at $(et -d "$(jq -r '.generatedAt' "$REPORT")" '+%H:%M') ET.</p>"
  printf '%s' "$out"
}

cmd_print_email() {
  if [[ ! -s "$REPORT" ]]; then
    printf 'no last-report.json in %s; run --check first\n' "$STATE_ROOT" >&2
    exit 1
  fi
  printf '===SUBJECT===\n%s\n' "$(email_subject)"
  printf '===BODY===\n%s\n' "$(email_body)"
  printf '===HTML===\n%s\n' "$(email_html)"
}

# ---------------------------------------------------------------------------
# Mark-sent / fallback
# ---------------------------------------------------------------------------

cmd_mark_sent() {
  if [[ "$FORCE_TEST" != 1 ]]; then
    alerts_record_notified
  fi
  if [[ -f "$PENDING" ]]; then
    rm -f "$PENDING"
  fi
  local tmp="$RUN_STATE.tmp"
  jq -n --arg date "$TODAY" --arg updatedAt "$(et '+%F %T')" \
    --argjson attempts "$(state_attempts_for_today)" \
    '{date: $date, status: "completed", outcome: "alerted",
      attempts: ($attempts + 1), lastError: null, updatedAt: $updatedAt}' \
    >"$tmp" && mv "$tmp" "$RUN_STATE"
  log "email sent; day marked completed (alerted)"
  printf 'Automation Health: send recorded; day marked completed (alerted).\n'
}

cmd_fallback() {
  if [[ -n "$FALLBACK_MESSAGE" || ! -s "$REPORT" ]]; then
    jq -n --arg msg "$FALLBACK_MESSAGE" --arg today "$TODAY" \
      --arg generatedAt "$(et '+%F %T')" \
      '{generatedAt: $generatedAt, today: $today, kind: "report",
        automations: [],
        findings: [{id: "watchdog:crash", severity: "critical",
          title: "The Automation Health check crashed",
          detail: $msg,
          hint: "Inspect ~/.local/state/automation-health/run.log and re-run the runner."}],
        timers: [], mcp: [], system: {}, backups: {},
        summary: {checks: 0, automations: 0, findings: 1, critical: 1,
          warnings: 0},
        undelivered: null}' >"$REPORT"
  fi
  printf '%s\n\n%s\n' "$(email_subject)" "$(email_body)" >"$PENDING"
  logger -t automation-health -p user.err \
    "Automation Health: could not email the alert; wrote $PENDING"
  log "fallback: alert written to PENDING-ALERT.txt and journalled"
  if [[ "$DRY_RUN" != 1 ]]; then
    local prev_last_error=""
    [[ -s "$RUN_STATE" ]] &&
      prev_last_error="$(jq -r '.lastError // ""' "$RUN_STATE" 2>/dev/null)"
    write_state "completed" "failed" "${prev_last_error:-could not email the alert}"
  fi
  printf 'Automation Health: fallback alert written to %s and logged to the journal.\n' \
    "$PENDING"
}

# ---------------------------------------------------------------------------
# Dispatch
# ---------------------------------------------------------------------------

case "$MODE" in
  --guard) cmd_guard ;;
  --check) cmd_check ;;
  --mark-sent) cmd_mark_sent ;;
  --fallback) cmd_fallback ;;
  --print-email) cmd_print_email ;;
esac
