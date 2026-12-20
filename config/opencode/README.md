# OpenCode configuration

This directory holds the global OpenCode configuration: the
`opencode.jsonc`/`opencode.work.jsonc` config variants, global agent
instructions (`AGENTS.md`), agents (`agents/`), commands (`commands/`),
skills (`skills/`), scheduled-run scripts (`scripts/`), and TUI
preferences (`cli.json`).
Provisioning links selected entries into the real `~/.config/opencode/` —
see
[docs/opencode/README.md](../../docs/opencode/README.md) for the hybrid
layout, MCP servers, and credential setup. This README documents the skills
and how a scheduled skill runs.

## Skills

- **`sale-watch`** — daily scan of preferred shops for significant online
  sales; maintains the Sale Watch State note (documented below).
- **`github-security-issues`** — weekly review of GitHub security alerts
  across all non-archived `garretpatten` repos; files and maintains one
  tracking issue per alert (documented below).
- **`cyber-security-brief`** — weekday morning email brief for an
  application security engineer: CVEs, FinTech incidents, product security
  trends, and financial-services regulatory items from the window since
  the previous brief (documented below).
- **`weekly-market-wrap`** — Friday evening market wrap email: weekly
  performance for indexes, commodities, rates, and Bitcoin, plus key
  themes and next week's calendar (documented below).
- **`morning-brief`** — daily Morning Brief email: calendar, due and
  overdue Google Tasks, saint and liturgical observance, weather,
  today-relevant markets, headlines, and top sales (documented below).
- **`personal-reporter`** — daily Personal Reporter digest email:
  notable new developments across sports, North Georgia local news, his
  two schools and BC sports, and his employer nCino, driven by coverage
  rules in a Notes-tree file (documented below).
- **`github-audit`** — monthly audit of all owned GitHub repositories
  against
  [garretpatten/github-standards](https://github.com/garretpatten/github-standards),
  filing one `YYYY-MM-DD Standards Audit` issue per repository with
  findings (documented below).
- **`automation-health`** — daily watchdog that checks every scheduled
  OpenCode automation and the server itself, emailing
  `garret.patten@proton.me` only when something is wrong (documented
  below).
- **`week-ahead`** — Sunday-evening preview of the coming Monday
  through Sunday: calendars, holidays, liturgical highlights, due
  tasks, weather, and heads-up notes, in one email (documented below).
- **`resolve-issue`** — resolve a GitHub issue in the checked-out
  repository: branch off, fix, commit, push, and open a PR.
- **`obsidian-skills`** — pinned submodule of Obsidian-related skills.

## Agents

`agents/note-taker.md` defines Garret's **Note Taker** agent, recreated
from the former Grok Bot. It manages the Obsidian vault at `$HOME/Notes`
and the Notion workspace: general note management on request, plus the
weekly Sunday standards check documented in Scheduled usage below. Its
`permissions` enforce the hard rules — Notion page/database/comment
deletion denied, vault README/AGENTS edits denied, and deleting any
Obsidian note asking — and the Markdown body is the system prompt with
the rest of the rules, the weekly check's fixed steps, and the state
file contract. `scripts/run-note-taker.sh` runs it headlessly for the
`Note Taker standards check` automation, continuing the dedicated
`ses_note_taker` session in the Notes directory — the same session the
OpenCode mobile app can open; sending it one message from the phone
attaches the push callback its failure alert needs (renew it
monthly). Interactively, select the agent in any session.

`agents/github-fixer.md` defines Garret's **GitHub Fixer** agent,
recreated from the Grok Bot "Coder" (its original name). It resolves
GitHub security and quality issues across his repos: the daily
choice-first **Daily Fixes** routine documented in Scheduled usage
below, plus general fixing on request. Its `permissions` enforce the
hard rules — merging, closing issues, touching secrets, deleting a
repo, force-pushing, and pushing to the common default branches all
denied — and the Markdown body is the system prompt with the rest of
the rules, the routine's fixed steps, the after-pick fix flow, and the
state file contract. `scripts/run-github-fixer.sh` runs it headlessly
for the `GitHub Fixer daily fixes` automation, continuing the dedicated
`ses_github_fixer` session in the Projects directory — the session
Garret picks issues in, from the OpenCode mobile app or anywhere.

`agents/gmail-manager.md` defines Garret's **Gmail Manager** agent,
recreated from the former Gmail Manager Grok Bot and taking both Gmail
routines back from the Inbox Manager Grok Bot (now LinkedIn-only). It
manages his Gmail: the weekday recruiter sweep and Friday marketing
cleanup documented in Scheduled usage below, plus general Gmail help on
request. Its `permissions` enforce the hard rules — sending, replying,
and forwarding denied — while allowing the routines' unattended writes
(trash, drafts, labels, and filters after his approval), and the
Markdown body is the system prompt with the rest of the rules, both
routines' fixed steps, the after-approval filter flow, and the state
file contracts. `scripts/run-gmail-recruiter-sweep.sh` and
`scripts/run-gmail-cleanup.sh` run it headlessly for their automations,
continuing the dedicated `ses_gmail_manager` session in the home
directory — the one thread Garret reads reports in, approves Promos
candidates in, and opens from the phone (one message attaches the push
callback; renew monthly). The recruiter reply criteria stay out of this
repo: every sweep reads the private Recruiter Response note in the
vault.

The running daemon discovers agent files when the `agents/` symlink
itself changes (its file watcher cannot see inside the symlink target):
after adding an agent file, replace the symlink —
`ln -sfn "$DOTFILES/config/opencode/agents" ~/.config/opencode/agents`
— or restart the service, so the daemon picks it up.

## Sale Watch

`skills/sale-watch/` replaces the former Sale Watch Grok Bot. Each run
checks every shop listed in the **Monitored Shops** section of the Sale
Watch State note for significant online sales (typically ~25%+ off or major
events, online only) and rewrites that note's **Active Sales** section so it
lists only currently active qualifying sales — one alphabetical
`**Store**:` bullet each — then runs markdownlint against the vault's
`.markdownlint.jsonc`.

The note lives at `$HOME/Notes/Computers/AI/Agents/Sale Watch/Sale Watch
State.md`. Runs edit it as a plain file and never use the Obsidian app.

## GitHub Security Issues

`skills/github-security-issues/` replaces the former GitHub Security Issues
Grok Bot. Each run reviews open code scanning, Dependabot, and secret
scanning alerts on every non-archived `garretpatten` repo and files or
updates one well-scoped issue per alert, keeping the issue set accurate so
alerts are never tracked twice.

Each issue carries the severity, affected file or package, a link to the
alert, concrete remediation steps, and the **earliest fix date** under
Garret's dependency cooldown (his Dec 5, 2026 rule: a minimum release age —
currently 7 days, e.g. `.npmrc` `min-release-age=7` — before a new package
version can be installed; dependency issues always show the date the
recommended version becomes installable). Related Dependabot alerts for the
same package share one issue. Secrets are never quoted in issues — alert
links only — labels come only from labels that already exist in each repo,
and the routine never closes issues, opens PRs, or dismisses alerts; it
files and maintains issues only. Each Monday it also comments on any open
tracking issue whose referenced alerts are now all fixed or dismissed,
saying the alerts are resolved; closing those issues stays with Garret.

