# Brief-gathering shared spec

The gathering rules the Morning Brief and Week Ahead email skills have in
common. Both skills load this file first and follow it exactly; each
skill's own SKILL.md keeps only what is unique to it (the brief: one day,
saints, markets, news, sales; the preview: the whole week, holidays,
liturgical highlights, heads-up notes). When this file and a skill
disagree, this file wins and the disagreement is a bug to report to
Garret.

Timezone: America/New_York — every date and time is ET, computed with
`TZ='America/New_York'`. Times in the email are always 24-hour format
(for example 09:00–10:30, 14:15), never AM/PM.

## Calendars

Read events with the Calendar MCP server, read-only, no text query —
offsets bound the window. Include timed and all-day events. Follow
pagination until the window is complete; never guess past a truncated
page.

Garret's own calendars:

- Personal: `garret.patten@gmail.com`
- Family: `family02816388586277556714@group.calendar.google.com`
- Work: `664db7d7a21593f320238c5cb35af170866796e1cbbd2ae3becc058e9322706a@group.calendar.google.com`

Subscribed calendars, resolved by name with `list_calendars`:
**Liturgical**, **US Holidays**, and, for the Week Ahead only,
**Birthdays** if one exists.

Team calendars, also resolved with `list_calendars`:

- **New York Giants** (NFL) and **New Jersey Devils** (NHL) by name
- the imported Boston College men's hockey schedule calendar, whose
  summary ends `Men's Hockey Schedule - bceagles.com`

USMNT soccer has no subscribed calendar: use `websearch` to check
whether the United States men's national team plays in the window. A
game is a Calendar item; tag it `[NFL]`, `[NHL]`, `[NCAA]`, or
`[USMNT]` with opponent and 24-hour time.

Google Tasks items can show up in calendar results: exclude anything
that is a task (event type "task"/"fromTasks", a tasks.google.com link,
or a title matching an open item from his Google Tasks lists). Tasks
belong only in the Tasks section, never in Calendar.

## Google Tasks

Use `list_task_lists` to resolve the **Tasks** and **Systems** lists and
`list_tasks` (uncompleted) on each. Due dates are date-only (a
UTC-midnight due date means that calendar day). Mark each line
`[Tasks]` or `[Systems]`; a task with a time shows it in 24-hour
format.

## Weather — Milton, GA 30004

`websearch`/`webfetch`, with the National Weather Service forecast as
the preferred source. Units: °F. Never fill the gap from memory; a
failed source is named as unavailable.

## Email format

- Plain-text body: intentional short line breaks at logical points —
  never rely on long unwrapped lines, never format it with Markdown.
- HTML body: email-safe HTML only — `<p>`, `<strong>`, `<br>`, `<ul>`,
  `<li>`, `<a href>`; no CSS, styles, or external assets. Headings are
  `<p><strong>…</strong></p>`; lists are `<ul>`/`<li>`.
- Task sections nest exactly one level: task items sit inside their
  subsection, never as sibling bullets of the subsection label. In
  HTML, one outer `<ul>` whose `<li>` items are the subsection labels,
  each with its own nested `<ul>` of task `<li>` items inside that same
  `<li>`:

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

  In the plain-text body, put the subsection label on its own line
  ("Overdue:", "Due today:") and indent each task under it with two
  spaces and a dash (" - [Systems] Example task").

## Calendar and Tasks failures (hold, then degrade)

Both skills hold the same policy, decided by the fire, never the clock:

- A Calendar or Tasks failure (an auth or re-authorization error, or the
  server answering nothing) on a run whose prompt does not say it is
  the final scheduled fire means **hold**: send nothing, write no
  state, say so in the run report, and stop — the retry re-runs the
  whole job.
- On the run whose prompt says it is the final scheduled fire, **send
  anyway**, with the affected section reading exactly "Calendar
  unavailable (needs re-authorization)" or "Google Tasks unavailable
  (needs re-authorization)". If both Calendar and Tasks failed, do not
  send an empty email: write one clear failure message saying what
  failed and what is needed to fix it; the Automation Health watchdog
  reports the missed day.
- The day is marked complete only after an email actually went out
  under these rules.
