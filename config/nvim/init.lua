vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Ensure Homebrew Ruby (e.g. solargraph) is visible to Mason regardless of
-- how Neovim was launched (GUI, tmux, etc. may not source ~/.zshrc). Guarded
-- so non-Homebrew machines are unaffected; gem bin directories are globbed so
-- Ruby upgrades do not silently invalidate the path.
if vim.fn.isdirectory("/opt/homebrew/opt/ruby/bin") == 1 then
  local ruby_path = { "/opt/homebrew/opt/ruby/bin" }
  vim.list_extend(ruby_path, vim.fn.glob("/opt/homebrew/lib/ruby/gems/*/bin", false, true))
  vim.env.PATH = table.concat(ruby_path, ":") .. ":" .. vim.env.PATH
end

require("config")

local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local out = vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazypath,
  })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "lazy.nvim clone failed:\n", "ErrorMsg" },
      { out, "WarningMsg" },
    }, true, {})
  end
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup(require("config.lazy"))