## Cyber Security Morning Brief

`skills/cyber-security-brief/` replaces the former Cyber Security Morning
Brief Grok automation. Each weekday run researches the window since the
previous brief with `websearch` (critical/high-severity CVEs and active
exploitation, FinTech breaches and regulatory actions, application and
product security trends, and banking-regulator / PCI SSC /
data-protection guidance), then sends
exactly one email from the connected Gmail account to
`garret.patten@ncino.com` via the Gmail MCP server's `send_message` tool —
a plain-text `body` with short lines plus an `htmlBody` of email-safe HTML
(`<p>`, `<strong>`, `<ul>`, `<li>`), under 350 words, with the subject
`Product security morning brief — <Weekday>, <Date>`.

The Gmail MCP server is machine-local on the home server (see
[docs/opencode/README.md](../../docs/opencode/README.md)); it is not part
of the committed config variants. A failed send is reported once and never
retried in a loop; no replies, forwards, or attachments are ever sent.

## Weekly Market Wrap

`skills/weekly-market-wrap/` replaces the former Weekly Market Wrap Grok
automation. Each Friday-evening run gathers the trading week's
Monday–Friday performance and themes with `websearch` and `webfetch`
(Yahoo Finance, Reuters, CNBC, Morningstar, T. Rowe Price weekly
commentary, CME FedWatch, Freddie Mac PMMS; Bloomberg when accessible),
then sends exactly one email from the connected Gmail account to
`garret.patten@proton.me` via the Gmail MCP server's `send_message` tool —
a plain-text `body` with short lines plus an `htmlBody` of email-safe
HTML, under 500 words, with the subject `Weekly Market Wrap — Week Ended
Friday, <Date>`.

The scoreboard covers the Dow, S&P 500, Nasdaq Composite, Russell 2000,
WTI crude, gold, the U.S. Dollar Index, Bitcoin, VIX, the 2- and 10-year
Treasury yields in basis-point changes, and a 30-year mortgage note from
Freddie Mac; sections follow with key themes, best and worst S&P 500
sectors, next week's calendar, near-term items, and the sources used.
Numbers are never invented: a figure that cannot be verified in the run
is omitted rather than guessed.

