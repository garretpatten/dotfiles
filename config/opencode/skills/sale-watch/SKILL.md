---
name: Sale Watch
description: Run the daily Sale Watch scan — check every Monitored Shop in the Sale Watch State note for significant online sales (~25%+ off or major events), bring its Active Sales section current, and report briefly. Use for the scheduled morning scan or any request to check preferred stores for sales or update Sale Watch State.
---

# Sale Watch

Daily scan of the preferred shops listed in the Sale Watch State note and
maintenance of its Active Sales section. The note is the single source of
truth: its Monitored Shops section drives the scan, and its Active Sales
section is the only output. This skill replaces the former Sale Watch Grok
Bot.

Timezone: America/New_York — compute every date in ET.

## Workflow

1. **Compute today's date in ET** for the steps below:

   ```sh
   TZ='America/New_York' date '+%F'
   ```

   Keep the result as `TODAY` (for example `2026-12-06`).

2. **Completion guard.** Read `$HOME/.local/state/sale-watch/run-state.json`.
   If it parses, holds `TODAY` in `date` with `status` `completed`,
   today's scan already finished: reply with the single line "Sale
   Watch: today's scan already completed; nothing to do." and stop —
   touch nothing. A missing file, unparsable content, an older date, or
   any other status counts as not completed.

3. **Read the note** as a plain file at
   `$HOME/Notes/Computers/AI/Agents/Sale Watch/Sale Watch State.md`. Never
   use the Obsidian app or the obsidian CLI — plain file edits only. Read
   the Monitored Shops list exactly as written; those shops, and no others,
   drive the scan.

4. **Scan every shop on the list**, not only shops that already have an
   entry. Use `websearch` plus `webfetch` on each store's official sale,
   clearance, and promotional pages. Shops with existing entries need their
   listed sale verified as still active or removed as expired; shops without
   entries need a fresh check. Recent public X posts are best effort only —
   fetches to x.com often fail, and a failed fetch is not an error.

5. **Apply the qualification rules.** A qualifying sale is typically
   approximately 25% or more off, with exceptions for major events such as
   Black Friday, semi-annual sales, warehouse sales, and notable clearance
   events. Online only — no in-store or outlet-only promotions. J.Crew
   Factory promotions do not count as J.Crew. Vuori's standing End of
   Season section is not treated as a new event. Shodan.io membership
   sales, especially lifetime membership, count. The note is
   deliberately the wider candidate list: the Morning Brief
   re-filters it to about 30% off or more for its top three, so a sale
   between the two thresholds stays listed here without ever reaching
   the brief.

6. **Rewrite the Active Sales section** so it shows only currently active
   qualifying sales, one bullet per live sale, alphabetical by store:

   ```markdown
   - **Store**: discount percentage or description, promo code if any, end
     date if known. [Shop](https://example.com)
   ```

   Remove expired or no-longer-active sales, update changed ones, and add
   new ones. Never append history: the section always shows only active
   sales. Keep everything else in the note exactly as it is — frontmatter,
   title heading, Description line, Monitored Shops section, the
   `#ai #lists` tag line, and the vault's four-space list indentation.

7. **Refresh the italic Updated footer** under Active Sales with today's
   date (`TZ='America/New_York' date '+%B %-d, %Y'`), keeping the existing
   format and trailing sentence: _Updated \<Month\> \<day\>, \<year\> (ET).
   Only currently active qualifying online sales shown._ The footer is
   informational note content, not a completion marker — the state file in
   step 9 is.

8. **Lint the note** and fix every error until it passes:

   ```sh
   npx markdownlint-cli2 \
     "$HOME/Notes/Computers/AI/Agents/Sale Watch/Sale Watch State.md"
   ```

   markdownlint-cli2 discovers the vault's `.markdownlint.jsonc` from
   the note's own directory, so no `--config` flag is needed.

9. **Mark the day complete**: write exactly the following JSON to
   `$HOME/.local/state/sale-watch/run-state.json`, creating the directory
   if it does not exist:

   ```json
   { "date": "<TODAY>", "status": "completed", "updatedAt": "<ISO 8601 ET now>" }
   ```

   Write it only after steps 4 through 8 all succeeded. If anything failed,
   leave the file unwritten so the scheduled retry still runs.

10. **Report briefly.** End with a short summary: shops checked, how many
    active sales are listed, whether the list changed (added, removed, or
    updated entries), and the note path. Never paste the full list into the
    report.

## Guardrails

- Do not send email, call Gmail, or create drafts. Never buy anything.
- Do not touch the Notion page "Sale Watch"; it is no longer part of this
  routine.
- Edit no files other than the state note and the state file, and never
  edit `.obsidian/` or `.trash/` in the vault.
