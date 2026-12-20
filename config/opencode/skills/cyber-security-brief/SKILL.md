---
name: Cyber Security Morning Brief
description: Run the weekday Cyber Security Morning Brief — research security news since the previous brief (critical CVEs, FinTech incidents, application/product security trends, financial-services regulatory items) and send exactly one HTML-formatted brief email from the connected Gmail account to garret.patten@ncino.com. Use for the scheduled weekday morning run or any request to send the security brief.
---

# Cyber Security Morning Brief

Weekday morning brief for an application security engineer on a product
security team at a major global FinTech serving thousands of financial
institutions. The brief informs product security decisions, risk
prioritization, secure development, and financial-services compliance. This
skill replaces the former Cyber Security Morning Brief Grok automation.

Timezone: America/New_York — compute every date in ET.
Recipient: `garret.patten@ncino.com`, from the connected Gmail account.
Sending happens only through the Gmail MCP server's `send_message` tool.

## Workflow

1. **Compute today's date in ET** for the steps below:

   ```sh
   TZ='America/New_York' date '+%F'
   ```

   Keep the result as `TODAY` (for example `2026-12-07`) and derive the
   long weekday and date for the subject line (for example `Monday,
December 7`).

2. **Completion guard.** Read
   `$HOME/.local/state/cyber-security-brief/run-state.json`. If it
   parses, holds `TODAY` in `date` with `status` `completed`, today's
   brief already went out: reply with the single line "Cyber Security
   Morning Brief: today's brief already sent; nothing to do." and stop
   — send nothing, touch nothing. A missing file, unparsable content,
   an older date, or any other status counts as not completed.

3. **Research the window since the previous brief** with `websearch`,
   running several targeted searches rather than one broad query. The
   window comes from the `date` of the last completed run in the state
   file (read in step 2): normally the previous weekday — the past 24
   hours. On a Monday, and whenever the previous brief is older than
   one day (a holiday with no run, a failed send), cover everything
   back to it — about 72 hours on a normal Monday, so news from Friday
   morning through Sunday is never skipped. If the state file is
   missing, unparsable, or holds no completed run, cover the past 24
   hours and say so in the report:
   - newly disclosed critical or high-severity CVEs, zero-days, and
     actively exploited vulnerabilities;
   - breaches, attacks, regulatory actions, or incidents at banks,
     payment processors, financial platforms, or their suppliers;
   - application and product security developments: secure SDLC, API
     security, supply-chain risk, cloud-native security,
     authentication/authorization flaws, AI/ML security;
   - guidance, enforcement, or deadlines from banking regulators, PCI
     SSC, or data-protection authorities.

   Only include items attributable to a source found in this run, and
   prefer factual reporting over speculation. Discard anything older
   than the window or too thin to act on.

4. **Write the items.** Keep the entire email body under 350 words. Work
   through five sections; for each, write the material items, or exactly
   one item reading "None of immediate priority" if the section has
   nothing material:
   1. **Critical & High-Priority Alerts** — newly disclosed critical or
      high-severity CVEs, zero-days, or active exploits that could affect
      common application stacks, APIs, cloud platforms, identity systems,
      or third-party components used in FinTech products. Include CVSS if
      available, affected products/versions, and a one-sentence
      remediation note.
   2. **FinTech / Financial Services Security News** — 2–4 developments
      noting implications for multi-tenant SaaS or product security teams.
   3. **Application & Product Security Trends** — notable updates on
      secure SDLC, API security, supply-chain risk, cloud-native
      security, authentication/authorization flaws, or AI/ML security
      issues relevant to product teams.
   4. **Regulatory & Compliance Watch** — new or updated guidance,
      enforcement, or deadlines from banking regulators, PCI SSC, or
      data-protection authorities that could affect product security
      requirements for financial institutions.
   5. **Actionable Takeaways** — 2–3 prioritized recommendations or
      questions for today, specific enough to act on (for example,
      "Review exposure of [component]" or "Monitor the vendor advisory
      for [library]").

5. **Send exactly one email** with the Gmail MCP server's `send_message`
   tool:
   - `to`: `garret.patten@ncino.com`
   - `subject`: `Product security morning brief — <Weekday>, <Month>
<Day>`
   - `body`: the plain-text version with intentional short lines or
     newlines at logical points — never rely on long unwrapped lines, and
     never format it with Markdown.
   - `htmlBody`: the formatted version, email-safe HTML only (`<p>`,
     `<strong>`, `<br>`, `<ul>`, `<li>`); no CSS, styles, or external
     assets, structured exactly like this skeleton:

   ```html
   <p><strong>Critical & High-Priority Alerts</strong></p>
   <ul>
     <li>[item]</li>
   </ul>

   <p><strong>FinTech / Financial Services Security News</strong></p>
   <ul>
     <li>[item]</li>
   </ul>

   <p><strong>Application & Product Security Trends</strong></p>
   <ul>
     <li>[item]</li>
   </ul>

   <p><strong>Regulatory & Compliance Watch</strong></p>
   <ul>
     <li>[item]</li>
   </ul>

   <p><strong>Actionable Takeaways</strong></p>
   <ul>
     <li>[item]</li>
   </ul>
   ```

   Send exactly one message. Never reply, forward, or send a second copy,
   and never send to any other address. If the send fails, stop and say
   so in the report — do not retry in a loop, and do not write the state
   file from step 6.

6. **Mark the day complete**: write exactly the following JSON to
   `$HOME/.local/state/cyber-security-brief/run-state.json`, creating the
   directory if it does not exist:

   ```json
   { "date": "<TODAY>", "status": "completed", "updatedAt": "<ISO 8601 ET now>" }
   ```

   Write it only after step 5 succeeded. If anything failed, leave the
   file unwritten so the scheduled retry still runs.

7. **Report briefly.** End with a short summary: whether the email was
   sent, the subject line, how many sections carried material items, and
   any send failure. Never paste the full body into the report.

## Guardrails

- Send exactly one message per completed run, only to
  `garret.patten@ncino.com`, only from the connected Gmail account, and
  only through the Gmail MCP server. No replies, forwards, attachments,
  or drafts.
- A failed send is reported once and never retried in a loop.
- Base every item on a source found in this run; never invent CVEs,
  incidents, dates, or versions.
- Edit no file other than the state file.