## Morning Brief

`skills/morning-brief/` replaces the former "Morning Briefing" and
"Today's Saint" Grok automations. Each run gathers every section itself
with its full tools — never a saved check-only script and never a
check-only report — then sends exactly one email from the connected
Gmail account to `garret.patten@proton.me` via the Gmail MCP server's
`send_message` tool, under 500 words with 24-hour times (ET) and the
subject `Morning Brief — <Weekday>, <Month Day>`:

- **Calendar** (Calendar MCP, read-only): today's events from Garret's
  Personal, Family, and Work calendars plus the subscribed Liturgical
  and US Holidays calendars, and games from the subscribed team
  calendars (New York Giants, New Jersey Devils, Boston College men's
  hockey; USMNT via websearch); Google Tasks items are excluded from
  calendar results.
- **Tasks** (Tasks MCP, read-only): open tasks from the Tasks and
  Systems lists that are overdue or due today.
- **Weather** for Milton, GA 30004.
- **Today's Saint**: a proper observance on the General Roman Calendar
  only — solemnity, feast, or memorial; the section is omitted on a
  feria, and the Today line still names the liturgical day.
- **Financial markets** limited to today-relevant items,
  **Tech/US/World News** one-liners from the last 24 hours, and
  **Top Sales** read from the Sale Watch State note (read-only, ~30%+
  off, top three by discount; a note whose Updated footer is not
  today gets a "Sales list not updated today." line).

The email sections follow that order, led by a Today line (date, feast
or observance, holiday).

It is read-only everywhere except its state file:
`$HOME/.local/state/morning-brief/run-state.json` holds
`{"date", "status": "completed", "updatedAt"}` (ET), written only after
the send
succeeded, so a later same-day fire exits after one line and a failed
send leaves the retry armed without risking a duplicate email.

## Personal Reporter

`skills/personal-reporter/` replaces the former Personal Reporter Grok
Bot. Each evening run builds Garret's digest of notable new developments
since the last digest: sports (Braves, Yankees, Devils, Giants, Hawks,
Chelsea, USMNT, plus Man City, College Football Top 25/CFP, star-level
blockbuster moves, labor news, and Atlanta NHL expansion), local news
(Milton, Alpharetta, Cumming, Roswell, Johns Creek, Woodstock, and the
surrounding North Fulton / Forsyth / Cherokee area), his two schools
(CBA Lincroft NJ and Boston College) and BC sports, and his employer
nCino (NASDAQ: NCNO — products, partnerships, customers, earnings and
guidance, analyst rating changes, and 5%+ NCNO moves).

The rules live in a Notes-tree coverage file the run reads every time
and follows exactly:
`$HOME/Notes/Computers/AI/Agents/Personal Reporter/coverage.md`. The
run researches with `websearch` and `webfetch` (the Grok-era X
connector is gone; NCNO quotes come from stockanalysis.com and Yahoo
Finance), opens every source page to verify its publish date before
including an item, and skips anything already listed in the no-repeat
log `$HOME/Notes/Computers/AI/Agents/Personal Reporter/reported.md`,
which it appends to and trims to ~30 days — HELD entries (considered,
not sent) before the send, REPORTED entries only after the email
actually goes out, so a failed send leaves the retry free to rebuild
the same digest. It never posts, replies, trades, or contacts anyone,
and never touches restaurant reservations.

Delivery is exactly one email from the connected Gmail account to
`garret.patten@proton.me` (plain text plus email-safe HTML, subject
`Personal Reporter — <Weekday>, <Month Day>`, casual, short, no emoji,
no exclamation points, bullets grouped Sports / Local / Schools /
BC Sports / nCino with empty groups omitted, each bullet linking its
source with text rather than a bare URL). A day with nothing new
and notable sends nothing at all.

It is read-only everywhere except the no-repeat log and its state file:
`$HOME/.local/state/personal-reporter/run-state.json` holds
`{"date", "status": "started" | "completed" | "failed",
"completedAt", "lastDigestCompletedAt"}` (ET). A run writes `started`
before working and `completed` — setting `lastDigestCompletedAt` — only
after a successful send or a confirmed nothing-new day, so the 9 PM
retry no-ops once the day is done; a failure sets `failed`, sends
nothing, and leaves `lastDigestCompletedAt` unchanged so the retry
covers the same window.

## Gmail Manager

`agents/gmail-manager.md` (an agent, not a skill — see Agents above)
runs Garret's two Gmail routines through the machine-local Gmail MCP
server, reporting into the dedicated `ses_gmail_manager` session so he
reads one thread for both. It never sends: `send_message`, `reply`, and
`forward` are permission-denied at the agent; everything it writes is a
draft, a label, a trash, or an approved filter.

