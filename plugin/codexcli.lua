if vim.fn.has("nvim-0.8.0") ~= 1 then
  vim.api.nvim_err_writeln("Codex CLI requires Neovim >= 0.8.0")
  return
end

if vim.g.loaded_codexcli then
  return
end
vim.g.loaded_codexcli = 1

--- Example: In your `init.lua`, you can set `vim.g.codexcli_auto_setup = { auto_start = true }`
--- to automatically start Codex CLI when Neovim loads.
if vim.g.codexcli_auto_setup then
  vim.defer_fn(function()
    require("codexcli").setup(vim.g.codexcli_auto_setup)
  end, 0)
end

-- Commands are registered in lua/codexcli/init.lua's _create_commands function
-- when require("codexcli").setup() is called.
-- This file (plugin/codexcli.lua) is primarily for the load guard
-- and the optional auto-setup mechanism.

local main_module_ok, _ = pcall(require, "codexcli")
if not main_module_ok then
  vim.notify("Codex CLI: Failed to load main module. Plugin may not function correctly.", vim.log.levels.ERROR)
end