---
name: Morning Brief
description: Send Garret's daily Morning Brief by email — today's calendar events and followed-team games, due and overdue Google Tasks, saint and liturgical observance, Milton GA weather, today-relevant market items, headline news, and top sales from the Sale Watch note — gathered with the Calendar and Tasks MCP servers plus websearch. Replaces the former Morning Briefing and Today's Saint Grok automations. Use for the scheduled morning run or any request to send the brief.
---

# Morning Brief

Daily morning brief by email. This routine replaces the former "Morning
Briefing" and "Today's Saint" Grok automations.

Timezone: America/New_York — "today" is that calendar date; compute every
date in ET. Times in the email are always 24-hour format (for example
09:00–10:30, 14:15), never AM/PM.
Recipient: `garret.patten@proton.me`, from the connected Gmail account.
Sending happens only through the Gmail MCP server's `send_message` tool.

Every run must do the whole job itself with its full tools: check the
state, gather every section, send the email, and mark the state. Never
replace this work with a saved check-only script, never stop after the
completion check when today's brief is not yet sent, and never hand the
gathering or sending off to someone else. A run that only reports "not
yet sent" is a failed run.

## Workflow

1. **Compute today's date in ET** for the steps below:

   ```sh
   TZ='America/New_York' date '+%F'
   ```

   Keep the result as `TODAY` (for example `2026-12-07`) and derive the
   long weekday and date for the subject (for example `Monday, December
7`).

2. **Completion check first.** Read
   `$HOME/.local/state/morning-brief/run-state.json`. If it holds
   `{"date": "<TODAY>", "status": "sent"}` for today's ET date, stop
   silently — never send a second brief on the same day. If it does not
   show today as sent (missing, unparsable, older date, or a different
   status), continue straight into the steps below in this same run.