- **Recruiter sweep** — weekdays at 8:00 AM ET, retries at 9:00 and
  10:00 AM ET. The window is the time since the last completed run (8
  days on a first run). Each run labels real-person recruiter threads
  **Jobs**, scores every recruiter by the private Recruiter Response
  note in the vault (`$HOME/Notes/Computers/AI/Skills/Recruiter
Response.md`, read at the start of every run; an unreadable note
  means a gracious stay-put fallback, flagged in the report), and saves
  one threaded, unsent reply draft per recruiter — decline by default,
  interested or confirm only when every bar in that note clears. A
  thread Garret already answered in gets no new draft; a thread
  holding an unsent draft gets no second draft, and the report notes
  his draft is still waiting. Replies are full and self-contained,
  never pointers to another channel: the LinkedIn half of the old
  routine stays with the Grok Bot, renamed LinkedIn Inbox Manager. The
  report covers each recruiter with the verdict, any flags, the bars
  that decided it, and a Gmail link to the draft.
- **Friday cleanup** — Fridays at 8:30 AM ET, retries at 9:30 and
  10:30 AM ET. Like the sweep, the window is the time since the last
  completed run (8 days on a first run) — the cleanup never pages the
  whole inbox. Each run trashes pure marketing mail that arrived
  inside the window and is still in the inbox, and unsubscribes only
  through one-click HTTPS links (a GET, or an RFC 8058 one-click POST
  via `curl`). Recruiter, security, account,
  receipt, order, and personal mail are never touched; anything
  uncertain is reported, never moved. A marketing sender that sent 2
  or more emails in the last 30 days is listed as a Promos filter
  candidate to approve or deny in the session — filters are created
  only after Garret approves, never unprompted, and denies are
  remembered so they are not re-offered. The report stays silent when
  nothing was trashed, nothing was unsubscribed, and nothing needs a
  decision.

State: `$HOME/.local/state/gmail-recruiter-sweep/` and
`$HOME/.local/state/gmail-cleanup/`, each with the
`{"date", "status", "notes"}` run-state in the canonical shape (written only
after the routine finished, so later same-day fires exit after one
line and a failure leaves the retry armed) plus `history.jsonl`. The
two runners share one lock file (`gmail-manager.lock`) so only one
Gmail Manager run is ever in flight.

## Automation Health

`skills/automation-health/` is the watchdog for the automations above:
nothing watched the OpenCode automations on this server, so a run that
quietly died, a stopped service, or a full disk would only show up as a
missing email. It runs **daily at 11:00 AM ET** (retry 1:00 PM ET) and
emails `garret.patten@proton.me` **only when something is wrong** — a
healthy day sends nothing and calls no model.

It is mostly deterministic: `scripts/automation-health-check.sh` (bash
and jq) does every check and writes its findings to
`~/.local/state/automation-health/last-report.json`; the model's only
jobs are to send the email the checker composed (`--print-email` prints
the exact subject, body, and HTML) through the Gmail MCP server and then
record the send (`--mark-sent`). The model never runs checks or edits
state.

What it checks:

- **Each scheduled automation** — schedule read live from the
  `spec=(...)` array in `provision-automations.sh`, so new automations
  are watched automatically. For the most recent expected day (from the
  cron string plus a 30-minute grace period), it verifies the canonical
  `run-state.json` shape is completed, flags a `failed` status or a
  `completed` state carrying a non-empty `lastError` (the legacy
  final-retry encoding), a `started`
  state that never finished, a missed day, a non-zero runner exit in
  `run.log`, degraded text (re-authorization, missing token, a failed
  failure-alert push), a hung run
  (lock held, no finish line after 90 minutes), and `run.log` over
  50 MB (the runners rotate at 10 MB, so crossing the line means
  rotation itself failed).
  The hung check is a backstop: every runner already caps its
  `opencode run` with a hard timeout, so a wedged model run kills itself
  and logs `run finished (status 124)` long before this check fires — it
  still covers hangs the runner cannot see (for example, a wedged
  checker process before the model is ever invoked).
  When the state file has already moved on to a newer day — the
  watchdog's own guard overwrites it moments before the self-check — the
  expected day is judged from the runner's `run finished` line in
  `run.log` instead, so the in-progress run is never mistaken for a
  failed previous day. An unrecognized state shape is a warning so a new
  automation is never silently unwatched, and a first-seen baseline
  prevents false "missed" alerts the day an automation is provisioned.
- **The service database** — `opencode api
experimental.automation.list` must contain every spec entry with the
  same cron, tz, and command; a missing entry is critical, drift is a
  warning.
