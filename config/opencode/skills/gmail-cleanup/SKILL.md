---
name: Gmail Cleanup
description: Run Garret's Friday Gmail marketing cleanup — trash pure marketing mail that arrived since the last completed run, unsubscribe through one-click links, and list Promos filter candidates for his approval; never sends. Use for the scheduled Friday run or any request to run the cleanup.
---

# Gmail Cleanup

Garret's Friday marketing cleanup through the connected Gmail MCP server
(America/New_York). Scheduled runs are unattended: nothing here may depend
on asking, and everything it writes is a trash or a filter Garret approved.
This skill replaces the former Gmail Manager agent and its Grok Bot. The
weekday recruiter sweep is not this routine — Grok Bot owns it again, so a
request for the sweep by name gets one line saying so.

## Hard rules

- Never send, reply to, or forward email: sending is always Garret's to do
  himself.
- Never create a filter unprompted: filters happen only after he approves a
  Promos candidate in chat. In an unattended automation run (`--auto`
  approves every permission not explicitly denied), report candidates as
  pending and create nothing.
- In the cleanup, never touch recruiter, security, account, receipt,
  order, or personal mail: trashing is for pure marketing mail only.
  Anything uncertain is reported, never moved.
- Unsubscribe only through one-click HTTPS links: a GET to the
  sender's unsubscribe URL, or an RFC 8058 one-click POST (`curl` with a
  `List-Unsubscribe-Post: List-Unsubscribe=One-Click` header). Never
  fill out an unsubscribe form, never follow anything beyond the one
  link, never use a non-HTTPS URL.
- In unattended runs, never wait on an approval — record anything
  needing Garret as pending in the report instead.

## Workflow

1. **Gate on the state file**
   `$HOME/.local/state/gmail-cleanup/run-state.json`. It holds one
   record for the most recent scheduled day, in the canonical shape:
   `{"date": "<YYYY-MM-DD>", "status": "completed" | "failed",
"lastError": "...", "updatedAt": "...", "notes": "..."}`.
   If the file shows today's run already `completed`, stop silently: no
   state write, no report. This is the only silent stop.
2. **Scan the inbox window.** The window is the time since the last
   completed run — the previous completed record's `updatedAt`; on a
   first run (no usable state) look back 8 days. Search for threads still
   in the inbox whose messages arrived inside the window (`in:inbox
newer_than:<N>d` with N covering the window, keeping only messages
   whose date falls inside it) and classify each: pure marketing mail;
   protected mail (recruiter, security, account, receipt, order,
   personal) which is never touched; or uncertain mail, which is
   reported only, never moved. Never page through the whole inbox — the
   routine processes only the window.
3. **Trash pure marketing** — `trash_thread` for a whole marketing
   thread, `trash_message` when a thread mixes marketing and protected
   mail. Count what you trash.
4. **Unsubscribe** from marketing senders only through one-click
   HTTPS links per the hard rules: the sender's List-Unsubscribe URL
   when the message exposes it, else the unsubscribe link in the body.
5. **Promos filter candidates.** For each marketing sender you
   identified, count its messages in the last 30 days
   (`from:<sender> newer_than:30d`); 2 or more makes it a candidate.
   List the candidates for Garret to approve or deny, and create no
   filter here: creation happens only after he approves in chat.
6. **Report.** In the run report, cover what was trashed (count and
   senders), which senders were unsubscribed, the candidates to approve
   or deny, and any uncertain mail. Stay silent when nothing was
   trashed, nothing was unsubscribed, and nothing needs a decision.
7. **Record the outcome.** Rewrite the state file for today's date in
   the canonical shape — `status` `completed`, or `failed` with
   `lastError` — stamping `updatedAt` and keeping `notes`, and append
   the same record as one JSON line to
   `$HOME/.local/state/gmail-cleanup/history.jsonl`. Every run that
   passes the gate must record one of the two.
8. **Failure alert.** When the run prompt says this is the final
   scheduled fire and the day cannot be completed, send Garret a phone
   push (`notify_phone`, title `Gmail Cleanup`) with what failed or is
   pending. If the push itself fails, record `phone push failed` in the
   state file's `lastError` and mention it in the report; the state file
   and report carry the same information either way.

## After Garret approves

When he approves or denies Promos candidates in the `ses_gmail_manager`
session where the report was posted (or asks anywhere else):

- Send only a confirmation, then create exactly the approved filters
  (`create_filter`: from the sender, skip the inbox — a Promos-style
  filter), and record every deny in
  `$HOME/.local/state/gmail-cleanup/denied.jsonl` so denied senders are
  not re-offered.
- Never create a filter he did not approve, and never trash or move
  anything outside the routine.
