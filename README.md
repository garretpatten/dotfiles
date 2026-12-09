# Dotfiles

<img src="docs/assets/dotfiles-mark.svg" alt="" width="88" height="88">

**Personal, portable developer environment** — shell startup, XDG app configs,
editors, terminals, and CI-backed quality checks. Every machine keeps one clone
at `~/Projects/dotfiles` and symlinks its configs against it — no one-off paths
baked into the tree.

[![MIT License](https://img.shields.io/github/license/garretpatten/dotfiles?style=flat-square&label=license&color=458588)](./LICENSE)
[![Quality checks](https://img.shields.io/github/actions/workflow/status/garretpatten/dotfiles/quality-checks.yaml?branch=master&style=flat-square&label=quality&logo=github)](https://github.com/garretpatten/dotfiles/actions/workflows/quality-checks.yaml)
[![Security checks](https://img.shields.io/github/actions/workflow/status/garretpatten/dotfiles/security-guardrails.yaml?branch=master&style=flat-square&label=security&logo=github)](https://github.com/garretpatten/dotfiles/actions/workflows/security-guardrails.yaml)
[![OpenSSF Scorecard](https://img.shields.io/badge/OpenSSF-Scorecard-101828?style=flat-square&logo=openssf)](https://securityscorecards.dev/viewer/?uri=github.com/garretpatten/dotfiles)
[![Last commit](https://img.shields.io/github/last-commit/garretpatten/dotfiles?style=flat-square&label=updated)](https://github.com/garretpatten/dotfiles/commits/master/)

## Layout

Provisioning symlinks entire trees against the clone without per-file mapping:

- **`config/`** — XDG-style application configs (Neovim, Ghostty, Zellij,
  Alacritty, Kitty, Oh My Posh themes, etc.). Paths inside these files avoid
  machine-specific locations where possible (e.g. Neovim uses `stdpath()` for
  cache/state; Alacritty theme imports use `$HOME/.config/...`).
- **`home/`** — Dotfiles linked per file into the home directory (`.zshrc`,
  `.bashrc`, `.zshenv`, `.vimrc`). Tmux reads `~/.config/tmux/tmux.conf` via
  the `config/tmux` symlink. Link `home/.cargo/config.toml` per file — never
  the whole `.cargo` tree, which rustup owns.
- **`system/`** — Root-owned system configuration applied by the
  `*-setup-scripts` provisioning repositories (currently the apt snapshot
  cooldown kit, [system/apt-cooldown](./system/apt-cooldown/README.md)).

### XDG directories

`home/.zshrc` exports standard defaults when unset (XDG Base Directory spec):

| Variable          | Default              |
| ----------------- | -------------------- |
| `XDG_CONFIG_HOME` | `$HOME/.config`      |
| `XDG_DATA_HOME`   | `$HOME/.local/share` |
| `XDG_CACHE_HOME`  | `$HOME/.cache`       |
| `XDG_STATE_HOME`  | `$HOME/.local/state` |

Tools that respect these (including many terminals and Neovim) can find configs
under `~/.config` without littering `$HOME`.

## Machine model (standalone clone)

Machines do not vendor this repo — each keeps one persistent clone at
`~/Projects/dotfiles` and symlinks every config back to it:

- **Clone location**: the `*-setup-scripts` repositories clone this repo to
  `~/Projects/dotfiles` if absent (fast-forward if present) and record the path
  in **`~/.dotfiles_path`**. `home/.zshrc` resolves `DOTFILES` from that file at
  runtime, falling back to `~/Projects/dotfiles`.
- **Whole-dir symlinks** (`~/.config/<app>` → the clone's `config/<app>/`) for
  apps that write no state into their config dir: `alacritty`, `btop`,
  `fastfetch`, `githooks` (personal machines only — see
  [Work machines](#work-machines)), `kitty`, `lazygit`, `nvim`, `oh-my-posh`,
  `pip`, `tmux`, `uv`, `yazi`, `zellij`, `zsh`.
- **Hybrid** (real dir; selected entries symlinked into the clone) where apps
  write runtime state: `opencode` (`AGENTS.md`, `commands`,
  `opencode.jsonc`/`opencode.work.jsonc`, `skills`, `cli.json`) and `ghostty`
  (a machine-local `config` entry that
  `config-file`-includes `base.conf` plus `linux.conf` or `macos.conf`, with a
  `themes` symlink — Ghostty has no conditional includes, so per-OS selection
  happens at provision time).
- **home/ files** link per file (`~/.zshrc`, `~/.zshenv`, `~/.vimrc`,
  `~/.npmrc`); `~/.bashrc` is copy-if-missing so existing machines keep the
  distro default; `~/.bundle/config` stays machine-local.
- **Updates flow by pulling**: machines fast-forward the clone daily and re-run
  an idempotent link pass (scheduler and sync owned by the setup repos);
  whole-dir symlinks propagate instantly. Setup scripts create the links for
  fresh machines and never edit inside the clone.
- **Node tooling for this repo** (Prettier, markdownlint, etc.) uses
  **`package.json` here**; run `npm ci` inside the clone.

### Work machines

Machines carrying the `~/.machine_work` flag file (created by provisioning,
never by this repo) load work-only additions without forking the tree —
pushed and pulled everywhere, applied only where the flag exists:

- **`config/zsh/work.zsh`** — synced everywhere, sourced by `home/.zshrc`
  only where the flag exists.
- **`config/opencode/opencode.work.jsonc`** — synced everywhere; provisioning
  links it as `~/.config/opencode/opencode.jsonc` on work machines (Fireworks
  AI models instead of the personal opencode-go subscription).
- **`home/.npmrc.work`** — synced everywhere; provisioning links it as
  `~/.npmrc` on work machines (keeps the 7-day dependency cooldown while
  excluding the corporate `@ncino/*` package scope).
- **githooks stay machine-local on work machines** — company tooling/MDM
  deploys and owns them there, so provisioning skips the `config/githooks`
  link and never touches the global `core.hooksPath`.

Machine- and work-specific overrides and secrets live in `~/.local_extras`,
sourced by `home/.zshrc` and `home/.bashrc` when present — never in this repo.

## CI and supply chain

Pull requests run reusable workflows for **linting / formatting** (StyLua,
ShellCheck, Prettier, and the rest of the shared quality matrix) and **security**
(Semgrep, TruffleHog). **Dependabot** keeps GitHub Actions references current.
Contribution and automation notes for agents live in [`AGENTS.md`](./AGENTS.md).

## What's inside

### Terminal & Shell

- **Alacritty** — `config/alacritty/`
- **Ghostty** — `config/ghostty/`
- **Kitty** — `config/kitty/`
- **Zellij** — `config/zellij/`
- **Oh My Posh** — Prompt themes (`config/oh-my-posh/`)
- **PowerShell** — Cross-platform `pwsh` profile
  (`config/powershell/`, see its
  [README](./config/powershell/README.md))

### Editors

- **Neovim** — `config/nvim/`; plugins via
  [lazy.nvim](https://github.com/folke/lazy.nvim). Options live in
  **`lua/config/lazy.lua`** (`install.missing = true`,
  `change_detection.enabled = false` for non-interrupting installs and
  automation). **`lazy-lock.json`** is committed so plugin revisions match across
  machines. Example headless sync:
  `XDG_CONFIG_HOME=~/Projects/dotfiles/config nvim --headless "+Lazy! sync" +qa`
- **VS Code** — `vs-code/`

### Other

- **Fastfetch** — `config/fastfetch/` (OS-agnostic; the logo auto-selects per OS)
- **Yazi** — `config/yazi/`
- **Taskwarrior** — `taskwarrior/` (themes vendored in-repo)
- **OpenCode** — `config/opencode/` (AI agent config; config tree, skills, and
  scheduled-skill usage in
  [config/opencode/README.md](./config/opencode/README.md); Google Workspace
  MCP setup in [docs/opencode/README.md](./docs/opencode/README.md)). Work
  machines link the `opencode.work.jsonc` variant (see
  [Work machines](#work-machines)). Global skills live in
  `config/opencode/skills/` (`github-audit`, `github-security-issues`,
  `resolve-issue`, `sale-watch`, `morning-brief`, `cyber-security-brief`,
  `weekly-market-wrap`, `automation-health`, `week-ahead`, and the pinned
  [obsidian-skills] submodule). Consumers fetch the pinned
  skills with `git submodule update --init --recursive`; maintainers bump it
  intentionally (the `ups` alias) and commit the new pointer.

[obsidian-skills]: https://github.com/obsidianmd/obsidian-skills

## Usage

These are my personal configurations. Feel free to browse and adapt them for your
own use. Machine-specific settings can live in `~/.local_extras`, which is sourced
from `home/.zshrc` and `home/.bashrc` when present.

## License

MIT License — see [LICENSE](./LICENSE) for details.