- **The OpenCode service** — the daemon must be alive and, ideally,
  supervised. An active `opencode.service` is the healthy case; any
  restart is a warning, three or more critical. An inactive unit with a
  live `opencode serve --service` process is a warning, not an outage:
  OpenCode launches, updates, and `opencode service start` fork the
  daemon outside the unit, automations keep firing, and the finding's
  hint is the reconcile (`opencode service stop && systemctl --user
start opencode.service`). ubuntu-setup-scripts provisions an
  `opencode-reconcile.timer` that applies that reconcile automatically
  every 15 minutes when the machine is quiet, so a live warning means
  the timer has not yet caught up. An inactive unit with no daemon is critical
  — nothing can fire. The `calendar`, `tasks`, `github`, and
  machine-local `gmail` MCP servers must be connected; `gmail` down is
  critical (it is the only email path, including this alert). The MCP
  status is retried three times five seconds apart before anything is
  reported, because a cold service re-establishes MCP connections for
  about a second after an automation fires and one early empty
  `opencode mcp list` read as every server down; output that still
  cannot be parsed is saved to `mcp-raw.txt` in the state directory.
- **The server** — disk (80% warning / 90% or under 5 GiB free critical
  on `/`, `/home`, and every real mounted filesystem including the T7
  Shield while attached), inodes, memory available, swap, out-of-memory
  kills in the kernel journal, pending security updates (judged by how
  many consecutive days the same set has stayed pending, since
  unattended-upgrades should be landing them nightly and a persistent
  set means the update pipeline stalled),
  `/run/reboot-required` age (a file from today's window is expected;
  only over 36 hours means the next window did not reboot), failed
  systemd units, the `reboot-window`, `server-maintenance`,
  `apt-daily-upgrade`, `server-update`, `projects-sync`, `files-sync`,
  and `automation-health-backstop` timers (a timer that has
  never fired is flagged only when it also has no scheduled next
  trigger — a newly provisioned timer with a future first fire is
  healthy), the `server-update.service` last run result, Docker
  containers that should be running, and Tailscale (the only way into
  the box).
- **Obsidian Sync** — the `obsidian-sync.service` user service (Obsidian
  Headless `ob sync --continuous`, provisioned by ubuntu-setup-scripts)
  must be enabled and active, its journal must be free of recent sync
  errors (logged out or encryption password failures, or disconnects
  with no successful sync after the last one — routine reconnects that
  recover stay quiet), and the vault at `~/Notes` must hold no
  `conflicted copy` files — a stopped sync quietly serves Morning
  Brief a stale sales list, strands edits from other devices, and
  maroons the Personal Reporter's no-repeat log.
- **Backups** — backup-manager's `logs/backups-last-run.json`
  (`outcome` or any step `FAILED` is critical; `lastSuccessAt` older
  than 8 days warns, 15 days is critical) and
  `~/.local/state/backup-mount.log` errors newer than the last success.
- **Files Sync** — the weekly Proton Drive → T7 Shield SSD copy job
  (a deterministic systemd user timer provisioned by ubuntu-setup-scripts
  `config/server/files-sync.sh`, not an OpenCode automation, so it is
  watched directly) reports through
  `~/.local/state/files-sync/last-run.json`: a `failed` run is critical,
  `partial` or `skipped` warns, any size conflict warns (the Proton
  version was already downloaded beside the SSD copy with a dated
  suffix), the last success older than 8 days warns and 15 days is
  critical, and a missing result file warns — a fresh install before
  its first Sunday run lands there too.

An alert condition is emailed once, again only if it worsens, plus one
reminder after 3 days if still open. If the last fire of the day cannot
send, the checker writes `PENDING-ALERT.txt` and a journal entry; the
next day's alert includes the undelivered text. On Sundays at 11:00, a
weekly all-clear email lists every automation, timer, and server
headline even when everything is healthy — it is **on by default** and
turned off with one line in `~/.local/state/automation-health/config.json`:

```json
{ "weekly_all_clear": false }
```

The same file carries threshold overrides, `ignore_units`,
`extra_mounts`, and `ignore_automations` (the way to pause watching an
automation without deleting it). The checker is read-only everywhere
except its own state files under
`~/.local/state/automation-health/`; it never restarts services, edits
other automations' state, or reboots anything. Its logic is covered by
`tests/automation-health-test.sh`, which runs it against fixture state
trees with stubbed commands.

The watchdog runs inside the OpenCode daemon it watches, so a dead
daemon could not report itself. `automation-health-backstop.timer` — a
user systemd timer outside the service, installed once per server with
`scripts/provision-automation-backstop.sh` — fires daily at 2:05 PM ET,
after both scheduled fires. If the day is already completed it exits
after one line; if not, it first tries `systemctl --user start
opencode.service` and then re-runs the runner. A still-dead daemon ends
in the fallback path above (`PENDING-ALERT.txt` plus a journal entry),
and the next healthy run delivers the undelivered alert.

## Week Ahead

