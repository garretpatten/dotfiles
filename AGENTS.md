# Agent instructions

Personal dotfiles: shell startup (`home/`), XDG app configs (`config/`), VS Code
snippets (`vs-code/`), and GitHub Actions CI. Prefer minimal, focused diffs that
match existing style in each touched tree.

## Repository standards

[garretpatten/github-standards](https://github.com/garretpatten/github-standards) is the
**canonical source of truth** for how every `garretpatten` repository must be structured
and maintained: license, security policy, contributing, community files, README
branding, CODEOWNERS, branch protection, pull requests, signed commits, Dependabot,
dependency hygiene, secret hygiene, workflow permissions, action pinning, repository
metadata, CI and quality, and exceptions.

- **Before starting any task**, read the current standards from the source of truth
  rather than from memory or a cached copy — they change over time. The standards index
  is at <https://github.com/garretpatten/github-standards#standards-files>; fetch raw
  files from
  `https://raw.githubusercontent.com/garretpatten/github-standards/master/<standard>.md`
  (via web fetch, `curl`, or `gh api`) and read every standard relevant to the task.
- **While working**, apply the standards to every change: workflows, dependency files,
  community files, repository metadata, and commit practices must conform to the
  standards as they exist at the time of the change.
- **When you detect drift** — this repository lagging behind a standard that changed —
  bring the repository back in line as part of normal work and call it out in your
  summary. If an update would be large or ambiguous, propose it instead of applying it
  silently.
- **Before finishing**, confirm the work satisfies the
  [verification](https://github.com/garretpatten/github-standards/blob/master/verification.md)
  standard and that local checks pass.
- For a full compliance review, use the `github-audit` skill, which audits a repository
  against these standards and reports numbered findings.

## Before you finish

**Do not consider work complete until local checks pass.** CI runs the reusable
[quality-checks](https://github.com/garretpatten/quality-checks) workflow on every
pull request (see `.github/workflows/quality-checks.yaml`). Mirror those linters
locally on files you changed (or on the whole repo when unsure).

1. Install Node dev deps once: `npm ci`
2. Run the relevant commands below (or the full checklist)
3. Fix reported issues; use formatters in **write** mode only when fixing
   Prettier/StyLua output, then re-run **check** mode

### Full local checklist

From the repository root, with common CLI tools installed (`shellcheck`,
`shfmt`, `yamllint`, `stylua`, `taplo`, `actionlint` as needed):

```bash
npm ci

npx prettier --check .
npx markdownlint-cli2 "**/*.md" "#node_modules"

yamllint -f standard .github .yamllint

find config/githooks -maxdepth 1 -type f \( -name 'pre-commit' -o -name '*.sh' -o -name '*.bash' -o -name '*.zsh' \) -exec shellcheck {} +

shfmt -d <changed shell files> # fix with: shfmt -w <files>

actionlint

stylua --check config/nvim

taplo check config/alacritty/alacritty.toml config/nvim/.stylua.toml

jq -e . < config/nvim/lazy-lock.json
jq -e . < package.json
jq -e . < vs-code/settings.json
jq -e . < .vscode/settings.json
jq -e . < .vscode/extensions.json
```

Run **ESLint**, **Ruff**, and **Hadolint** when you add or edit matching files
(`.js`/`.ts`, `.py`, Dockerfiles). CI enables them but they no-op when no
changed paths match.

### Per-tool reference (matches CI)

- **Prettier** — JS/TS, JSON, CSS, Markdown, YAML (`.prettierrc`, `.prettierignore`).
  Check: `npx prettier --check .` — Fix: `npx prettier --write .`
- **markdownlint-cli2** — `**/*.md`. Check:
  `npx markdownlint-cli2 "**/*.md" "#node_modules"` — Fix manually (`.markdownlint.yaml`)
- **yamllint** — `.yml`/`.yaml`. Check: `yamllint -f standard .github .yamllint`
- **ShellCheck** — `home/.bashrc`, `home/.zshrc`, `config/githooks/*`. Check:
  `find config/githooks -maxdepth 1 -type f \( -name 'pre-commit' -o -name '*.sh' -o -name '*.bash' -o -name '*.zsh' \) -exec shellcheck {} +` — Keep
  `# shellcheck` directives when intentional
- **shfmt** — changed shell files, the same set CI lints: `.sh`/`.bash`/`.zsh`
  extensions plus extensionless scripts detected by shebang. Check:
  `shfmt -d <files>` — Fix: `shfmt -w <files>`. Existing trees are not all
  canonical, so check only the files you changed, exactly like CI does.
- **actionlint** — `.github/workflows/`, `.github/actions/`. Check: `actionlint`
- **StyLua** — `config/nvim/**/*.lua`. Check: `stylua --check config/nvim` — Fix:
  `stylua config/nvim`
- **Taplo** — `*.toml`. Check: `taplo check <paths>` — Fix: `taplo fmt <paths>`
- **jq** — `*.json` syntax. Check: `jq -e . < file.json`
- **ESLint** — JS/TS when present. Check: `npx eslint <paths>` — Fix:
  `npx eslint --fix <paths>`
- **Ruff** — Python when present. Check: `ruff check <paths>` — Fix:
  `ruff check --fix <paths>`
- **Hadolint** — Dockerfiles when present. Check: `hadolint <Dockerfile>`

PR workflows only lint **changed** files; when editing locally, still run the
tools for the file types you touched so CI does not fail on unrelated paths.

## Repository layout

- **`config/`** — XDG configs (Neovim, terminals, themes). Neovim Lua lives under
  `config/nvim/`; format with StyLua. The OpenCode automation
  architecture (agents, skills, the runner library, the canonical
  run-state contract, and how to add an automation) is documented in
  `config/opencode/README.md`.
- **`home/`** — Dotfiles linked per file into `$HOME` (`.zshrc`, `.bashrc`,
  `.zshenv`, `.vimrc`, etc.). OS-specific zsh snippets:
  `config/zsh/{darwin,arch,fedora,ubuntu}.zsh`; work-only additions:
  `config/zsh/work.zsh`, sourced by `home/.zshrc` only where
  `~/.machine_work` exists.
- **`vs-code/`** — Editor settings reference (not always symlinked).

`home/.zshrc` defines `DOTFILES` by reading `~/.dotfiles_path` (fallback
`~/Projects/dotfiles`) and exports XDG defaults. Secrets belong in
`~/.local_extras`, not in this repo.

## Consumers (setup-scripts repos)

The `*-setup-scripts` repositories provision machines against a **standalone
clone** of this repo — never an embedded copy or submodule:

- Each machine keeps the clone at **`~/Projects/dotfiles`**; the setup scripts
  clone it if absent, fast-forward it if present, and record the path in
  **`~/.dotfiles_path`**.
- Provisioning links configs against the clone in tiers (see **`README.md`**):
  whole-dir `~/.config/<app>` symlinks for state-free apps, hybrids for
  `opencode`/`ghostty`, and per-file links for **`home/`**.
- **No pointer workflow**: changes land here and every machine sees them on
  the next pull. Setup scripts never edit inside the clone.
- **Lint/devdeps**: **`npm ci`** applies to **this** tree’s **`package.json`**;
  a setup repo’s **`npm`** install does not substitute.

## Conventions

- **Shell**: bash-compatible snippets in zsh files use `# shellcheck shell=bash`
  where needed. Match existing alias and comment style in `home/.zshrc`.
- **Markdown**: 2-space list indent (`.markdownlint.json` MD007). First-line H1
  headings in README-style docs; GitHub templates may disable MD041 via HTML
  comments.
- **YAML**: 80-column line length in workflows unless a `yamllint disable-line`
  comment is already used for long `uses:` URLs.
- **Lua (Neovim)**: 2 spaces, 100 columns (`.stylua.toml` in `config/nvim/`).
- **Commits**: Only when the user asks. Do not commit secrets (tokens, `pass`
  paths with real credentials).

## CI beyond linters

- **Quality**: `.github/workflows/quality-checks.yaml` — all linters listed above
  (`stylua_run`, `shellcheck_run`, etc.).
- **Security**: `.github/workflows/security-guardrails.yaml` — OpenGrep,
  supply-chain, and TruffleHog scans on pull requests. Avoid adding secrets or
  high-risk patterns.

Whenever a GitHub workflow is added, all GitHub Action pins in that workflow
should be updated to point to the full-length commit SHA of the most recent
release.

## Useful aliases (from `home/.zshrc`)

If the user’s environment sources this repo’s `home/.zshrc`:

- `mdlint` — markdownlint-cli2 on Markdown
- `prettier-fix` — `npx prettier --write .` (prefer `npx prettier --check .` before opening a PR)
