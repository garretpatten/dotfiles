#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # the config vars below feed the sourced run-common.sh
# Note Taker weekly runner — invokes the note-taker agent headlessly.
# Lives in this repo; the OpenCode automation references it through
# ~/.dotfiles_path. The runner's state gate makes later Sunday fires
# no-ops after a completed week, and the final-fire flag makes the
# failure push deterministic (the agent's prompt, not the agent's clock,
# decides when to alert).
#
# Every fire continues the dedicated ses_note_taker session, created in
# the Notes directory. Garret opens it in the OpenCode mobile app and
# sends one message from the phone, which attaches the push callback
# the failure alert needs (it expires after 30 days; message the session
# from the phone again to renew).
#
# Model: this unattended weekly run edits notes across the whole vault
# unreviewed, so it runs on the full GLM 5.3 model rather than the
# automation flash model.
set -euo pipefail

state_dir="$HOME/.local/state/note-taker"
run_name="Note Taker"
agent="note-taker"
session="ses_note_taker"
model="opencode-go/glm-5.3"
prompt="Scheduled Note Taker run. Run this Sunday's weekly knowledge base standards check of the Obsidian vault and the Notion workspace exactly as your instructions specify."
run_timeout=3600
final_fire="11:00"

source "$(dirname "$(readlink -f "$0")")/run-common.sh"
automation_run
