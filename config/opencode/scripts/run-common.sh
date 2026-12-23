#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2016  # the sourcing runner assigns the config vars; the jq filters keep their $vars literal
# Shared scaffolding for the scheduled-run runners. Sourced — never
# executed directly — by each run-*.sh, which defines these variables
# before sourcing (all but the first two optional):
#
#   state_dir    the automation's state directory; also kept as a bare
#                literal `state_dir=` line in the runner because the
#                Automation Health checker greps it to find the state file
#   run_name     human name used in every log line ("Sale Watch")
#   skill        @skill mention, verified to exist before the run starts
#   agent        agent name (--agent), verified to exist first
#   session      session id (--session) for runners continuing a
#                dedicated session (agent or skill)
#   prompt       the prompt handed to `opencode run`
#   model        per-runner model override (default: the flash automation
#                model below)
#   run_timeout  seconds for the hard cap (default 1800)
#   final_fire   "HH:MM" ET: at/after it the runner appends the
#                final-fire sentence to the prompt, so the model's
#                final-fire behavior (degrade the send, record the day
#                failed, send the failure push) keys off a deterministic
#                flag instead of reading the clock
#   shared_lock  optional extra lock path, also held for the whole run so
#                sibling routines never overlap
#   gate_jq      jq filter for the bash-side completion gate, evaluated
#                with $today / $tomorrow / $monday bound; default: the
#                canonical completed-today state
#   verify_jq    jq filter for the post-run state check; default: the
#                canonical completed-or-failed-today state
#
# Every automation writes the canonical run-state contract (see
# ../README.md, Machine-local state):
#   {"date": "<scheduled ET day>", "status": "started" | "completed" |
#    "failed", "attempts": N, "lastError": "...", "updatedAt": "..."}
# with per-automation extras (weekStart, outcome, lastDigestCompletedAt,
# notes) allowed; the gate and the post-run check below read it.
#
# A runner may also override `automation_precheck` (default: no-op) to
# fail fast on missing prerequisites before the model is invoked.

# The model every automation runs on unless a runner overrides it.
AUTOMATION_MODEL="opencode-go/glm-5.3-flash"

# Default gate/verify filters for the canonical state contract.
GATE_COMPLETED='.date == $today and .status == "completed"'
VERIFY_ADVANCED='.date == $today and (.status == "completed" or .status == "failed")'

automation_dotfiles_dir() {
  local p
  p="$(cat "$HOME/.dotfiles_path" 2>/dev/null || true)"
  [[ -n "$p" ]] || p="$HOME/Projects/dotfiles"
  printf '%s\n' "$p"
}

automation_precheck() { :; }

automation_log() { # one ET-stamped line to the runner's run.log
  printf '[%s] %s\n' "$(TZ='America/New_York' date '+%F %T %z')" "$*" \
    >>"$log_file"
}