3. **Gather every section.** Read-only everywhere: never create, update,
   or delete anything anywhere (the state file in step 6 is the only
   write). Never invent events, tasks, saints, sales, or news. If a
   source returns nothing, write "None."
   - **Calendar** (Calendar MCP server, read-only): today's events from
     00:00 ET today to 00:00 ET next day (offsets included, no text
     query) on Garret's own calendars — Personal (`garret.patten@gmail.com`),
     Family (`family02816388586277556714@group.calendar.google.com`), and
     Work (`664db7d7a21593f320238c5cb35af170866796e1cbbd2ae3becc058e9322706a@group.calendar.google.com`)
     — including timed and all-day events. Use `list_calendars` to
     resolve the subscribed **Liturgical** and **US Holidays** calendar
     IDs, note any US holiday and the day's feast or liturgical
     observance, and name the liturgical day for the Today line.
     Also use `list_calendars` to resolve the subscribed team
     calendars — **New York Giants** (NFL), **New Jersey Devils**
     (NHL), and the imported Boston College men's hockey schedule
     calendar (summary ending "Men's Hockey Schedule - bceagles.com")
     — and read each for a game today. USMNT soccer has no subscribed
     calendar: use `websearch` to check whether the United States
     men's national team plays today. A game is a Calendar item; tag
     it `[NFL]`, `[NHL]`, `[NCAA]`, or `[USMNT]` with opponent and
     time.
     Google Tasks items can show up in calendar results: exclude
     anything that is a task (event type "task"/"fromTasks", a
     tasks.google.com link, or a title matching an open item from his
     Google Tasks lists). Tasks belong only in the Tasks section, never
     in Calendar. If the Calendar MCP fails with an auth or availability
     error, follow the failure rules below: hold the send on the 06:00
     fire, mark the section unavailable on the 08:00 fire.
   - **Google Tasks** (Tasks MCP server, read-only): use
     `list_task_lists` to resolve the **Tasks** and **Systems** lists and
     `list_tasks` (uncompleted) on each. Due dates are date-only (a
     UTC-midnight due date means that calendar day). Collect open tasks
     that are overdue (due before today) or due today; ignore anything
     due later. If the MCP call fails with an auth or availability
     error, follow the failure rules below: hold the send on the 06:00
     fire, mark the section unavailable on the 08:00 fire.
   - **Weather** for Milton, GA 30004: today's conditions, high and
     low, precipitation chance, and any alerts (`websearch`/`webfetch`).
   - **Today's Saint**: determine whether today has a proper observance
     on the General Roman Calendar of the Roman Catholic Church (Latin
     Rite, ordinary form): a solemnity, feast, obligatory memorial, or
     optional memorial of a saint, saints, or the Blessed Virgin Mary
     (for example Our Lady of the Rosary). A feria does not count; a
     weekday in Ordinary Time, Advent, Lent, or Eastertide with no such
     observance does not count; entries only in the Roman Martyrology,
     the Extraordinary Form calendar, or a local, national (including
     USCCB proper), or religious-order calendar do not count. A Sunday
     or higher-ranking day can displace a memorial that year. Use
     reliable Catholic sources via `websearch` (General Roman Calendar,
     USCCB liturgical calendar; Roman Martyrology only as a
     cross-check). Never invent a saint to fill the day. If there is no
     such observance, omit the Today's Saint section entirely (the
     Today line still names the liturgical day).
   - **Financial markets**: only items relevant to today, such as
     scheduled data releases, central-bank decisions, earnings due
     today, or developments already reported today that are moving
     markets now. Do not include yesterday's close or any recap of the
     prior session. If nothing is material, write "Nothing material for
     today yet."
   - **Tech, US News, World News**: a few one-line headlines each from
     the last 24 hours, from current, reliable sources.
   - **Top Sales**: read the Active Sales section of the Obsidian note
     `$HOME/Notes/Computers/AI/Agents/Sale Watch/Sale Watch State.md` as
     a plain file — read-only; never edit it, never use the Obsidian
     app, and do not search the web for sales. A separate automation
     keeps that list current. Check the note's italic
     `_Updated <Month> <day>, <year> (ET)._` footer: if it is missing or
     its date is not TODAY, flag the list as stale for the email (the
     sales still show, with the filtering below). Drop any sale whose
     stated end date is before today. Rank the rest by their biggest
     advertised discount
     (the highest "up to" or flat percent off for that sale). Keep only
     big sales, meaning about 30% off or more; leave out smaller ones
     such as 10–25% off sitewide or a percent off books. Take at most
     the top three, largest first. Use only what the note says; never
     invent a discount, code, or date.

4. **Write the email.** Neutral, factual, scannable, under 500 words
   total. Section order:
   1. **Today** — the date, the feast or observance, and the holiday if
      any.
   2. **Calendar** — all-day items first, then timed items in order,
      with 24-hour time, title, location if set, and calendar name when
      it is Family or Work. Include any followed-team game — New York
      Giants, New Jersey Devils, Boston College men's hockey, or USMNT
      — found while gathering, each tagged `[NFL]`, `[NHL]`, `[NCAA]`,
      or `[USMNT]` with opponent and 24-hour time. Calendar events
      only, no tasks.
   3. **Tasks** — an "Overdue" subsection only when at least one task is
      overdue (omit it entirely otherwise), then "Due today" (write
      "None." if empty). Mark each line `[Tasks]` or `[Systems]`; if a
      task has a time, show it in 24-hour format. No upcoming or
      next-days tasks. Nesting is required: task items sit inside their
      subsection, never as sibling bullets of the subsection labels. In
      HTML, one outer `<ul>` whose `<li>` items are the subsection
      labels, each with its own nested `<ul>` of task `<li>` items
      inside that same `<li>`:

      ```html
      <ul>
        <li>
          Overdue:
          <ul>
            <li>[Systems] Example task (due 11-29)</li>
          </ul>
        </li>
        <li>
          Due today:
          <ul>
            <li>[Tasks] Example task</li>
          </ul>
        </li>
      </ul>
      ```

      If "Due today" is empty, write `<li>Due today: None.</li>` with no
      nested list. In the plain-text body, put the subsection label on
      its own line ("Overdue:", "Due today:") and indent each task under
      it with two spaces and a dash (" - [Systems] Example task").

   4. **Weather — Milton, GA**
   5. **Today's Saint** (only when a proper observance was found) —
      succinct, about 60–80 words total. One list with exactly these
      bullets:
      - **Saint**: name and today's rank on the General Roman Calendar
        (if several share the date, lead with the highest rank and name
        the others in a few words).
      - **Patronage**: customary patronage in a few words, or "No
        widely attested patronage."
      - **Lived**: birth–death years or centuries and place, noting
        uncertainty briefly.
      - **Life**: one or two sentences, limited to what is historically
        or traditionally attested; never present legend as fact.

      No quotes.

   6. **Financial Markets**
   7. **Tech**
   8. **US News**
   9. **World News**
   10. **Top Sales** — one to three bullets, largest sale first, then
       second and third largest. When the list was flagged stale in
       step 3, the section opens with the single line "Sales list not
       updated today." before the bullets. Each bullet is one short
       line: store, the discount and what it covers, any code, the end
       date if listed, and the shop link (an `<a href>` in HTML, the
       bare URL in plain text). If no sale qualifies, replace the list
       with the single line "No big sales right now."

   Do not include anything about tomorrow (no tomorrow events or tasks).
   Do not send a separate Today's Saint email.

