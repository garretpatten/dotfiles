---
name: Week Ahead
description: Send Garret's Sunday-evening Week Ahead preview by email — the coming Monday through Sunday across his calendars, US holidays, liturgical highlights and Holy Days of Obligation, due Google Tasks, Milton GA weather, and computed heads-up notes — gathered with the Calendar and Tasks MCP servers plus websearch. One preview per week, sent from the connected Gmail account. Use for the scheduled Sunday run or any request to send a Week Ahead preview.
---

# Week Ahead

Sunday-evening preview of the coming week by email, one per week.
Where the Morning Brief covers one day, this covers Monday through
Sunday so Garret can plan before the week starts.

Timezone: America/New_York — every date and time in the email is ET.
Times are always 24-hour format (for example 09:00–10:30, 14:15),
never AM/PM.
Recipient: `garret.patten@proton.me`, from the connected Gmail account.
Sending happens only through the Gmail MCP server's `send_message` tool.

Every run must do the whole job itself with its full tools: check the
state, gather every section, send the email, and mark the week sent.
Never replace this work with a saved check-only script, never stop
after the completion check when this week's preview is not yet sent,
and never hand the gathering or sending off to someone else. A run that
only reports "not yet sent" is a failed run.

It is read-only: never create, edit, complete, or delete a calendar
event or a task, and never write anywhere except the state file in
step 7. Never invent anything: a source that returns nothing is written
as "None."; a source that fails is named as unavailable.

Left out by design: calendar-conflict warnings of any kind, and nothing
about restaurant reservations (no prompts, checks, or suggestions — a
reservation that is already an event on his calendar shows like any
other event).

## Workflow

1. **Compute the week's dates in ET** for the steps below:

   ```sh
   TZ='America/New_York' date '+%F'                           # TODAY
   TZ='America/New_York' date -d 'next monday' '+%F'          # MONDAY
   TZ='America/New_York' date -d 'next monday + 7 days' '+%F' # window end
   ```

   On the scheduled Sunday run, "next Monday" is tomorrow. Compute the
   UTC offset for each boundary the same way (`date -d ... '+%:z'`); it
   can differ across a daylight-saving change. The window is Monday
   00:00 ET to the following Monday 00:00 ET.

2. **Completion check first.** Read
   `$HOME/.local/state/week-ahead/run-state.json`. If it holds this
   MONDAY in `weekStart` with `status` `completed`, stop silently —
   never send a second preview for the same week. A missing file,
   unparsable content, another week, or any other status counts as not
   completed: continue straight into the steps below in this same run.
   A run whose prompt contains the standalone token `[test]` skips
   this check and the state write entirely (step 7) and prefixes the
   subject with `[Test]`.

3. **Gather every section.** First load the shared gathering spec —
   `$(cat "$HOME/.dotfiles_path" 2>/dev/null ||
echo "$HOME/Projects/dotfiles")/config/opencode/references/brief-gathering.md`
   — and follow it exactly: it holds the calendar IDs, the
   team-calendar and USMNT rules, the task-exclusion and Tasks-list
   rules, the weather source, the email format, and the Calendar/Tasks
   failure policy both brief skills share. Read-only everywhere; the
   state file in step 7 is the only write.
   - **Calendar** (per the shared spec): the full Monday-to-Sunday
     window from every calendar the spec lists, plus the subscribed
     **Birthdays** calendar if one exists. Split events into all-day
     and timed, group by day (a multi-day event is listed on each day
     it covers, marked "continues" after the first), sort all-day
     first, then by start time. A Calendar failure follows the shared
     failure policy.
   - **US holidays**: from the US Holidays calendar, days in the week
     only, shown as listed on the calendar.
   - **Birthdays and anniversaries**: only what is on the calendars —
     the Birthdays calendar, or events on Personal or Family whose
     title says birthday or anniversary. Nothing is inferred from
     other data.
   - **Liturgical highlights**: from the Liturgical calendar plus a
     cross-check against reliable Catholic sources via `websearch` and
     `webfetch` (the General Roman Calendar of the Roman Catholic
     Church, Latin Rite, ordinary form, and the USCCB calendar for the
     liturgical season and Holy Days of Obligation in the United
     States — Milton is in the Archdiocese of Atlanta, and obligation
     rules that move or lift a Holy Day when it falls on a Monday or
     Saturday come from the USCCB source, never from memory). Collect
     for each day of the week: Sunday names (for example "Third
     Sunday of Advent"), solemnities, feasts, Holy Days of Obligation
     (US), and seasonal markers (the start or end of Advent, Christmas
     Time, Lent, the Triduum, Easter Time, and Pentecost). Memorials
     are left out — the Morning Brief covers each day's saint. Local,
     national proper, and religious-order calendars do not count
     unless they set an obligation. If the cross-check fails, say the
     liturgical cross-check was unavailable and rely only on the
     Liturgical calendar; never fill the gap from memory.
   - **Google Tasks** (per the shared spec): **Overdue** = due before
     MONDAY, which includes anything due today (Sunday) that is still
     open; then **Due this week**, grouped by day Monday through
     Sunday. Items with no due date are left out entirely, not counted.
     A Tasks failure follows the shared failure policy.
   - **Weather** for Milton, GA 30004 (per the shared spec): the
     week's outlook — the temperature range for the week, rain or
     other precipitation days with chances, any notably hot, cold, or
     windy day, and active alerts. If it fails, the section says the
     weather was unavailable.

   No Notion, GitHub, vault reads, Sale Watch data, markets, or news.

4. **Compute the heads-up notes** from the gathered data only, 2 to 4
   short bullets, none if nothing stands out:
   - The busiest day (most timed events or most scheduled hours) and
     the lightest weekday.
   - Back-to-back runs on a day: three or more timed events in a row
     with 15 minutes or less between one ending and the next starting.
     Overlapping events are not mentioned at all.
   - Travel: an event whose title or location names a flight, airport,
     hotel, trip, or drive to another city, or a multi-day all-day
     event that reads as travel, with the day.
   - Early starts (before 08:00) and late events (ending after 20:00),
     and prep that an event's own title or description asks for (for
     example "bring", "prep", "RSVP by"), quoted rather than
     paraphrased.
   - Never calendar-conflict warnings, and nothing about restaurant
     reservations.

