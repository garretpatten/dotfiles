---
name: Personal Reporter
description: Build Garret's daily Personal Reporter digest — notable new developments across sports, North Fulton/Forsyth/Cherokee local news, his two schools (CBA Lincroft, Boston College) and BC sports, and his employer nCino (NASDAQ: NCNO) — then send exactly one email from the connected Gmail account to garret.patten@proton.me, or nothing at all when nothing new turned up. Use for the scheduled evening run or any request to run the reporter digest.
---

# Personal Reporter

Daily digest replacing the former Personal Reporter Grok Bot: notable new
developments since the last digest across sports, local news, Garret's two
schools and BC sports, and his employer nCino. Delivered as exactly one
email from the connected Gmail account to `garret.patten@proton.me`; a day
with nothing new and notable sends nothing at all.

Timezone: America/New_York — compute every date in ET.
Coverage rules: `$HOME/Notes/Computers/AI/Agents/Personal Reporter/coverage.md`
— read it every run and follow it exactly. That file, not this skill, is the
source of truth for teams, towns, schools, topics, what counts, what never
counts, and the sources.

## Workflow

1. **Compute today's date in ET** for the steps below:

   ```sh
   TZ='America/New_York' date '+%F'
   ```

   Keep the result as `TODAY`.

2. **Completion guard.** Read
   `$HOME/.local/state/personal-reporter/run-state.json`. If it parses,
   `status` is `completed`, and `lastDigestCompletedAt` starts with
   `TODAY`, today's digest already went out (or a nothing-new day was
   already confirmed): reply with the single line "Personal Reporter:
   today's digest already completed; nothing to do." and stop — send
   nothing, touch nothing. A missing file, unparsable content, or any
   older state counts as not completed.

3. **Mark the run started.** Rewrite the same state file (create the
   directory if needed), keeping every other field, with:

   ```json
   { "date": "<TODAY>", "status": "started", "completedAt": null }
   ```

   `lastDigestCompletedAt` stays exactly as it is — it defines the window
   in step 4. Never overwrite it here.

4. **Window.** Everything new and notable since the ISO timestamp in
   `lastDigestCompletedAt`. If that field is null or missing, cover the
   past 24 hours.

5. **Read the no-repeat log** at
   `$HOME/Notes/Computers/AI/Agents/Personal Reporter/reported.md`. Skip
   anything already logged as REPORTED unless there is a materially new
   development; entries marked HELD show why an item was
   previously judged not worth sending — honor those reasons.

6. **Research** with `websearch` and `webfetch` (no X connector; x.com
   fetches are best effort only and a failed fetch is not an error), plus
   the NCNO quote pages (stockanalysis.com, Yahoo Finance) for the stock
   rule. Cover every area and custom topic in coverage.md — teams,
   local towns, both schools, BC sports, and nCino — not only the ones
   that had entries last time. Run several targeted searches per area
   rather than one broad query.

7. **Verify before including.** Open the source page of every candidate
   item and confirm its publish date falls in the window — never report
   from a search snippet. Local upcoming events that have never been
   reported before may be included even if published earlier. For nCino
   analyst rating changes, name the firm and the old and new rating.

8. **Apply the coverage rules exactly**: what counts and what never
   counts (scores, results, standings, recaps, fixtures, poll movement
   from results, rumors, fan debate; for nCino, generic marketing, job
   postings, and event promos) comes from coverage.md, not from judgment.
   An item you considered but did not send is logged as HELD with its
   reason (see step 10) so later runs stop re-triaging it.

9. **Build the digest.** Casual, short, plain text, no emoji, no
   exclamation points. Short bullets, one or two lines each, every
   bullet linking its source with text rather than a bare URL — for
   example `[NHL.com](url)` in the plain-text body and
   `<a href="url">NHL.com</a>` in the HTML body — grouped under Sports,
   Local, Schools, BC Sports, and nCino, in that order; leave out any
   group with nothing new. Keep the whole email under 450 words. If
   nothing new and notable turned up anywhere, build nothing — skip
   straight to step 12's completion write with no send.

