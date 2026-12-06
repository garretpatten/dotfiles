# OpenCode configuration

This directory holds the global OpenCode configuration: the
`opencode.jsonc`/`opencode.work.jsonc` config variants, global agent
instructions (`AGENTS.md`), commands (`commands/`), skills (`skills/`), and
TUI preferences (`cli.json`). Provisioning links selected entries into the
real `~/.config/opencode/` — see
[docs/opencode/README.md](../../docs/opencode/README.md) for the hybrid
layout, MCP servers, and credential setup. This README documents the skills
and how a scheduled skill runs.

## Skills

- **`sale-watch`** — daily scan of preferred shops for significant online
  sales; maintains the Sale Watch State note (documented below).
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

## Scheduled usage

The scan runs on the home server from a timer (cron/systemd, configured on
the server, outside this repo) twice each morning with:

```sh
opencode run --auto "@sale-watch run today's sale watch scan"
```

- First run around 9:30 AM ET, retry around 11:30 AM ET (flexible ±15
  minutes).
- The `@sale-watch` mention loads the skill deterministically for the
  headless run instead of relying on the model noticing its description.
- `--auto` approves the permissions the run needs (read/edit, shell,
  websearch/webfetch); explicitly denied permissions still block.
- Each run prints a brief report to stdout (shops checked, active-sale
  count, whether anything changed); capture or mail it as desired.

## Machine-local state

A successful run writes `$HOME/.local/state/sale-watch/run-state.json`
containing `{"last_completed": "<YYYY-MM-DD>"}` (ET). A run whose date is
already recorded exits after one line, so the scheduled retry no-ops when
the morning run finished. Any failure before the note update and lint pass
leaves the file unwritten, keeping the retry armed. The file is
machine-local state that provisioning never touches: the synced note is
shared across machines, the schedule state is not.
