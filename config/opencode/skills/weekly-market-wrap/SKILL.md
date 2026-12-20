---
name: Weekly Market Wrap
description: Run the Friday Weekly Market Wrap — gather the trading week's Monday–Friday performance and key themes from reliable sources (Yahoo Finance, Reuters, CNBC, Morningstar, T. Rowe Price, CME FedWatch, Freddie Mac), then send exactly one HTML-formatted email from the connected Gmail account to garret.patten@proton.me. Use for the scheduled Friday evening run or any request to send the market wrap.
---

# Weekly Market Wrap

Weekly market wrap email for the trading week that just ended on Friday,
covering Monday through Friday of the current week. Neutral, factual, and
concise. This skill replaces the former Weekly Market Wrap Grok
automation.

Timezone: America/New_York — compute every date in ET, including the
Monday–Friday window and next week's calendar days.
Recipient: `garret.patten@proton.me`, from the connected Gmail account.
Sending happens only through the Gmail MCP server's `send_message` tool.

## Workflow

1. **Compute today's date in ET** for the steps below:

   ```sh
   TZ='America/New_York' date '+%F'
   ```

   Keep the result as `TODAY` — the Friday the wrap covers. Derive the
   week's MONDAY (the Monday of this week), and next week's Monday
   through Friday dates for the calendar section.

2. **Completion guard.** Read
   `$HOME/.local/state/weekly-market-wrap/run-state.json`. If it
   parses, holds this week's MONDAY in `weekStart` with `status`
   `completed`, this week's wrap already went out: reply with the
   single line "Weekly Market Wrap: this week's wrap already sent;
   nothing to do." and stop — send nothing, touch nothing. A missing
   file, unparsable content, another week, or any other status counts
   as not completed, so an off-schedule run can never re-send the same
   week's wrap.

3. **Research Monday through Friday of the current week** with
   `websearch` plus `webfetch` on reliable sources: Yahoo Finance,
   Reuters, CNBC, Morningstar, T. Rowe Price weekly market commentary,
   CME FedWatch for rate expectations, and Freddie Mac for the 30-year
   mortgage rate; use Bloomberg when accessible and skip it when not.
   Gather closing levels and weekly percentage changes for the full
   scoreboard, the week's main drivers, S&P 500 sector performance, and
   next week's data releases, earnings, and events with times when
   known.

   Use only verified current data from this run. Never invent or
   approximate a number: if a figure cannot be verified, omit it (or
   mark it unavailable in the prose) rather than guessing. Attribute
   every section to the sources actually used.

4. **Write the wrap.** Keep the entire email body under 500 words:
   1. **Weekly scoreboard** — closing level and weekly change for: Dow
      Jones Industrial Average, S&P 500, Nasdaq Composite, Russell 2000,
      WTI crude, gold, U.S. Dollar Index, Bitcoin, VIX (points, not
      percent), 2-year Treasury yield and 10-year Treasury yield in
      basis-point changes, plus a 30-year mortgage note from Freddie Mac
      under the list.
   2. **Key themes** — 3–6 short paragraphs on the main drivers of the
      week: AI spending, the Fed, economic data, rotations, specific
      events.
   3. **Best and worst S&P 500 sectors** — best with its weekly gain,
      worst with its weekly loss.
   4. **What to watch next week** — key data releases, earnings, and
      events for the coming week, by day, with times if known.
   5. **Further ahead** — near-term major items such as CPI or FOMC.
   6. **Sources** — the key sources used this run.

5. **Send exactly one email** with the Gmail MCP server's `send_message`
   tool:
   - `to`: `garret.patten@proton.me`
   - `subject`: `Weekly Market Wrap — Week Ended Friday, <Month> <Day>`
   - `body`: the plain-text version with intentional short lines or
     newlines at logical points — never rely on long unwrapped lines,
     and never format it with Markdown.
   - `htmlBody`: the formatted version, email-safe HTML only (`<p>`,
     `<strong>`, `<br>`, `<ul>`, `<li>`); no CSS, styles, or external
     assets, structured exactly like this skeleton:

   ```html
   <p><strong>Weekly scoreboard</strong></p>
   <ul>
     <li>Dow Jones Industrial Average: [close] ([week %])</li>
     <li>S&P 500: [close] ([week %])</li>
     <li>Nasdaq Composite: [close] ([week %])</li>
     <li>Russell 2000: [close] ([week %])</li>
     <li>WTI crude: [close] ([week %])</li>
     <li>Gold: [close or note] ([week %])</li>
     <li>U.S. Dollar Index: [close] ([week %])</li>
     <li>Bitcoin: [close] ([week %])</li>
     <li>VIX: [close] ([change])</li>
     <li>2-year Treasury: [yield] ([bp change])</li>
     <li>10-year Treasury: [yield] ([bp change])</li>
   </ul>
   <p>[mortgage note]</p>

   <p><strong>Key themes</strong></p>
   <p>[theme 1]</p>
   <p>[theme 2]</p>
   <p>[theme 3]</p>

   <p><strong>Best and worst S&P 500 sectors</strong></p>
   <ul>
     <li>Best: [sector +%]</li>
     <li>Worst: [sector -%]</li>
   </ul>

   <p><strong>What to watch next week</strong></p>
   <ul>
     <li>[Mon: events]</li>
     <li>[Tue: events]</li>
   </ul>

   <p><strong>Further ahead</strong></p>
   <p>[notes]</p>

   <p><strong>Sources</strong></p>
   <p>[list]</p>
   ```

   Send exactly one message. Never reply, forward, or send a second
   copy, and never send to any other address. If the send fails, stop
   and say so in the report — do not retry in a loop, and do not write
   the state file from step 6.

6. **Mark the week complete**: write exactly the following JSON to
   `$HOME/.local/state/weekly-market-wrap/run-state.json`, creating the
   directory if it does not exist:

   ```json
   {
     "date": "<TODAY>",
     "weekStart": "<MONDAY>",
     "status": "completed",
     "updatedAt": "<ISO 8601 ET now>"
   }
   ```

   Write it only after step 5 succeeded. If anything failed, leave the
   file unwritten so the scheduled retry still runs.

7. **Report briefly.** The run report confirms only that one email was
   sent to `garret.patten@proton.me` and names the subject used, plus
   any send failure. Never paste the full body into the report.

## Guardrails

- Send exactly one message per completed run, only to
  `garret.patten@proton.me`, only from the connected Gmail account, and
  only through the Gmail MCP server. No replies, forwards, attachments,
  or drafts.
- A failed send is reported once and never retried in a loop.
- Never invent numbers, yields, percentages, dates, or events; omit
  anything not verified in this run.
- Edit no file other than the state file.
