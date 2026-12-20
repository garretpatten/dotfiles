---
name: Automation Health
description: "Send Garret's daily Automation Health alert by email only when something is wrong with the scheduled OpenCode automations or the home server — a missed or failed run, a dead Gmail MCP, low disk, failed units, stale backups. The deterministic checker script does every check; this skill only sends the email it composed and marks the day. Use for the scheduled daily run, an alert with helper-script instructions, or any request to send an Automation Health alert."
---

# Automation Health

Send at most one email per day, only when the deterministic checker reports
something notify-worthy. The checker script
(`automation-health-check.sh`) already ran every check, wrote
`last-report.json`, and decided what must be said. Your only jobs are to
turn the report into the exact email it composed and send it through the
machine-local Gmail MCP server, then record the send.

Timezone: America/New_York — compute every date in ET.
Recipient: `garret.patten@proton.me`, from the connected Gmail account.
Sending happens only through the Gmail MCP server's `send_message` tool.

## Workflow

1. **Locate the helper.** The runner passes the checker's path in the
   prompt (`Helper: <path to automation-health-check.sh>`). Use it. If it
   is absent, find it at
   `$(cat ~/.dotfiles_path 2>/dev/null || echo ~/Projects/dotfiles)/config/opencode/scripts/automation-health-check.sh`.
   Its state root is `~/.local/state/automation-health/`.

2. **Read the report, never the live system.** Compose the email from
   `~/.local/state/automation-health/last-report.json` only, by running:

   ```sh
   <checker> --print-email
   ```

   It prints three sections: `===SUBJECT===`, `===BODY===`, `===HTML===`.
   The subject is already `Automation Health — Action needed, …`,
   `… Heads up, …`, `… All clear, week of …`, or `[Test] Automation
Health`. The body is plain text with intentional short line breaks
   (no Markdown); the HTML part is email-safe HTML using only `<p>`,
   `<strong>`, `<br>`, `<ul>`, `<li>`. If the report file does not exist
   or `--print-email` fails, do not invent an email: output one line
   saying the report is missing and stop without sending.

3. **Send exactly one message** with the Gmail MCP server's `send_message`
   tool:
   - `to`: `garret.patten@proton.me`
   - `subject`: the `===SUBJECT===` text verbatim
   - `body`: the `===BODY===` text verbatim
   - `htmlBody`: the `===HTML===` text verbatim

   Never send to any other address. Never reply, forward, attach, draft,
   or send a second message. A test report (`kind: "test"`) is sent the
   same way with its `[Test]` subject.

4. **Record the send immediately** after it succeeds, as the very next
   action, with no other commands in between:

   ```sh
   <checker> --mark-sent
   ```

   This records the notified findings in `alerts.json`, deletes a stale
   `PENDING-ALERT.txt`, and marks the day `completed` with outcome
   `alerted`. If the send fails, do NOT run `--mark-sent`; report the
   failure once and stop — the runner's retry and fallback handle the
   rest. Never loop or re-try the send yourself. If the send succeeded
   but `--mark-sent` itself fails, say so in one line and stop — the
   email already went out, the runner's retry and fallback handle the
   state, and never send a second message.

5. **Report.** End with one short line: whether the alert was sent (and
   to whom), the finding counts from the report, or the reason nothing
   was sent. (The scheduled runner captures the output in
   `~/.local/state/automation-health/run.log`.)

## Guardrails

- Never invent a cause, number, date, or finding: every word of the email
  comes from `--print-email`'s output, which comes from `last-report.json`.
- Never run checks yourself, never edit `run-state.json`, `alerts.json`,
  or any other state — state changes happen only through the checker's
  `--mark-sent`.
- No commands other than `<checker> --print-email`, `<checker>
--mark-sent`, and the Gmail `send_message` call. No web access, no
  GitHub, no calendar, no tasks.
- Never print, log, or persist any credential.
- A failed send is reported once and never retried in a loop.
- Read-only everywhere except through `--mark-sent`.