10. **Log held items.** In
    `$HOME/Notes/Computers/AI/Agents/Personal Reporter/reported.md`,
    append each item you considered but deliberately did not send under
    "## New entries (Personal Reporter)" as one line, using `TODAY`:

    ```text
    YYYY-MM-DD | area | HELD | reason folded into the headline | <url>
    ```

    Wrap the url in angle brackets (`<https://…>`), never a bare URL:
    bare URLs fail the vault's markdownlint MD034 (no-bare-urls), and
    every appended log line sits at end-of-file where those errors fire.

    `area` is one of Sports, Local, Schools, BC Sports, nCino. Do not
    write REPORTED lines yet — they are appended in step 12, only after
    the send succeeds, so a failed send leaves the retry free to rebuild
    the same digest. Then trim entries older than about 30 days (from
    any section), keeping the section headers and intro lines. Never
    post, reply, trade, or contact anyone; never check on, ask about,
    offer, or book restaurant reservations.

11. **Send exactly one email** with the Gmail MCP server's `send_message`
    tool (skip this step entirely when there is nothing new):
    - `to`: `garret.patten@proton.me`
    - `subject`: `Personal Reporter — <Weekday>, <Month Day>`
    - `body`: the plain-text digest with intentional short lines — never
      rely on long unwrapped lines.
    - `htmlBody`: the same digest as email-safe HTML only (`<p>`,
      `<strong>`, `<ul>`, `<li>`, `<a href>`); no CSS, styles, or
      external assets.

    Send exactly one message; never reply, forward, or send to any other
    address. If the send fails, stop and say so in the report — do not
    retry in a loop, do not write the completion state, and leave the
    digest items unlogged as REPORTED (step 12 does that only after a
    successful send).

12. **Log reported items, then mark the run complete.** Only after the
    send in step 11 succeeded, append each digest item to
    `$HOME/Notes/Computers/AI/Agents/Personal Reporter/reported.md`
    under "## New entries (Personal Reporter)" as one line, using
    `TODAY`:

    ```text
    YYYY-MM-DD | area | REPORTED | headline | <url>
    ```

    Same `<url>` wrapping as step 10.

    Then rewrite the state file, keeping every other field, with:

    ```json
    {
      "status": "completed",
      "completedAt": "<current ISO 8601 ET timestamp>",
      "lastDigestCompletedAt": "<the same timestamp>"
    }
    ```

    Write the completion state whether a digest was sent (after its
    REPORTED lines) or the day confirmed as nothing-new (no REPORTED
    lines to add) — both are complete days. If any step failed and the
    run cannot finish, instead set `status` to `failed` with `lastError`
    naming what failed (keeping `lastDigestCompletedAt` unchanged),
    leave the digest items unlogged, send nothing, and report the
    failure; the scheduled retry rebuilds the same digest and handles
    it.

13. **Report briefly.** End with a short summary: whether an email was
    sent (or nothing was new), the subject line, items per area, log
    entries appended and trimmed (HELD items before the send, REPORTED
    items after it), and any failure. Never paste the full digest into
    the report.

## Guardrails

- Send at most one message per run, only to `garret.patten@proton.me`,
  only from the connected Gmail account, only through the Gmail MCP
  server. Nothing-new days send nothing at all.
- REPORTED log lines are written only after a successful send. A failed
  send leaves the digest items unlogged and the day uncompleted, so
  the scheduled retry rebuilds and sends the same digest.
- Edit no files other than the state file and reported.md. Never edit
  coverage.md from a run — Garret updates it himself.
- Base every item on a page opened in this run; never invent scores,
  ratings, prices, or dates.
- The later scheduled fire is the retry: a `started` or `failed` state
  re-runs the whole routine from step 4; only today's `completed` state
  short-circuits it.
