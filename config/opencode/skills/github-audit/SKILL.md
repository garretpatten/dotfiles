---
name: github-audit
description: 'Audit all garretpatten repositories against the canonical standards in garretpatten/github-standards and file the findings as one GitHub Issue per repository ("YYYY-MM-DD Standards Audit"), closing the previous month''s audit issue. Use for the scheduled monthly run or any request to run a standards compliance audit covering Dependabot, CI, rulesets, CODEOWNERS, LICENSE, SECURITY.md, CONTRIBUTING.md, permissions, pinning, and metadata.'
metadata:
  type: workflow
  lifecycle: active
---

# github-audit — Standards Compliance Audit

Audit every owned repository under `garretpatten` (exclude `m11s` and
archived repositories) against the canonical standards defined in
<https://github.com/garretpatten/github-standards>. For each repository
with findings, file exactly one GitHub Issue **in that repository**
titled `YYYY-MM-DD Standards Audit`; close every repository's previous
open audit issue, including now-compliant repositories with no new
findings. This skill only audits and files issues: it never fixes
anything, opens pull requests, or edits repositories.

## Source of Truth

Load and follow the markdown files in `garretpatten/github-standards` (README.md, license.md, security-policy.md, contributing.md, community-files.md, codeowners.md, branch-protection.md, pull-requests.md, signed-commits.md, dependabot.md, dependency-hygiene.md, secret-hygiene.md, workflows-permissions.md, action-pinning.md, repository-metadata.md, readme-branding.md, ci-and-quality.md, exceptions.md, verification.md). The standards repository itself must also be audited and must be fully compliant.

## Embedded Standards Summary (for offline reference)

- **LICENSE**: MIT LICENSE file present at root (`LICENSE` or `LICENSE.md`) matching canonical text.
- **SECURITY.md**: Present (root or `.github/`) with private reporting instructions; no public issues for vulnerabilities. Dependabot alerts, dependency graph, secret scanning, and push protection enabled where available. Private vulnerability reporting enabled.
- **CONTRIBUTING.md**: Present with PR process, signed commits, CODEOWNERS reference, and pointer to SECURITY.md.
- **Community files**: README.md, LICENSE, SECURITY.md, CONTRIBUTING.md, CODEOWNERS required. Issue/PR templates recommended. Description and topics set. Admins accept content reports enabled. Code of Conduct optional for solo repos.
- **CODEOWNERS**: `.github/CODEOWNERS` (or root) with at least `* @garretpatten`. Code-owner review required by ruleset.
- **Branch protection**: Default branch `master`. Exactly one active ruleset named `CI` on `~DEFAULT_BRANCH` with deletion blocked, non_fast_forward blocked, required_signatures, pull_request rules (1 approval, dismiss stale, code-owner review, resolved threads, merge commits only), required_status_checks (strict). Admin (`RepositoryRole` 5) bypass always. No other rulesets. Private free-plan exceptions documented.
- **Signed commits**: Required by ruleset. Agents must produce signed commits.
- **Dependabot**: Alerts enabled. Security updates and version-update PRs disabled. Uniform `.github/dependabot.yaml` with `open-pull-requests-limit: 0` on `github-actions`. Manual updates only.
- **Dependency hygiene**: Lockfiles committed. No unnecessary floating ranges. Supply-chain scanning (security-guardrails) present.
- **Secret hygiene**: Secret scanning and push protection enabled. TruffleHog required. No secrets in code or history.
- **Workflow permissions**: Explicit `permissions:` block on every workflow. Least privilege (`contents: read` default). Write permissions justified by comment.
- **Action pinning**: All third-party actions pinned to full commit SHA with version comment. Own (`garretpatten`) actions may use tags only if documented; prefer SHAs.
- **Repository metadata**: Non-empty description, curated relevant topic set (3+ preferred; 1 is a finding, 0 is a violation), explicit visibility, default branch `master`.
- **README branding**: Centered header block (for-the-badge project badge, centered H1, bold tagline, one-sentence description), flat-square metadata badges (license, runtime), one workflow status badge per enabled CI workflow on the default branch; body is plain Markdown, succinct. Documentation-only repos may keep a plain README (documented). See readme-branding.md.
- **Pull requests**: Imperative titles (≤ ~60 chars, no WIP/issue-number noise); bodies link the related issue (`Closes #N`), bullet the changes, state verification; no automated footers/signatures. See pull-requests.md.
- **CI & quality**: Three components present (codeowners-enforcer, security-guardrails, quality-checks) from template, pinned. Linter toggles match content. Required checks match enabled jobs exactly. Yamllint + Markdownlint/Prettier always on.
- **Exceptions**: `m11s` fully excluded. `license-verifier` private free-plan limitations (no ruleset, no persistent Dependabot security-updates). Others listed in exceptions.md.