5. **Write the email** — neutral, factual, scannable prose, about 500
   words, 24-hour ET times, no emoji. Section order:
   1. **Week at a glance** — the week's dates, the liturgical season
      and Sunday, holidays, and Holy Days of Obligation.
   2. **Calendar** — Monday to Sunday, all-day items first, then timed
      items with 24-hour time, title, location if set, and the
      calendar name when it is Family or Work. Followed-team games
      (New York Giants, New Jersey Devils, Boston College men's
      hockey, USMNT) appear on their day, tagged `[NFL]`, `[NHL]`,
      `[NCAA]`, or `[USMNT]` with opponent and 24-hour time. Birthdays
      and anniversaries appear on their day, prefixed "Birthday:" or
      "Anniversary:". Empty days collapse into one line ("Tue, Thu:
      nothing scheduled").
   3. **Tasks** — Overdue, then Due this week by day. Nesting follows
      the shared spec: task items sit inside their subsection, never
      as sibling bullets of the subsection labels, with the exact HTML
      and plain-text forms the spec shows.
   4. **Weather — Milton, GA**
   5. **Heads-up** — the busiest-day and prep notes.

   If the email is over budget, trim in this order: weather detail,
   heads-up notes down to the two most useful, tasks beyond three per
   day ("+N more"), then low-value calendar lines.

6. **Send exactly one email** with the Gmail MCP server's `send_message`
   tool:
   - `to`: `garret.patten@proton.me`
   - `subject`: `Week Ahead — <Mon Day>–<Day>` for a week inside one
     month (for example `Week Ahead — Dec 14–20`), or
     `Week Ahead — <Mon Day> – <Mon Day>` across a month boundary (for
     example `Week Ahead — Dec 28 – Jan 3`). A test run is prefixed
     `[Test]`.
   - `body`: the plain-text version with intentional short line breaks
     at logical points — never rely on long unwrapped lines, and never
     format it with Markdown.
   - `htmlBody`: the formatted version, email-safe HTML only (`<p>`,
     `<strong>`, `<br>`, `<ul>`, `<li>`, `<a href>`); no CSS, styles,
     or external assets. Headings are `<p><strong>…</strong></p>`;
     lists are `<ul>`/`<li>` with the task nesting above.

   Send exactly one message. Never reply, forward, attach, draft, or
   send a second copy, and never send to any other address. If the
   send fails, do not loop: leave the state unmarked so the retry
   tries again, and say so in the report.

7. **Mark the week complete**: after a successful send, write exactly
   the following JSON to `$HOME/.local/state/week-ahead/run-state.json`,
   creating the directory if it does not exist:

   ```json
   {
     "date": "<TODAY>",
     "weekStart": "<MONDAY>",
     "status": "completed",
     "updatedAt": "<ISO 8601 ET now>"
   }
   ```

   Write it only after the send succeeded. If anything failed, leave
   the file unwritten (or holding an older week) so the scheduled
   retry still runs. A test run never writes this file.

8. **Report.** On success, the run report confirms only that one email
   was sent to `garret.patten@proton.me` and names the subject used —
   never paste the full body. Mention any source that was unavailable.
   When the run prompt marks this as the final scheduled fire of the
   day and it still cannot send, write one clear failure message
   saying what failed and what is needed to fix it.

## Failure handling

- **Calendar or Tasks fails** (for example an auth error): follow the
  shared failure policy — hold on any fire whose prompt does not say
  it is the final scheduled fire of the day (send nothing, write no
  state, say so in the run report; the retry re-gathers the whole
  week), and on the final scheduled fire send anyway with the
  affected section reading exactly "Calendar unavailable (needs
  re-authorization)" or "Google Tasks unavailable (needs
  re-authorization)".
- **Both Calendar and Tasks fail:** do not send an empty preview.
  Leave the state unmarked so the retry tries again; on the final
  fire write one clear failure message saying what is needed. The
  Automation Health watchdog reports the missed Sunday on Monday
  morning.
- **Liturgical cross-check or weather fails:** that section says it is
  unavailable and the rest is sent. Never fill the gap from memory.
- **Gmail MCP fails:** no loop, state unmarked, the retry tries once
  more, and the last run says so in the log.
- **Very large week:** page through all events; if a tool truncates,
  keep paging rather than guessing, and the trim order above keeps the
  email near 500 words.

## Guardrails

- Send exactly one message per completed run, only to
  `garret.patten@proton.me`, only from the connected Gmail account,
  and only through the Gmail MCP server. No replies, forwards,
  attachments, or drafts, and never a second preview for the same
  week.
- A failed send is reported once and never retried in a loop; the
  state file is only written after a successful send, so the next
  retry tries the whole job again.
- Never invent events, tasks, holidays, observances, or forecasts;
  omit anything not verified in this run, and write "None." when a
  source legitimately returns nothing.
- Read-only everywhere except the state file: no calendar, task, note,
  or email-data writes anywhere.
- No calendar-conflict warnings, and nothing about restaurant
  reservations.
