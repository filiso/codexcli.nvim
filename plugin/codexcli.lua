if vim.fn.has("nvim-0.8.0") ~= 1 then
  vim.api.nvim_err_writeln("Codex CLI requires Neovim >= 0.8.0")
  return
end

if vim.g.loaded_codexcli then
  return
end
vim.g.loaded_codexcli = 1

-- Load the main module
local main_module_ok, codexcli = pcall(require, "codexcli")
if not main_module_ok then
  vim.notify("Codex CLI: Failed to load main module. Plugin may not function correctly.", vim.log.levels.ERROR)
  return
end

-- Register commands immediately so they're available before setup() is called
-- The commands will auto-initialize the plugin with defaults if needed
if codexcli and type(codexcli._create_commands) == "function" then
  codexcli._create_commands()
else
  vim.notify("Codex CLI: Command registration failed - _create_commands not found", vim.log.levels.ERROR)
end

--- Example: In your `init.lua`, you can set `vim.g.codexcli_auto_setup = { auto_start = true }`
--- to automatically start Codex CLI when Neovim loads and customize configuration.
if vim.g.codexcli_auto_setup then
  vim.defer_fn(function()
    codexcli.setup(vim.g.codexcli_auto_setup)
  end, 0)
end