# OpenCode configuration

This directory holds the global OpenCode configuration: the
`opencode.jsonc`/`opencode.work.jsonc` config variants, global agent
instructions (`AGENTS.md`), commands (`commands/`), skills (`skills/`),
scheduled-run scripts (`scripts/`), and TUI preferences (`cli.json`).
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
  trends, and financial-services regulatory items from the past 24 hours
  (documented below).
- **`weekly-market-wrap`** — Friday evening market wrap email: weekly
  performance for indexes, commodities, rates, and Bitcoin, plus key
  themes and next week's calendar (documented below).
- **`github-audit`** — audit all owned GitHub repositories against
  [garretpatten/github-standards](https://github.com/garretpatten/github-standards).
- **`resolve-issue`** — resolve a GitHub issue in the checked-out
  repository: branch off, fix, commit, push, and open a PR.
- **`obsidian-skills`** — pinned submodule of Obsidian-related skills.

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
files and maintains issues only.

## Cyber Security Morning Brief

`skills/cyber-security-brief/` replaces the former Cyber Security Morning
Brief Grok automation. Each weekday run researches the past 24 hours with
`websearch` (critical/high-severity CVEs and active exploitation, FinTech
breaches and regulatory actions, application and product security trends,
and banking-regulator / PCI SSC / data-protection guidance), then sends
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

## Scheduled usage

These skills run headlessly on the home server from OpenCode automations
(shell actions scheduled in the OpenCode service database, outside this
repo). The fixed runner scripts live in this repo at `scripts/`; the
automations invoke them through `~/.dotfiles_path` so they keep working
wherever the clone sits. Each runner invokes its skill with:

```sh
opencode run --auto --model opencode-go/glm-5.3-flash \
  "@sale-watch Run today's Sale Watch scan."
```

- Sale Watch runs every morning: first run at 5:00 AM ET, retry at 7:00
  AM ET.
- GitHub Security Issues runs on Mondays at 6:00 AM, 8:00 AM, and 10:00
  AM ET; the later two fires are retries in case the main run didn't
  finish.
- Cyber Security Morning Brief runs weekdays at 7:30 AM ET, retry at
  9:30 AM ET; the completion guard keeps the retry from sending a second
  email.
- Weekly Market Wrap runs Fridays at 7:30 PM ET, retry at 9:30 PM ET;
  the completion guard keeps the retry from sending a second email.
- The `@skill` mention loads the skill deterministically for the headless
  run instead of relying on the model noticing its description.
- `--auto` approves the permissions the runs need (read/edit, shell,
  websearch/webfetch); explicitly denied permissions still block.
- Each run prints a brief report to stdout (shops checked / issues filed,
  counts, whether anything changed); the runner tees it into
  `~/.local/state/<automation>/run.log`.

## Machine-local state

Sale Watch writes `$HOME/.local/state/sale-watch/run-state.json`
containing `{"last_completed": "<YYYY-MM-DD>"}` (ET). A run whose date is
already recorded exits after one line, so the scheduled retry no-ops when
the morning run finished. Any failure before the note update and lint pass
leaves the file unwritten, keeping the retry armed.

GitHub Security Issues writes
`$HOME/.local/state/github-security/run-state.json` holding
`{"date", "status": "started" | "completed", "attempts", "lastError",
"updatedAt"}` (ET). A run writes `started` (with `attempts` incremented)
before working and `completed` only after its report — or after a silent
no-op. A later same-day fire that sees `completed` exits after one line;
a failure keeps `started` and records `lastError`, arming the next retry.
On the last fire (three or more attempts) a still-failing run reports the
failure once, then marks `completed` with `lastError` kept so nothing
else fires that day.

Cyber Security Morning Brief writes
`$HOME/.local/state/cyber-security-brief/run-state.json` containing
`{"last_completed": "<YYYY-MM-DD>"}` (ET), written only after the email
send succeeded. A run whose date is already recorded exits after one
line, so the 9:30 AM retry no-ops once the 7:30 AM run sent the brief; a
failed send leaves the file unwritten, keeping the retry armed without
risking a duplicate email.

Weekly Market Wrap writes
`$HOME/.local/state/weekly-market-wrap/run-state.json` with the same
shape, written only after the Friday send succeeded; the 9:30 PM retry
no-ops once the 7:30 PM run sent the wrap.

All four files are machine-local state that provisioning never touches:
the synced note and the GitHub issues are shared, the schedule state is
not.