automation_run() {
  log_file="$state_dir/run.log"
  mkdir -p "$state_dir"

  # Prefer PATH; fall back to the standard install location for minimal
  # automation shells.
  if ! command -v opencode >/dev/null 2>&1; then
    PATH="$HOME/.opencode/bin:$PATH"
  fi

  # Rotate the append-only transcript at the start of a run so it cannot
  # grow forever; one generation back is enough for debugging.
  local log_size
  log_size="$(stat -c %s "$log_file" 2>/dev/null || echo 0)"
  if ((log_size > 10 * 1024 * 1024)); then
    mv -f "$log_file" "$log_file.1"
  fi

  # One run at a time per automation (fd 9); an optional shared lock
  # (fd 8) also keeps sibling routines from overlapping.
  exec 9>"$state_dir/run.lock"
  if ! flock -n 9; then
    automation_log "another $run_name run is already in progress; skipping"
    exit 0
  fi
  if [[ -n "${shared_lock:-}" ]]; then
    exec 8>"$shared_lock"
    if ! flock -n 8; then
      automation_log "another $run_name run holds the shared lock; skipping"
      exit 0
    fi
  fi

  # Neutral working directory: skills and agents are global, so no
  # project-local config or permissions interfere.
  cd "$HOME"

  printf '\n' >>"$log_file"
  automation_log "$run_name run starting"

  # Guarantee the paired finish line on every exit path (a set -e abort
  # included): the trap logs the real exit status unless a path already
  # logged its own variant line.
  local __plain_finish=1
  trap 'rc=$?; [[ "$__plain_finish" == 1 ]] &&
    automation_log "$run_name run finished (status $rc)"' EXIT

  local today dow tomorrow monday
  today="$(TZ='America/New_York' date '+%F')"
  dow="$(TZ='America/New_York' date -d "$today" '+%u')" # 1 Mon .. 7 Sun
  tomorrow="$(TZ='America/New_York' date -d "$today + 1 day" '+%F')"
  monday="$(TZ='America/New_York' date -d "$today $((dow - 1)) days ago" '+%F')"

  # Bash-side completion gate: a later fire that finds the day completed
  # exits before ever starting a model session. The same gate inside the
  # skill or agent covers manual `opencode run` invocations.
  if [[ -s "$state_dir/run-state.json" ]] && jq -e \
    --arg today "$today" --arg tomorrow "$tomorrow" --arg monday "$monday" \
    "${gate_jq:-$GATE_COMPLETED}" "$state_dir/run-state.json" >/dev/null 2>&1; then
    automation_log "$run_name run finished (status 0): already completed today"
    __plain_finish=0
    exit 0
  fi

  # The model is only invoked when its target exists: a missing skill or
  # agent file (a stale clone, a rename) fails fast in bash instead of
  # silently degrading into a plain chat session.
  local dotfiles_dir opencode_args=()
  dotfiles_dir="$(automation_dotfiles_dir)"
  if [[ -n "${skill:-}" ]] &&
    [[ ! -f "$dotfiles_dir/config/opencode/skills/$skill/SKILL.md" ]]; then
    automation_log "$run_name: skill file missing: $dotfiles_dir/config/opencode/skills/$skill/SKILL.md; not running"
    exit 1
  fi
  if [[ -n "${agent:-}" ]] &&
    [[ ! -f "$dotfiles_dir/config/opencode/agents/$agent.md" ]]; then
    automation_log "$run_name: agent file missing: $dotfiles_dir/config/opencode/agents/$agent.md; not running"
    exit 1
  fi
  [[ -n "${agent:-}" ]] && opencode_args+=(--agent "$agent")
  [[ -n "${session:-}" ]] && opencode_args+=(--session "$session")

  # The runner knows which fire is the last of the day; the model's
  # final-fire behavior keys off this sentence, not the clock.
  local full_prompt="$prompt"
  if [[ -n "${final_fire:-}" ]]; then
    local ff_hh ff_mm now_min
    ff_hh="${final_fire%%:*}"
    ff_mm="${final_fire#*:}"
    now_min=$((10#$(TZ='America/New_York' date '+%H') * 60 + \
    10#$(TZ='America/New_York' date '+%M')))
    if ((now_min >= 10#$ff_hh * 60 + 10#$ff_mm)); then
      full_prompt="$prompt This is the final scheduled fire for today."
    fi
  fi

  automation_precheck

  # Hard cap: a wedged run must die so the flock releases and the day's
  # later fire can retry; the watchdog only alerts, it never kills
  # (2026-12-17: a 06:00 Morning Brief fire hung at the send step for
  # ~70 minutes before the cap existed).
  set +e
  timeout --kill-after=2m "${run_timeout:-1800}" opencode run --auto \
    --model "${model:-$AUTOMATION_MODEL}" "${opencode_args[@]}" \
    "$full_prompt" 2>&1 | tee -a "$log_file"
  status=("${PIPESTATUS[@]}")
  set -e
  # The model's own exit decides the run's status; a failed log write
  # (tee) must not turn a successful run into a failed one.

  # A zero exit attests the CLI, not the work: the state file must exist
  # and have advanced for today, so a run that no-oped or misfired is
  # caught now, while the day's later fire can still retry.
  if [[ "${status[0]}" == 0 ]]; then
    if [[ ! -s "$state_dir/run-state.json" ]]; then
      automation_log "$run_name: model exited 0 but did not write the state file"
      status=(1)
    elif ! jq -e \
      --arg today "$today" --arg tomorrow "$tomorrow" --arg monday "$monday" \
      "${verify_jq:-$VERIFY_ADVANCED}" "$state_dir/run-state.json" >/dev/null 2>&1; then
      automation_log "$run_name: model exited 0 but the state file did not advance for today"
      status=(1)
    fi
  fi
  exit "${status[0]}"
}
