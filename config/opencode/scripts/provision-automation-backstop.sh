#!/usr/bin/env bash
# Install the Automation Health backstop as a user systemd unit + timer.
# The backstop must exist outside opencode.service: a dead daemon cannot
# report itself, and without this timer nothing else would notice until
# the next reboot. Idempotent: rewrites both unit files (the ExecStart
# path is baked from ~/.dotfiles_path, like the setup-scripts units),
# reloads the daemon, and enables the timer. Safe to re-run after moving
# the clone or editing the script.
set -euo pipefail

if ! command -v systemctl >/dev/null 2>&1; then
  echo "systemctl not found; nothing to do" >&2
  exit 0
fi

dotfiles_dir="$(cat "$HOME/.dotfiles_path" 2>/dev/null || echo "$HOME/Projects/dotfiles")"
backstop="$dotfiles_dir/config/opencode/scripts/automation-health-backstop.sh"
units_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

if [[ ! -f "$backstop" ]]; then
  echo "backstop script missing: $backstop" >&2
  exit 1
fi
chmod 755 "$backstop"

mkdir -p "$units_dir"
cat >"$units_dir/automation-health-backstop.service" <<EOF
[Unit]
Description=Automation Health backstop (independent of opencode.service)

[Service]
Type=oneshot
ExecStart=$backstop
TimeoutStartSec=15min
EOF

cat >"$units_dir/automation-health-backstop.timer" <<EOF
[Unit]
Description=Daily Automation Health backstop (after both scheduled fires)

[Timer]
# 14:05 America/New_York, after the 13:00 ET retry fire and its
# 30-minute grace window. Persistent catches a missed fire after downtime.
OnCalendar=*-*-* 14:05:00 America/New_York
Persistent=true

[Install]
WantedBy=timers.target
EOF

systemctl --user daemon-reload
systemctl --user enable --now automation-health-backstop.timer
echo "installed automation-health-backstop.timer (next fire: $(systemctl --user show automation-health-backstop.timer -p NextElapseUSecRealtime --value))"
