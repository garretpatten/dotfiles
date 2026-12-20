---
name: GitHub Security Issues
description: Run the weekly GitHub security review — list open code scanning, Dependabot, and secret scanning alerts across every non-archived garretpatten repository, file or update one well-scoped issue per alert (grouping related Dependabot alerts for the same package) with severity, alert links, remediation, and the earliest fix date under Garret's dependency cooldown, then report briefly. Use for the scheduled Monday run or any request to review GitHub security alerts or their tracking issues.
---

# GitHub Security Issues

Weekly review of security alerts across Garret's GitHub repositories,
filing and maintaining one issue per alert. This routine replaces the
former GitHub Security Issues Grok Bot.

Timezone: America/New_York — compute every date in ET.
Account: `garretpatten`, all non-archived repositories, nothing else.

## Workflow

1. **Compute today's date in ET** for the steps below:

   ```sh
   TZ='America/New_York' date '+%F'
   ```

   Keep the result as `TODAY` (for example `2026-12-07`).

2. **Run-state check — do this first, every run.** Read
   `$HOME/.local/state/github-security/run-state.json`. It holds
   `{"date": "<YYYY-MM-DD in America/New_York>", "status": "started" |
"completed" | "failed", "attempts": N, "lastError": "...", "updatedAt": "..."}`.
   If `date` equals `TODAY` and `status` is `completed`, today's review
   already finished: output only the single line "GitHub Security Issues:
   today's review already completed; nothing to do." and stop — touch
   nothing. Otherwise write `date` = `TODAY`, `status` = `started`,
   `attempts` incremented (reset to 1 when the date differs), `updatedAt`
   = now, and keep any `lastError` until this run overwrites it. Then do
   the full run.

3. **Token rules.** Every `gh` call runs with the `GH_TOKEN` environment
   variable (the scheduled runner exports it from
   `GITHUB_PERSONAL_ACCESS_TOKEN` before starting this skill). Never print
   the token, never echo it into logs or reports, and never write it to any
   file. If `GH_TOKEN` is unset or empty, do not fall back to any other
   credential for issue work: open your output with a clear line naming
   what Garret needs to fix (for example "GitHub Security Issues: GH_TOKEN
   is not set; no review ran."), record the access problem in the state
   file's `lastError`, leave `status` = `started` so the next fire
   retries, and stop — a transient access problem must never cancel the
   day, and only step 13's final-attempt rule closes it. The GitHub MCP
   connector may be used for reads only — never create or edit issues
   through it; issue work happens with `gh` only.

4. **List the repos:**

   ```sh
   gh repo list garretpatten --limit 200 \
     --json name,isArchived --jq '.[] | select(.isArchived | not) | .name'
   ```

5. **List open alerts per repo** — code scanning, Dependabot, and secret
   scanning:

   ```sh
   gh api "repos/garretpatten/$repo/code-scanning/alerts?state=open&per_page=100"
   gh api "repos/garretpatten/$repo/dependabot/alerts?state=open&per_page=100"
   gh api "repos/garretpatten/$repo/secret-scanning/alerts?state=open&per_page=100"
   ```

   A code scanning 404 "no analysis found" means CodeQL isn't set up;
   there is already an "Enable CodeQL code scanning" issue for that, so
   don't file another. Secret scanning disabled or unsupported (404) is
   skipped silently.

6. **File one well-scoped issue per open alert that has no issue yet.**
   Before creating anything, search the repo's open and closed issues for
   the alert URL, number, package, or rule so nothing is filed twice:

   ```sh
   gh search issues --repo garretpatten/$repo "<alert url or rule>"
   ```

   On a retry, issues an earlier attempt today already created will exist;
   the duplicate check must catch them so nothing is filed twice, and the
   report should still list them as today's new issues (find them by
   searching issues created today with the security label). Put all
   related Dependabot alerts for the same package in one issue. Each issue
   includes the severity, the affected file or package, a link to the
   alert, concrete remediation steps, and the earliest fix date from step 7. Never put secret values in an issue; refer only to the alert link
   and location. Garret approved creating these issues on this recurring
   run without a separate confirmation.

