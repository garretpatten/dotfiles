# apt snapshot cooldown kit

Holds apt on the official Ubuntu archive as it was 7 days ago, so packages
younger than the cooldown never reach `apt`, `apt-get`, or
`unattended-upgrades`. Uses the official Ubuntu Snapshot Service
([snapshot.ubuntu.com]), not a third-party mirror. Covers the main archive
including the security pocket; repositories without snapshot support
(vendor repos, ESM) stay live, and PPAs pay only one extra small InRelease
fetch through their snapshot endpoint while serving indexes live.

[snapshot.ubuntu.com]: https://snapshot.ubuntu.com/

## How the pin works

The script writes `APT::Snapshot "<id>"` to
`/etc/apt/apt.conf.d/99-cooldown-snapshot` (now minus 7 days, noon UTC).
With the pin active, apt serves every main-archive index fetch from
`https://snapshot.ubuntu.com/ubuntu/<id>/...` regardless of which mirror is
configured in `ubuntu.sources` — the remap is done by the archive's
`Origin: Ubuntu`, so a fast mirror changes the live-mode fallback only.

A per-source `Snapshot:` field in `ubuntu.sources` is **not** viable here:
apt requires the archive itself to advertise snapshot support in its
Release metadata, which the Ubuntu archive does not, and the entry fails
with `E: Snapshots not supported`. The global config file is the supported
mechanism, which is why the script maintains one instead.

## Files

- `apt-cooldown-snapshot` — root-owned script; rolls the pin, refreshes
  indexes, and runs the circuit breaker described below.
- `apt-cooldown-snapshot.service` — oneshot unit wrapping the script.
- `apt-cooldown-snapshot.timer` — daily at 04:45 with 15 minutes of jitter,
  ahead of the unattended-upgrades window.

## Circuit breaker

snapshot.ubuntu.com has a documented history of intermittent
404/500/502/503 (Canonical support threads, Mozilla build bugs, Ubuntu bug
2173074). While the pin is active a stalled service stalls every Ubuntu
index refresh — including unattended-upgrades, so security updates would
silently wait forever. The script bounds that:

- **State** lives in `/var/lib/apt-cooldown-snapshot/`: `last-sync`
  (touched on every clean index sync), `last-attempt` (touched on every
  run), and `breaker` (present while the breaker is tripped, with its
  mtime marking the first trip).
- **Trip**: if there has been no clean sync for 5 days (`STALL_LIMIT_DAYS`)
  _and_ a direct probe of the snapshot service fails, the pin is removed
  and the script refreshes indexes from the live mirror. Security updates
  resume at full mirror speed.
- **Recover**: on each later run a successful probe re-pins to the current
  7-day-old id; the next clean sync refreshes `last-sync`.
- **Fresh installs**: before the first-ever clean sync, the breaker judges
  by `last-attempt` instead, so a dead service cannot pin a new machine to
  nothing indefinitely.

Automation Health's `check_cooldown` (in
`config/opencode/scripts/automation-health-check.sh`) emails a warning when
the sync marker goes 2 days stale, a critical when it is 5+ days stale with
the pin still active, and a warning whenever the breaker is tripped — day
one of a Canonical outage arrives as email, not as an unexplained hang.
That watchdog runs only where Automation Health is scheduled (the home
server); a machine running just this kit, like the laptop, gets no email
and relies on the breaker alone, which is self-healing and needs no
watchdog to be safe.

## Installation

```sh
install -m 755 apt-cooldown-snapshot /usr/local/sbin/
install -m 644 apt-cooldown-snapshot.service /etc/systemd/system/
install -m 644 apt-cooldown-snapshot.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now apt-cooldown-snapshot.timer
```

The first run performs the initial roll and `apt-get update`; the next
upgrade pulls the accumulated 7-day backlog.

## Notes

- Index refreshes are bounded — per-request connect/stall timeouts, three
  retries, and a hard cap on the whole `apt-get update` — so a wedged fetch
  cannot hold the apt lists lock indefinitely.
- Requires Ubuntu 24.04+ `apt` with snapshot support.
- Opt out for a single command with `apt install <pkg> --snapshot <id>`, or
  remove `/etc/apt/apt.conf.d/99-cooldown-snapshot` to disable the cooldown
  until the next timer fire rewrites it.
- Interactive updates should not hang on a degraded service either: the
  `update` alias in `config/zsh/ubuntu.zsh` bounds its `apt update` stage
  (`Acquire::Retries=1`, 20 s timeouts), so a failing snapshot service
  costs seconds and apt proceeds on the last-good — still 7-days-old —
  indexes.
