---@class CodexCLITerminal
local M = {}

local logger = require("codexcli.logger")

-- Terminal state
local terminal_state = {
  bufnr = nil,
  winnr = nil,
  terminal_cmd = "codex",
  terminal_opts = {},
  env = {},
}

---Setup terminal configuration
---@param opts table|nil Terminal options
---@param cmd string|nil Command to run
---@param env table|nil Environment variables
function M.setup(opts, cmd, env)
  terminal_state.terminal_opts = opts or {}
  terminal_state.terminal_cmd = cmd or "codex"
  terminal_state.env = env or {}
  
  logger.debug("terminal", "Terminal setup complete - cmd: " .. terminal_state.terminal_cmd)
end

---Get the active terminal buffer number
---@return number|nil bufnr Terminal buffer number if active
function M.get_active_terminal_bufnr()
  return terminal_state.bufnr
end

---Check if terminal is visible
---@return boolean visible Whether terminal is currently visible
function M.is_visible()
  if not terminal_state.bufnr or not vim.api.nvim_buf_is_valid(terminal_state.bufnr) then
    return false
  end
  
  local wins = vim.fn.win_findbuf(terminal_state.bufnr)
  return #wins > 0
end

---Build command with environment variables
---@param cmd_args string|nil Additional command arguments
---@return string command Full command to execute
local function build_command(cmd_args)
  local env_vars = {}
  
  -- Add configured environment variables
  for key, value in pairs(terminal_state.env) do
    table.insert(env_vars, key .. "=" .. value)
  end
  
  -- Set the WebSocket port if we have one
  local main_module = require("codexcli")
  if main_module.state.port then
    table.insert(env_vars, "CODEX_CLI_SSE_PORT=" .. tostring(main_module.state.port))
  end
  
  local env_string = ""
  if #env_vars > 0 then
    env_string = table.concat(env_vars, " ") .. " "
  end
  
  local base_cmd = terminal_state.terminal_cmd
  local args = cmd_args and (" " .. cmd_args) or ""
  
  return env_string .. base_cmd .. args
end

---Open terminal in a vertical split
---@param opts table|nil Terminal options (unused for now)
---@param cmd_args string|nil Additional command arguments
function M.open(opts, cmd_args)
  opts = opts or {}
  
  -- If terminal already exists and is valid, just show it
  if terminal_state.bufnr and vim.api.nvim_buf_is_valid(terminal_state.bufnr) then
    if not M.is_visible() then
      -- Create new empty window for existing buffer
      vim.cmd("vnew")
      local winnr = vim.api.nvim_get_current_win()
      vim.api.nvim_win_set_buf(winnr, terminal_state.bufnr)
      terminal_state.winnr = winnr
    end
    
    -- Focus the terminal window
    local wins = vim.fn.win_findbuf(terminal_state.bufnr)
    if #wins > 0 then
      vim.api.nvim_set_current_win(wins[1])
    end
    
    return
  end
  
  -- Create new terminal
  vim.cmd("vsplit")
  local winnr = vim.api.nvim_get_current_win()
  
  local full_cmd = build_command(cmd_args)
  logger.debug("terminal", "Starting terminal with command: " .. full_cmd)
  
  vim.fn.termopen(full_cmd, {
    on_exit = function(_, exit_code, _)
      logger.debug("terminal", "Terminal exited with code: " .. exit_code)
      terminal_state.bufnr = nil
      terminal_state.winnr = nil
    end,
  })
  
  local bufnr = vim.api.nvim_get_current_buf()
  terminal_state.bufnr = bufnr
  terminal_state.winnr = winnr
  
  -- Set buffer options for terminal
  vim.bo[bufnr].buflisted = false
  vim.bo[bufnr].bufhidden = "wipe"
  
  -- Set window options
  vim.wo[winnr].number = false
  vim.wo[winnr].relativenumber = false
  vim.wo[winnr].signcolumn = "no"
  
  logger.info("terminal", "Codex CLI terminal opened")
end

---Close the terminal
function M.close()
  if terminal_state.bufnr and vim.api.nvim_buf_is_valid(terminal_state.bufnr) then
    -- Kill the terminal job
    local job_id = vim.bo[terminal_state.bufnr].channel
    if job_id then
      vim.fn.jobstop(job_id)
    end
    
    -- Close all windows showing this buffer
    local wins = vim.fn.win_findbuf(terminal_state.bufnr)
    for _, winnr in ipairs(wins) do
      vim.api.nvim_win_close(winnr, false)
    end
    
    terminal_state.bufnr = nil
    terminal_state.winnr = nil
    
    logger.info("terminal", "Codex CLI terminal closed")
  end
end

---Toggle terminal visibility
---@param opts table|nil Terminal options
---@param cmd_args string|nil Additional command arguments
function M.simple_toggle(opts, cmd_args)
  if M.is_visible() then
    M.close()
  else
    M.open(opts, cmd_args)
  end
end

---Ensure terminal is visible (open if not visible, don't toggle)
function M.ensure_visible()
  if not M.is_visible() then
    M.open()
  end
end

---Focus the terminal if visible, otherwise open it
---@param opts table|nil Terminal options
---@param cmd_args string|nil Additional command arguments
function M.focus_toggle(opts, cmd_args)
  if M.is_visible() then
    -- If terminal is visible, check if it's focused
    local wins = vim.fn.win_findbuf(terminal_state.bufnr)
    if #wins > 0 then
      local current_win = vim.api.nvim_get_current_win()
      if current_win == wins[1] then
        -- Terminal is focused, close it
        M.close()
      else
        -- Terminal is visible but not focused, focus it
        vim.api.nvim_set_current_win(wins[1])
      end
    end
  else
    -- Terminal not visible, open it
    M.open(opts, cmd_args)
  end
end

return M