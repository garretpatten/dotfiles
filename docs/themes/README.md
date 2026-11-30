# UI themes (Gruvbox vs Everforest)

<!-- markdownlint-disable MD013 -->

If you **do not change anything**, you get **Gruvbox dark hard** consistently:
`DOTFILES_THEME` defaults in **`home/.zshrc`**,
Neovim **`config/nvim/lua/config/theme.lua`**, Ghostty uses **`themes/gruvbox-dark-hard-contrast`**,
Oh My Posh **`gruvbox-amro`**, Zellij **`gruvbox-dark`**, btop, tmux Gruvbox status (inline in **`config/tmux/tmux.conf`**),
Fastfetch accents, VS Code Gruvbox in **`vs-code/`**.

Everforest assets stay in-repo as alternates; switch only when you want to.

Everything below assumes you might override **`DOTFILES_THEME`** or individual app configs.

| Control                               | Values                    | Effect                |
| ------------------------------------- | ------------------------- | --------------------- |
| `DOTFILES_THEME` in **`home/.zshrc`** | `gruvbox` or `everforest` | Sets `DOTFILES_THEME` |

- **Oh My Posh**: **`config/zsh/oh-my-posh-theme.zsh`** (sourced from **`home/.zshrc`**) picks `config/oh-my-posh/themes/{gruvbox,everforest}-amro.omp.json`.
- **zsh-syntax-highlighting**: **`config/zsh/themes/<theme>-syntax.zsh`**, selected by `DOTFILES_THEME` in **`home/.zshrc`**.
- **Tmux**: **`~/.config/tmux/tmux.conf`** (self-contained: bindings, mouse, inline Gruvbox status, TPM) read via the **`config/tmux/`** symlink.
  Per-session override: `DOTFILES_THEME=everforest zsh`  
  Machine-only override (no git edits): add `export DOTFILES_THEME=everforest` to `~/.local_extras`.

## Neovim

Edit **`config/nvim/lua/config/theme.lua`**: return `"gruvbox"` or `"everforest"` (each has `lua/plugins/<name>.lua`). Run `:Lazy sync` after changing.

## Ghostty

### Touchpad scroll vs shell history (with tmux)

On macOS, **Ghostty** maps two-finger scroll to **arrow keys** when the app is in the **alternate screen** and the running program has **not** enabled mouse reporting (see [Ghostty discussion #4617](https://github.com/orgs/ghostty-org/discussions/4617)). **zsh** often binds `^[[A` / `^[[B` to **history search**, so scrolling feels like “command history” instead of **scrollback**.

**Fix (used here):** `set -g mouse on` in tmux (**`config/tmux/tmux.conf`**) so tmux captures wheel events. Reload: `prefix` + `r`.

### Theme files

**`config/ghostty/base.conf`** sets **`theme = gruvbox-dark-hard-contrast`** (palette **`themes/gruvbox-dark-hard-contrast`**).
Machines keep a real **`~/.config/ghostty/`** dir whose `config` entry `config-file`-includes **`base.conf`** plus the OS variant (**`linux.conf`** / **`macos.conf`**), with a **`themes`** symlink to the clone — Ghostty has no conditional includes, so per-OS selection happens at provision time.

## btop

- Themes: `config/btop/themes/gruvbox_dark_hard.theme`, `everforest_dark_hard.theme`
- Set **`color_theme`** in `config/btop/btop.conf` to match the filename (see comment in that file).

## fastfetch

- Active: `config/fastfetch/config.jsonc` (OS-agnostic — the builtin logo auto-selects per distro; Gruvbox accent colors).

## Oh My Posh JSON

Both prompts live under **`config/oh-my-posh/themes/`**. Validate with:

```bash
jq -e . < config/oh-my-posh/themes/gruvbox-amro.omp.json
jq -e . < config/oh-my-posh/themes/everforest-amro.omp.json
```

## Tmux layout

- **`config/tmux/tmux.conf`** — self-contained and canonical: bindings, mouse (**`mouse on`** for Ghostty scroll — see **Ghostty** above), inline Gruvbox status theme, resurrect + continuum via TPM.
