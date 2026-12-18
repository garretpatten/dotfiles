# Global agent rules

<!-- markdownlint-disable MD013 -->

## GitHub CLI: no GraphQL for PR/issue body and title edits

`gh pr edit` (and other `gh` GraphQL calls whose query includes the deprecated
Projects-classic fields, e.g. `projectCards` / `projects`) fails with a GraphQL
deprecation/schema error. This happens frequently and is a known `gh` bug, not a
problem with the repository or permissions.

- **Never use `gh pr edit` or `gh issue edit`** to change a title or body.
- **Never retry the failing GraphQL call** after this error — it will fail the
  same way every time. Switch to the REST API immediately.
- Edit a pull request title/body via REST instead:

  ```sh
  gh api repos/{owner}/{repo}/pulls/<number> -X PATCH -F title='New title'
  gh api repos/{owner}/{repo}/pulls/<number> -X PATCH --input <file>
  ```

  For bodies, write the payload to a temp file (e.g. `/tmp/opencode/pr-body.json`
  containing `{"body": "..."}`) and pass it with `--input` rather than shell-quoting
  long Markdown.

- Issue title/body edits use the same pattern against `/repos/{owner}/{repo}/issues/<number>`.
- If any other `gh` GraphQL query fails with a Projects (classic) deprecation error,
  look up the equivalent REST endpoint with `gh api --help` or the docs and use that
  instead of retrying GraphQL.

## OpenCode MCP: Google OAuth via environment

The `calendar`, `people`, and `tasks` MCP servers share pre-registered Google
OAuth credentials referenced as `{env:GOOGLE_OAUTH_CLIENT_ID}` and
`{env:GOOGLE_OAUTH_CLIENT_SECRET}`. The values live in `~/.local_extras` (sourced
by the user's shells; never committed here). See `docs/opencode/README.md`.

If Google sign-in fails with `401: invalid_client`, the running OpenCode service
was started without those variables. The service does not inherit the calling
shell and `opencode service restart` does not inject them: persist the variables
with `opencode service set env GOOGLE_OAUTH_CLIENT_ID/SECRET …` and run
`systemctl --user start opencode.service` (see `docs/opencode/README.md`), then
retry `/mcps` sign-in. Prefer `systemctl --user start` over `opencode service
start` on machines where the unit exists — the CLI forks the daemon outside
systemd, leaving the unit inactive until reconciled. The
`opencode-reconcile.timer` provisioned by ubuntu-setup-scripts re-applies
that reconcile every 15 minutes when the machine is quiet. Run `service set` from a
normal terminal, not inside an OpenCode session — it stops the service, which
aborts in-flight session commands. Never write literal credentials into any
file in this repository.

## OpenCode MCP: GitHub PAT via environment

The `github` MCP server (GitHub's official remote server) authenticates with a
personal access token referenced as `{env:GITHUB_PERSONAL_ACCESS_TOKEN}`. The
value lives in `~/.local_extras` like the Google OAuth credentials above —
never committed here. See `docs/opencode/README.md` for token scopes and
one-time setup.

If GitHub tools fail, check `opencode mcp list` — the server uses header auth,
so it never appears in `opencode mcp auth`. `400 Authorization header is badly
formatted` means the running service is missing the variable: persist it with
`opencode service set env GITHUB_PERSONAL_ACCESS_TOKEN …` and run
`systemctl --user start opencode.service`. `401 Unauthorized` means the token
is invalid or expired: recreate it and set it again. Run `service set` from a
normal terminal, not inside an OpenCode session — it stops the service, which
aborts in-flight session commands. Never write literal credentials into any
file in this repository.