## Audit Workflow

1. **Compute today's date in ET** for the steps below:

   ```sh
   TZ='America/New_York' date '+%F'
   ```

   Keep the result as `TODAY` (for example `2026-12-07`).

2. **Run-state check — do this first, every run.** Read
   `$HOME/.local/state/github-audit/run-state.json`. It holds
   `{"date": "<YYYY-MM-DD in America/New_York>", "status": "started" |
"completed" | "failed", "attempts": N, "lastError": "...", "updatedAt": "..."}`.
   If `date` equals `TODAY` and `status` is `completed`, this run already
   finished: output only the single line "GitHub Standards Audit: this
   run already completed; nothing to do." and stop — touch nothing.
   Otherwise write `date` = `TODAY`, `status` = `started`, `attempts`
   incremented (reset to 1 when the date differs), `updatedAt` = now,
   and keep any `lastError` until this run overwrites it. Then do the
   full run.

3. **Token rules.** Every `gh` call runs with the `GH_TOKEN` environment
   variable (the scheduled runner exports it from
   `GITHUB_PERSONAL_ACCESS_TOKEN` before starting this skill). Never
   print the token, never echo it into logs or reports, and never write
   it to any file. If `GH_TOKEN` is unset or empty, do not fall back to
   any other credential for issue work: output one clear line naming
   what needs fixing (for example "GitHub Standards Audit: GH_TOKEN is
   not set; no audit ran."), record the access problem in the state
   file's `lastError`, leave `status` = `started` so the next fire
   retries, and stop — a transient access problem must never cancel the
   month, and only step 11's final-attempt rule closes it. The GitHub
   MCP connector may be used
   for reads only — never create, edit, or close issues through it;
   issue work happens with `gh` only.

4. **List the repos:**

   ```sh
   gh repo list garretpatten --limit 200 \
     --json name,isArchived --jq '.[] | select(.isArchived | not) | .name'
   ```

   Exclude `m11s`. Record visibility.

5. **For each repository (including `github-standards`), verify against
   the standards files using `gh api` / file content checks as described
   in verification.md:**
   - LICENSE presence and MIT content.
   - SECURITY.md and CONTRIBUTING.md presence and required sections.
   - CODEOWNERS content.
   - Community files and metadata (description, topics).
   - Ruleset existence, name, rules, bypass, and exact required status checks.
   - Signed-commit enforcement.
   - Dependabot settings and uniform dependabot.yaml.
   - Workflow permissions blocks (least privilege).
   - Action pins (SHA for third-party; documented exceptions for own).
   - Presence of the three CI workflows and linter/content match.
   - Secret scanning / push protection status where queryable.
   - Lockfile presence for detected languages.

6. **Collect divergences as numbered findings, grouped by repository.**
   Include observed value, expected standard (citing the standards
   file), and severity (Critical / High / Medium). Note known exceptions
   from exceptions.md so they are not re-reported.

7. **File one issue per repository with findings.** For each repository
   that has one or more findings, create exactly one issue in that
   repository, titled `TODAY Standards Audit` (for example
   `2026-12-07 Standards Audit`). Repositories with zero findings get
   no issue. Before creating, search the repo's open and closed issues
   for the title so a retry never files a duplicate:

   ```sh
   gh search issues --repo garretpatten/$repo "Standards Audit"
   ```

   On a retry, issues an earlier attempt today already created will
   exist; the duplicate check must catch them, and the report should
   still list them as today's new issues. Create via the REST API with
   the body in a payload file:

   ```sh
   gh api repos/garretpatten/$repo/issues -X POST --input /tmp/opencode/audit-issue.json
   ```

   The issue body contains, for that repository:
   - A summary line: findings count and critical count.
   - The numbered findings, each with observed value, expected standard
     (citing the `github-standards/<file>` it came from), and severity.
   - Any exceptions from exceptions.md that would otherwise look like
     findings, so they are not re-reported.

   Apply labels at creation time only if they already exist in the repo
   (`gh label list` first; never create labels). If a fitting label is
   missing, create the issue without it and mention that in the report.

8. **Close the previous audit issues in every scanned repository.**
   For each repository in the scan — not only those where a new issue
   was filed — find any still-open issue titled `* Standards Audit`
   other than one created today (this also sweeps up strays from older
   months). In a repository where a new issue was filed, keep the
   current behavior: post a short comment linking the new issue, then
   close the old one. In a repository with no new findings, any
   still-open audit issue gets a short comment saying the repository is
   now compliant as of TODAY's audit (for example "Repository is fully
   compliant as of the 2026-12-01 audit; no findings this month."),
   then is closed. A repository with no open audit issue needs nothing.
   Do both steps through the REST API, never
   `gh issue edit` or other GraphQL calls that carry deprecated
   Projects-classic fields:

   ```sh
   gh api repos/garretpatten/$repo/issues/<n>/comments -X POST --input /tmp/opencode/audit-comment.json
   gh api repos/garretpatten/$repo/issues/<n> -X PATCH -F state=closed
   ```

   Close only audit issues of this exact title pattern; never touch any
   other issue, security alert issue, or pull request.

9. **Do nothing else**: no fixes, no signed direct commits, no pull
   requests, no dismissing alerts, no label creation, no repository
   settings changes. Filing the issues is the entire deliverable.

10. **Report and complete.** End the run's output with a brief report:
    repos scanned, total findings, critical count, each issue filed
    with its link and finding/critical counts grouped by repo, each
    previous audit issue closed with its link, and any access problems.
    (The scheduled runner captures this output in
    `~/.local/state/github-audit/run.log`.) Only after writing that
    report, write `status` = `completed` to the state file from step 2.
    An access problem that you fully reported leaves `status` =
    `started` with the problem in `lastError`, so the next fire
    retries. If no issues were filed and there was no access problem,
    write only a one-line summary (repos scanned, no findings) and then
    write `status` = `completed`.

11. **If the run can't finish** (an error, timeout, or the report
    couldn't be built), record the failure in `lastError` and leave
    `status` = `started` so the next fire retries; write no failure
    report unless this is the last retry. If `attempts`
    is 2 or more and it still can't finish, write one clear failure
    message saying what failed and what's needed to fix it, then set
    `status` = `failed` with `lastError` kept so nothing else fires
    this month. Never write a report about a retry that succeeded
    beyond the normal report.

## GitHub CLI Pitfalls

- Do not use `gh pr edit` or `gh issue edit` to update a title, body, or
  state — its GraphQL query includes deprecated Projects-classic fields
  and fails with a schema/deprecation error. Use the REST API instead:
  `gh api repos/{owner}/{repo}/issues/<number> -X PATCH` with
  `-F title=...`, `-F state=closed`, or `--input <file>` containing the
  JSON payload.
- If any `gh` GraphQL call fails with a Projects (classic) deprecation
  error, switch to the equivalent REST endpoint; never retry the
  GraphQL call.

## Guardrails

- Never print, log, or persist the token, and never run `gh auth login`
  or write credentials anywhere.
- Never put secrets or credentials in an issue.
- Only labels that already exist in the repo; never create labels.
- Never close, reopen, or retitle an issue except the previous audit
  issues per step 8. No pull requests, no commits, no fixes.
- File issues only on `garretpatten` non-archived repositories.
- Do not soften standards. Report private-plan limitations factually.
  Prefer loading live content from `garretpatten/github-standards` when
  network access is available.
