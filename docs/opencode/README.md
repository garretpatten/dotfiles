# OpenCode (AI agent) configuration

<!-- markdownlint-disable MD013 -->

`config/opencode/` holds the global OpenCode configuration (two
`opencode.jsonc` variants), agent instructions (`AGENTS.md`), commands,
skills, the scheduled-automation runners and provisioning scripts
(`scripts/`), and `cli.json`; the tree's skills and scheduled-skill usage are
documented in [config/opencode/README.md](../../config/opencode/README.md).
OpenCode writes runtime state into its config directory, so provisioned
machines keep a **real** `~/.config/opencode/`
with selected entries symlinked into the clone — never a whole-dir symlink.

## Hybrid entries

Provisioning links these entries into the real `~/.config/opencode/`
directory — macOS-setup-scripts for the Macs, ubuntu-setup-scripts (its
`lib/dotfiles-install.sh` `link_opencode_hybrid`) for the Ubuntu machines:

| Entry            | Personal machines                          | Work machines (`~/.machine_work`)               |
| ---------------- | ------------------------------------------ | ----------------------------------------------- |
| `AGENTS.md`      | symlink                                    | symlink                                         |
| `agents/`        | symlink                                    | symlink                                         |
| `commands/`      | symlink                                    | symlink                                         |
| `opencode.jsonc` | symlink → `config/opencode/opencode.jsonc` | symlink → `config/opencode/opencode.work.jsonc` |
| `skills/`        | whole-dir symlink                          | real dir; each clone skill linked per-entry     |
| `cli.json`       | symlink                                    | symlink                                         |

Work machines keep a real `skills/` directory so machine-local work skills
survive provisioning; the clone's skills are linked in individually.

Machine-local state that provisioning never touches: `service.json`, the
plugin runtime (`package.json`, `node_modules`, lockfiles), skill state
directories, and any machine-local skills.

## Config variants

- **`opencode.jsonc`** — personal machines: `opencode-go` models via the
  OpenCode subscription.
- **`opencode.work.jsonc`** — work machines: Fireworks AI models through the
  US-only endpoint, with the API key referenced as `{env:FIREWORKS_API_KEY}`
  (value in `~/.local_extras`, like the Google OAuth credentials below).

Selection happens at provision time, mirroring the Ghostty per-OS selection —
OpenCode config has no includes, so the machine type picks the file. Every
shared section (`autoupdate`, `compaction`, `lsp`, `mcp`, `permissions`,
`subagent_depth`) is duplicated across both files and must be kept in sync;
only `model`, `small_model`, and `providers` differ.

## MCP servers

Defined under `mcp.servers` in both config variants:

| Server     | Endpoint                                    | Auth         |
| ---------- | ------------------------------------------- | ------------ |
| `calendar` | `https://calendarmcp.googleapis.com/mcp/v1` | Google OAuth |
| `people`   | `https://people.googleapis.com/mcp/v1`      | Google OAuth |
| `tasks`    | `https://tasksmcp.googleapis.com/mcp/v1`    | Google OAuth |
| `notion`   | `https://mcp.notion.com/mcp`                | Notion OAuth |
| `github`   | `https://api.githubcopilot.com/mcp/`        | GitHub PAT   |

Google, GitHub, and Notion host these servers; nothing runs locally. The
`permissions` list allows read tools and asks before writes. Shell commands
are allowed by default, with explicit never-prompt carve-outs for git
staging/commits and reads, the lint/format stack, and read-only inspection;
pushes, package installs, and destructive commands still ask.

The home server additionally runs a **machine-local** `gmail` MCP server
that is deliberately not part of the committed config variants: it lives in
`/etc/opencode/opencode.jsonc` (the system config directory, which outranks
the global config and exists outside this repo). It points at
`https://gmailmcp.googleapis.com/mcp/v1` with the same OAuth client, callback
port, and `{env:…}` credential references as the committed Google servers,
requesting only `https://www.googleapis.com/auth/gmail.modify offline_access`.
It exists for the scheduled email automations — Morning Brief, the Cyber
Security Morning Brief, the Weekly Market Wrap, and the Personal
Reporter — which need an
unattended `send_message`, and for the Gmail cleanup skill, whose
unattended trash, label, and filter writes the scheduled run's `--auto`
approves over the ask rules here (attended requests in the
`ses_gmail_manager` session still prompt). The system config allows
`send_message`,
read-only reads, and asks before every other Gmail tool. On the home
server the `/etc/opencode/opencode.jsonc` block is written by
ubuntu-setup-scripts (`config/server/opencode-gmail-mcp.sh`, server
tier); a pre-existing file is never rewritten. Setup on a machine that
wants it: enable the `gmailmcp.googleapis.com` API in the Google Cloud
project, add the same `/etc/opencode/opencode.jsonc` block (or run that
provisioning script), and run `/mcps` sign-in for `gmail` once.

## Google OAuth credentials

The three Google servers share one pre-registered OAuth client, referenced
from the environment so no secret is committed:

