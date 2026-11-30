# OpenCode (AI agent) configuration

<!-- markdownlint-disable MD013 -->

`config/opencode/` holds the global OpenCode configuration (two
`opencode.jsonc` variants), agent instructions (`AGENTS.md`), commands,
skills, and `cli.json`. OpenCode writes runtime state into its config
directory, so provisioned machines keep a **real** `~/.config/opencode/`
with selected entries symlinked into the clone — never a whole-dir symlink.

## Hybrid entries

Provisioning (macOS-setup-scripts) links these entries into the real
`~/.config/opencode/` directory:

| Entry            | Personal machines                          | Work machines (`~/.machine_work`)               |
| ---------------- | ------------------------------------------ | ----------------------------------------------- |
| `AGENTS.md`      | symlink                                    | symlink                                         |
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

Google and Notion host these servers; nothing runs locally. The `permissions`
list allows read tools and asks before writes.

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

3. Restart OpenCode so the background service inherits the variables, then run
   `/mcps` in the TUI and sign in to `calendar`, `people`, and `tasks`. Tokens
   live in OpenCode's local credential store, not in this repo.

If Google returns `401: invalid_client` during sign-in, the running OpenCode
service was started without the variables: run
`source ~/.local_extras && opencode service restart` from a shell that has
them, then retry the sign-in.