`skills/week-ahead/` is the Sunday-evening counterpart to the Morning
Brief: it previews the whole coming week (Monday through Sunday) in
one email, so Garret can plan before the week starts. It runs Sundays
at 6:00 PM ET with a 8:00 PM ET retry, and sends exactly one email per
week from the connected Gmail account to `garret.patten@proton.me`
(subject style `Week Ahead — Dec 14–20`, about 500 words, 24-hour ET
times, plain-text plus email-safe HTML).

- **Calendar**: the full Monday-to-Sunday window from the Personal,
  Family, and Work calendars plus the subscribed Liturgical, US
  Holidays, and (if present) Birthdays calendars, and games from the
  subscribed team calendars (New York Giants, New Jersey Devils,
  Boston College men's hockey; USMNT via websearch), each tagged
  `[NFL]`, `[NHL]`, `[NCAA]`, or `[USMNT]` — all-day items
  first, then timed items, multi-day events marked "continues",
  birthdays and anniversaries on their day. Google Tasks items found
  in calendar results are excluded (tasks belong only in Tasks).
- **Week at a glance**: the liturgical season and Sunday, US holidays,
  and Holy Days of Obligation — cross-checked against the USCCB
  calendar (Atlanta governs; moved or lifted obligations come from the
  USCCB source, never from memory). Memorials are left out; the
  Morning Brief covers each day's saint.
- **Tasks**: from the Tasks and Systems lists, uncompleted only —
  Overdue (due before Monday, which includes anything due Sunday that
  is still open), then Due this week by day. Tasks without a due date
  are omitted entirely.
- **Weather — Milton, GA**: the week's outlook from the National
  Weather Service, with any active alerts.
- **Heads-up**: 2 to 4 computed notes — the busiest day, back-to-back
  runs (three or more events within 15 minutes of each other), travel,
  early starts, late events, and prep an event's own title or
  description asks for. Never calendar-conflict warnings and nothing
  about restaurant reservations.

It is read-only everywhere except its state file: no calendar, task,
or note writes anywhere. A source that returns nothing is written as
"None."; a source that fails is named as unavailable, and a failed
Calendar and Tasks together means nothing is sent (the retry tries
again, and the Automation Health watchdog flags the missed Sunday).
The guard is per week: `~/.local/state/week-ahead/run-state.json` holds
`{"date", "weekStart", "status": "completed", "updatedAt"}`, written
only after a
successful send, so the 8:00 PM retry (or an extra manual run) exits
after one line once the preview went out. A run whose prompt contains
the standalone token `[test]` sends a `[Test]`-prefixed preview without
touching the
state.

## Scheduled usage

These skills run headlessly on the home server from OpenCode automations
(shell actions scheduled in the OpenCode service database, outside this
repo). The machine source of truth for the schedule is the `spec=(...)`
array in `scripts/provision-automations.sh`; this section is its human
copy — keep the two in sync. The automations invoke the fixed runner
scripts in this repo through `~/.dotfiles_path` so they keep working
wherever the clone sits.

Every runner shares one scaffolding library, `scripts/run-common.sh`
(sourced by each `run-*.sh`), which invokes the model like this:

```sh
timeout --kill-after=2m "$run_timeout" opencode run \
  --auto --model opencode-go/glm-5.3-flash \
  "@sale-watch Run today's Sale Watch scan."
```

- **Bash-side gate** — a later fire reads the state file itself in bash
  and exits before ever starting a model session once the day (or week)
  is completed, so a retry costs one jq call, not a model run. The same
  gate inside each skill or agent covers manual `opencode run`
  invocations.
- **Post-run verification** — a zero exit attests the CLI, not the work:
  after the model exits, the runner verifies the state file actually
  advanced for today, so a run that no-oped or misfired (an unresolved
  `@skill` mention, a missing state write) is caught immediately and the
  day's later fire retries.
- **Hard cap** — every runner caps its `opencode run` at 30 minutes (60
  for the monthly standards audit, the Note Taker, and the GitHub
  Fixer). A run that hits the cap is killed, logs `run finished
(status 124)`, and releases the runner's flock, so the day's later
  scheduled fire rebuilds instead of skipping behind a hung process;
  the Automation Health watchdog then reports the timed-out day as a
  failed run.
- **Failure push by flag** — the agent runners know which fire is the
  last of the day and say so in the prompt ("This is the final
  scheduled fire for today"); the agent then records the day `failed`
  and sends the failure phone push deterministically, never by reading
  the clock.
- **Log hygiene** — `run.log` rotates at the start of a run past 10 MB
  (one generation back), and the starting/finished line pair is
  guaranteed on every exit path.

- Sale Watch runs every morning: first run at 5:00 AM ET, retry at 7:00
  AM ET.
- GitHub Security Issues runs on Mondays at 5:00 AM, 6:00 AM, and 7:00
  AM ET; the later two fires are retries in case the main run didn't
  finish, and the main run is done before GitHub Fixer's 8 AM Daily
  Fixes.
- GitHub Fixer runs daily at 8:00 AM ET, with 10:00 AM and 12:00 PM ET
  retries; the runner's state gate makes later fires no-ops
  after a completed day, and the final firing's prompt tells the agent
  to record the day failed and send a phone push when
  the day is still incomplete. The run is choice-first: it vets, ranks,
  and reports 3–5 options only — Garret picks in the session, and only
  then does the agent fix and open a PR (never merge).
- GitHub Standards Audit runs the 1st of every month at 6:00 AM ET,
  retry at 8:00 AM ET; the skill's run-state guard keeps the retry from
  doing the audit twice. Instead of printing a findings report, it
  files one `YYYY-MM-DD Standards Audit` issue in each repository with
  findings and closes every repository's previous open audit issue —
  in a now-compliant repo with no new findings, the closing comment
  says the repo is compliant as of the audit date.
- Automation Health runs daily at 11:00 AM ET, retry at 1:00 PM ET;
  silent unless something is wrong (the state guard keeps the retry
  from sending a second email). On Sundays it sends the weekly
  all-clear inventory instead (on by default; `weekly_all_clear:
false` in its config turns it off).
- Automation Health also runs a monthly test on the 15th at 3:00 PM
  ET: one canned `[Test]` alert through the real checker → skill →
  Gmail MCP → mark-sent path, against the isolated test state root,
  proving the alert channel works before a real failure needs it.
  Real state and alert memory are never touched.
- Week Ahead runs Sundays at 6:00 PM ET, retry at 8:00 PM ET; the
  week-keyed state guard (the previewed week's Monday in `weekStart`)
  keeps the retry from sending a second
  preview for the same week.
- Note Taker runs Sundays at 7:00 AM ET, with 9:00 AM and 11:00 AM ET
  retries; the runner's state gate makes later fires no-ops after a
  completed week, and the final firing's prompt tells the agent to
  record the week failed and send a phone push when it is still
  incomplete. This unattended weekly run edits notes across the whole
  vault, so it runs on the full GLM 5.3 model rather than the
  automation flash model.
- Cyber Security Morning Brief runs weekdays at 7:30 AM ET, retry at
  9:30 AM ET; the completion guard keeps the retry from sending a second
  email.
- Weekly Market Wrap runs Fridays at 7:30 PM ET, retry at 9:30 PM ET;
  the completion guard keeps the retry from sending a second email.
- Morning Brief runs daily at 6:00 AM ET (the main run), with an 8:00
  AM ET retry; the runner's state gate keeps a later fire from sending
  a second brief. If Calendar or Tasks fails with an auth error before
  the final fire the skill holds the send, so the retry can still
  deliver a complete brief; on the final fire it degrades and sends
  with the failed section marked unavailable.
- Personal Reporter runs daily at 7:00 PM ET, retry at 9:00 PM ET; the
  completion guard keeps the retry from re-running a finished day, and
  a nothing-new day sends no email at all.
- Gmail Manager runs weekdays at 8:00 AM ET (recruiter sweep), retries
  at 9:00 AM and 10:00 AM ET, and Fridays at 8:30 AM ET (marketing
  cleanup), retries at 9:30 AM and 10:30 AM ET. Both continue the
  `ses_gmail_manager` session; the runner's state gates make later fires
  no-ops after a completed day, the final firing's prompt tells the
  agent to record the day failed and send a phone push when it is
  still incomplete, and the two runners share one cross-lock on top of
  their own state locks so they never overlap. The sweep labels and
  drafts only (never sends); the cleanup is report-only for filters —
  candidates are listed, and filters are created only after Garret
  approves in the session.
- The `@skill` mention loads the skill deterministically for the headless
  run instead of relying on the model noticing its description.
- `--auto` approves the permissions the runs need (read/edit, shell,
  websearch/webfetch); explicitly denied permissions still block.
- Each run prints a brief report to stdout (shops checked / issues filed,
  counts, whether anything changed); the runner tees it into
  `~/.local/state/<automation>/run.log`.

## Provisioning the automations

The automations live only in the OpenCode service database, so a rebuilt
server starts with none. `scripts/provision-automations.sh` recreates
them idempotently over the server API (`opencode api`): it creates
every entry in its spec when missing, replaces same-named entries whose
schedule or command drifted, and leaves every other automation alone.
It needs the
OpenCode background service up; on the home server that service runs
under a systemd user unit (`opencode.service`) provisioned by
ubuntu-setup-scripts (`config/server/opencode-service.sh`), so it
survives the daily reboot window without a login session.

## Adding a new automation

The pieces a new scheduled automation needs, in order:

1. **A skill** at `skills/<name>/SKILL.md` (or an agent at
   `agents/<name>.md`): the workflow and guardrails, written against the
   canonical state contract — gate on `status: completed` for the judged
   day, write `completed` only after the work succeeded, and write
   `failed` with `lastError` only on the final scheduled fire. Shared
   prose (calendars, tasks, weather, email format) lives in
   `references/brief-gathering.md` — reference it instead of copying it.
2. **A runner** at `scripts/run-<name>.sh`: a thin wrapper that sources
   `run-common.sh` and calls `automation_run`, defining the config
   variables the library documents (`state_dir`, `run_name`, `skill` or
   `agent`/`session`, `prompt`, `run_timeout`, and optionally
   `final_fire`, `shared_lock`, `gate_jq`/`verify_jq`, `model`, or an
   `automation_precheck` override). Keep the `state_dir=` line bare —
   the watchdog greps it to find the state file.
3. **A spec line** in `provision-automations.sh`
   (`name|cron|tz|runner`) plus a matching bullet in this README's
   Scheduled usage (the human copy of the spec). Run the script to
   create the automation in the service database; on the home server,
   re-link the `skills/` or `agents/` symlink (`ln -sfn …
~/.config/opencode/<dir>`) so the running daemon picks up the new
   files.
4. **Machine-local state**: nothing to build — the canonical contract
   covers it. Document any extra field (like `weekStart` or `outcome`)
   in the Machine-local state section below.

The watchdog picks the new automation up automatically from the spec,
and its first-seen baseline keeps it quiet until its first expected run
completes. After touching the checker itself, run
`tests/automation-health-test.sh` from the repository root; after
touching shell scripts, mirror CI locally (shellcheck, shfmt — the
`.editorconfig` carries the 2-space shell style).

## Machine-local state

Every automation writes the same canonical run-state contract to
`$HOME/.local/state/<automation>/run-state.json`:

```json
{
  "date": "<scheduled ET day, YYYY-MM-DD>",
  "status": "started" | "completed" | "failed",
  "attempts": "<count, when the automation tracks retries>",
  "lastError": "<why a run failed, or null>",
  "updatedAt": "<ISO 8601 ET timestamp>"
}
```

- `started` — a run in progress or a retry armed (the multi-fire flows
  write it before work begins, incrementing `attempts`).
- `completed` — the day's work finished successfully. The email skills
  write it only after the send succeeded, so a failed send leaves the
  retry armed without risking a duplicate email.
- `failed` — the day closed after its final attempt failed, with
  `lastError` carrying why; the watchdog reports it. (A `completed`
  state carrying a non-empty `lastError` is the same verdict — the
  legacy encoding before the contract was unified.)

The `date` key is the automation's judged day: today for the dailies
and weekday routines, this Sunday for Note Taker and Week Ahead (Week
Ahead also writes the previewed week's Monday in `weekStart`), the
Friday for the Weekly Market Wrap plus that trading week's Monday in
`weekStart`, so an off-schedule run can never re-send the same week's
wrap. The Automation Health runner's own state adds `outcome` (`ok`
for a silent healthy day, `alerted` for an emailed one, `failed` when
the fallback ran); Personal Reporter adds `completedAt` and
`lastDigestCompletedAt`, the window anchor its retry semantics depend
on; the three agents add `notes` and append the same record to
`history.jsonl` alongside the state file; the Gmail cleanup also keeps
`denied.jsonl`, the remember-list of Promos candidates Garret denied
so they are not re-offered.

A missing file, an older date, or any other status counts as not
completed, in both the runner's bash-side gate and each skill's own
gate — the two gates read the same contract, so a scheduled retry
no-ops in bash once the day is done and a manual `opencode run` is
still safe. An unrecognized shape is a watchdog warning: a new or
drifted automation must never end up silently unwatched.

The watchdog keeps the rest of its workspace in
`$HOME/.local/state/automation-health/` (override with
`AUTOMATION_HEALTH_STATE_ROOT` for tests): `alerts.json` is its memory
between days — the first-seen baseline per automation, open findings
with `lastNotified` (recorded by `--mark-sent` from `last-report.json`
after each send, which is what makes the alert-once,
escalate-on-worsen, remind-after-3-days rules actually hold), cleared
findings, and the security-update pending streak. `last-report.json`
is the single input to the alert email; `PENDING-ALERT.txt` holds an
alert that could not be emailed until a successful send deletes it;
`config.json` (optional) carries `weekly_all_clear`, threshold
overrides, and the ignore lists.

All of these files are machine-local state that provisioning never
touches: the synced note and the GitHub issues are shared, the schedule
state is not.