5. **Send exactly one email** with the Gmail MCP server's `send_message`
   tool:
   - `to`: `garret.patten@proton.me`
   - `subject`: `Morning Brief — <Weekday>, <Month> <Day>`
   - `body`: the plain-text version with intentional short line breaks
     at logical points — never rely on long unwrapped lines, and never
     format it with Markdown.
   - `htmlBody`: the formatted version, email-safe HTML only (`<p>`,
     `<strong>`, `<br>`, `<ul>`, `<li>`, `<a href>`); no CSS, styles, or
     external assets. Headings are `<p><strong>…</strong></p>`; lists
     are `<ul>`/`<li>`.

   Send exactly one message. Never reply, forward, or send a second
   copy, and never send to any other address. If the send fails, do not
   loop: leave the state unmarked so the next retry tries again, and say
   so in the report.

6. **Mark the day sent**: after a successful send, write exactly the
   following JSON to `$HOME/.local/state/morning-brief/run-state.json`,
   creating the directory if it does not exist:

   ```json
   { "date": "<TODAY>", "status": "sent" }
   ```

   Write it only after the send succeeded. If anything failed, leave
   the file unwritten (or holding an older date) so the scheduled retry
   still runs.

7. **Report.** On success, the run report confirms only that one email
   was sent to `garret.patten@proton.me` and names the subject used —
   never paste the full body. Mention the run report separately if
   Calendar or Google Tasks was unavailable. On the last scheduled fire
   of the day (the routine fires at 06:00 and 08:00 ET; this is the
   second attempt) that still cannot send, write one clear failure
   message saying what failed and what is needed to fix it.

## Failure handling

- **Calendar or Tasks fails with an auth or availability error** (a
  re-authorization error, or the server answering nothing): judge by the
  current ET time. Before 08:00 — the 06:00 main fire — do not send and
  do not write the state: say so in the run report and stop, leaving the
  08:00 retry to gather a complete brief. At 08:00 — the last fire —
  send the brief with the affected section reading exactly "Calendar
  unavailable (needs re-authorization)" or "Google Tasks unavailable
  (needs re-authorization)".
- The day is marked sent only after a brief actually goes out under
  these rules; a withheld brief leaves the state untouched so the next
  fire re-runs the whole job.
- **Gmail send fails:** never loop; leave the day unmarked so the next
  retry tries again, and say so in the report.

## Guardrails

- Send exactly one message per completed run, only to
  `garret.patten@proton.me`, only from the connected Gmail account, and
  only through the Gmail MCP server. No replies, forwards, attachments,
  or drafts, and never a separate Today's Saint email.
- A failed send is reported once and never retried in a loop; the state
  file is only written after a successful send, so the next retry tries
  the whole job again.
- Never invent events, tasks, saints, sales, or news; omit anything not
  verified in this run.
- Read-only everywhere except the state file: no calendar, task, note,
  or email-data writes anywhere.