```jsonc
"client_id": "{env:GOOGLE_OAUTH_CLIENT_ID}",
"client_secret": "{env:GOOGLE_OAUTH_CLIENT_SECRET}",
```

One-time setup on a new machine:

1. In Google Cloud Console → **APIs & Services → Credentials**, create an
   **OAuth 2.0 Client ID** (type _Web application_) with authorized redirect
   URI `http://127.0.0.1:19876/callback` — the port must match `callback_port`
   in the config.
2. Add the credentials to `~/.local_extras` (sourced by `home/.zshrc` and
   `home/.bashrc`; never committed):

   ```sh
   export GOOGLE_OAUTH_CLIENT_ID="…apps.googleusercontent.com"
   export GOOGLE_OAUTH_CLIENT_SECRET="GOCSPX-…"
   ```

3. Persist the credentials in the OpenCode service config — the background
   service is a separate process that does not inherit the login shell, and
   `opencode service restart` does not inject the variables — then run
   `/mcps` in the TUI and sign in to `calendar`, `people`, and `tasks`.
   Tokens live in OpenCode's local credential store, not in this repo:

   ```sh
   source ~/.local_extras
   opencode service set env GOOGLE_OAUTH_CLIENT_ID "$GOOGLE_OAUTH_CLIENT_ID"
   opencode service set env GOOGLE_OAUTH_CLIENT_SECRET "$GOOGLE_OAUTH_CLIENT_SECRET"
   systemctl --user start opencode.service
   ```

If Google returns `401: invalid_client` during sign-in, the running OpenCode
service was started without those variables, and a plain restart will not fix
it: re-run the `opencode service set env` commands from step 3, then
`systemctl --user start opencode.service`, and retry the sign-in.

## GitHub personal access token

The `github` server is GitHub's official remote MCP server. It authenticates
with a personal access token rather than OAuth, so the config sets `oauth` to
`false` and passes the token as a header — there is no `/mcps` sign-in step:

```jsonc
"headers": {
  "Authorization": "Bearer {env:GITHUB_PERSONAL_ACCESS_TOKEN}",
},
```

One-time setup on a new machine:

1. Create a token at <https://github.com/settings/personal-access-tokens/new>.
   For the default toolsets (`context`, `repos`, `issues`, `pull_requests`,
   `users`) a fine-grained token with **Contents**, **Issues**, and
   **Pull requests** set to read/write plus **Metadata** read on the
   repositories to expose is enough; a classic token with the `repo` scope
   also works. Additional toolsets (`actions`, `code_security`, `dependabot`,
   …) require additional permissions.
2. Add the token to `~/.local_extras` (sourced by `home/.zshrc` and
   `home/.bashrc`; never committed):

   ```sh
   export GITHUB_PERSONAL_ACCESS_TOKEN="github_pat_…"
   ```

3. Persist the token in the OpenCode service config — the background service
   is a separate process that does not inherit the login shell, and
   `opencode service restart` does not inject the variable — and check that
   `github` shows `connected` in `opencode mcp list` (the server uses header
   auth, so it never appears in `opencode mcp auth`, which lists OAuth
   servers only):

   ```sh
   source ~/.local_extras
   opencode service set env GITHUB_PERSONAL_ACCESS_TOKEN "$GITHUB_PERSONAL_ACCESS_TOKEN"
   systemctl --user start opencode.service
   ```

   `service set` stops the background service (open sessions reconnect
   afterwards), so run it from a normal terminal rather than from inside an
   OpenCode session, where stopping the service aborts the command before it
   writes the config. The value persists in `~/.config/opencode/service.json`
   (machine-local state that provisioning never touches), so every future
   service start has it — reboots and auto-restarts included.

   On machines where the `opencode.service` user unit exists (provisioned by
   the setup scripts), prefer `systemctl --user start opencode.service` over
   `opencode service start`: the CLI forks the daemon into the background
   outside systemd, which leaves the unit inactive — no `Restart=on-failure`
   crash protection — until it is reconciled with `opencode service stop &&
systemctl --user start opencode.service`. An OpenCode launch or update can
   leave the daemon detached the same way; the Automation Health watchdog
   reports that state as a warning with the reconcile command, and only an
   inactive unit with no daemon at all is critical.

The server registers a large number of tools. To keep prompts small, add an
`X-MCP-Toolsets` header listing only the toolsets you need, for example
`"X-MCP-Toolsets": "context,repos,issues,pull_requests"`. The `permissions`
list asks before every GitHub tool except read-only ones: `get_*`, `list_*`,
`search_*`, `find_*`, and `compare_*` prefixes, `*_read` tools (`issue_read`,
`pull_request_read`), `ui_get`, and `run_secret_scanning` (a scan, writes
nothing). If `opencode mcp list` shows the server
failed: `400 Authorization header is badly formatted` means the service is
missing the variable (re-run step 3), and `401 Unauthorized` means the token
is invalid or expired (recreate it, update `~/.local_extras`, and re-run
step 3). `opencode service set` logs its arguments, so the token also appears
in `~/.local/share/opencode/log/opencode.log` — machine-local, like
`~/.local_extras` itself.