7. **Dependency cooldown (Garret's rule, Dec 5, 2026).** Garret's repos
   enforce a minimum release age before a new package version can be
   installed, currently 7 days (for example `min-release-age=7` in
   `.npmrc`). Check each repo for its cooldown setting (`.npmrc`
   `min-release-age`, Dependabot `cooldown`, uv `exclude-newer`, or
   similar) and use that value; default to 7 days if none is found.
   Always create the issue anyway, even when the patched version is still
   inside the cooldown. In every dependency or package issue, put a
   clearly labeled line near the top of the body:

   ```markdown
   **Earliest fix date:** YYYY-MM-DD (patched version X.Y.Z published
   YYYY-MM-DD + N-day cooldown)
   ```

   Use the registry's publish date for the version the remediation
   recommends (for npm, `npm view <pkg>@<version> time --json` or the
   registry's time field). If the fix needs several packages, use the
   latest of their dates. If the date has already passed, still include
   the line and add "eligible now". The remediation steps should name a
   version that clears the cooldown by that date, and say a fixer must
   not bypass the cooldown. For code scanning or other non-dependency
   issues, write `**Earliest fix date:** now (no dependency cooldown)`.

8. **Apply labels at creation time.** First list the repo's existing
   labels (`gh label list`) and use only labels that already exist there;
   never create new labels. Match Garret's convention: `security` on every
   security alert issue, `dependencies` on Dependabot/package issues, and
   any other existing label that clearly fits. If a fitting label is
   missing in a repo, create the issue without it and mention that in the
   report.

9. **Keep existing open security issues accurate** (Garret approved this
   on Nov 2, 2026). When an open issue already tracks a package or
   advisory but is out of date, update it instead of filing a duplicate:
   if new alerts for the same package appear, add them to that issue
   (edit the body's alert list and severity/remediation if they change,
   and add a short comment noting what was added); if alerts were
   reopened or renumbered for the same advisory, update the issue body's
   alert numbers and links to the current ones. If an open dependency
   issue has no "Earliest fix date" line, add one per step 7. Also add
   any missing relevant existing labels to those security issues. Don't
   close, reopen, or retitle issues beyond what accuracy requires, and
   never close an issue.

10. **Flag tracking issues whose alerts are resolved** (Garret approved
    this on Dec 16, 2026). For each open issue carrying the `security`
    label, collect the alert links and numbers its body references and
    re-check each alert's current state. When every referenced alert is
    now fixed, dismissed, or otherwise no longer open — for example
    after a fix merged without a "Fixes #N" line — add exactly one
    comment on the issue saying the alerts are resolved as of TODAY,
    for example: "All alerts tracked in this issue are fixed or
    dismissed as of 2026-12-16; closing is left to Garret." Post the
    comment through the REST API:

    ```sh
    gh api repos/garretpatten/$repo/issues/<n>/comments -X POST --input /tmp/opencode/security-resolved.json
    ```

    An issue with any still-open referenced alert stays untouched, and
    never close, reopen, or retitle the issue in this step — closing is
    Garret's call.

11. **Do nothing else without Garret's yes**: no closing issues, no PRs,
    no dismissing alerts.

12. **Report and complete.** When the run created, updated, or commented
    on any issue, or hit an access problem, end your output with the
    report: each new issue with its link, labels, and earliest fix date,
    each updated issue with its link and what changed, and each
    resolved-alerts comment with its link, grouped by repo, plus any
    access problems. (The scheduled runner captures this output in
    `~/.local/state/github-security/run.log`.) Only after writing that
    report, write `status` = `completed` to the state file from step 2.
    An access problem that you fully reported leaves `status` =
    `started` with the problem in `lastError`, so the next fire
    retries. If nothing was created, updated, or commented on and
    there was no access problem, write no report at all (no
    all-clear line) and just write `status` = `completed`.

13. **If the run can't finish** (an error, timeout, or the report couldn't
    be built), record the failure in `lastError` and leave `status` =
    `started` so the next fire retries; write no failure report unless
    this is the last retry. If `attempts` is 3 or more and
    it still can't finish, write one clear failure message saying what
    failed and what's needed to fix it, then set `status` =
    `failed` with `lastError` kept so nothing else fires today. Never
    write a report about a retry that succeeded beyond the normal
    report.

## Guardrails

- Never print, log, or persist the token, and never run `gh auth login`
  or write credentials anywhere.
- Never put secret values, tokens, or secret alert evidence in an issue;
  link only.
- Only labels that already exist in the repo; never create labels.
- Never close, reopen, or retitle an issue beyond step 9's accuracy
  updates, and never close an issue — including the ones step 10 flags
  as resolved. No pull requests. Never dismiss an alert.
- File issues only on `garretpatten` non-archived repositories.
- Edit no file other than the state file.
