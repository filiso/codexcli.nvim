---@class CodexCLIConfig
---@field auto_start boolean Whether to automatically start the integration when setup is called
---@field connection_timeout number Timeout in milliseconds for connection attempts
---@field connection_wait_delay number Delay in milliseconds after connection before processing queue
---@field queue_timeout number Timeout in milliseconds for queued messages
---@field focus_after_send boolean Whether to focus terminal after sending a mention
---@field track_selection boolean Whether to track and send selection changes
---@field track_cursor_moves boolean Whether to track cursor movements (can impact performance)
---@field selection_debounce_ms number Debounce delay for cursor movement tracking in milliseconds
---@field visual_demotion_delay_ms number Delay in milliseconds before demoting visual selection
---@field terminal_cmd string Command to run Codex CLI
---@field env table Environment variables to set when running Codex CLI
---@field logger table Logger configuration
---@field models table Available models for selection

---@class PartialCodexCLIConfig
---@field auto_start? boolean
---@field connection_timeout? number
---@field connection_wait_delay? number
---@field queue_timeout? number
---@field focus_after_send? boolean
---@field track_selection? boolean
---@field track_cursor_moves? boolean
---@field selection_debounce_ms? number
---@field visual_demotion_delay_ms? number
---@field terminal_cmd? string
---@field env? table
---@field logger? table
---@field models? table

local M = {}

---Default configuration values
---@type CodexCLIConfig
M.defaults = {
  -- Core behavior
  auto_start = false,
  connection_timeout = 10000, -- 10 seconds
  connection_wait_delay = 200, -- 200ms delay after connection
  queue_timeout = 30000, -- 30 seconds for queued messages
  focus_after_send = false,
  track_selection = true,
  track_cursor_moves = false, -- Disabled by default for performance
  selection_debounce_ms = 250, -- Higher debounce for better performance
  visual_demotion_delay_ms = 100,

  -- Terminal integration
  terminal_cmd = "codex", -- OpenAI Codex CLI command
  env = {
    ENABLE_IDE_INTEGRATION = "true",
  },

  -- Logging
  logger = {
    level = "info", -- debug, info, warn, error
    enabled = true,
    file = nil, -- Optional log file path
  },

  -- Available models for selection
  models = {
    { name = "o1-mini (default)", value = "o1-mini" },
    { name = "o1-preview", value = "o1-preview" },
    { name = "o1-pro", value = "o1-pro" },
    { name = "gpt-4o", value = "gpt-4o" },
    { name = "gpt-4o-mini", value = "gpt-4o-mini" },
    { name = "gpt-4", value = "gpt-4" },
    { name = "gpt-4-turbo", value = "gpt-4-turbo" },
  },
}

---Apply user configuration to defaults
---@param user_config PartialCodexCLIConfig|nil User configuration
---@return CodexCLIConfig config Merged configuration
function M.apply(user_config)
  user_config = user_config or {}

  local config = vim.tbl_deep_extend("force", M.defaults, user_config)

  -- Validate configuration
  if type(config.connection_timeout) ~= "number" or config.connection_timeout <= 0 then
    config.connection_timeout = M.defaults.connection_timeout
  end

  if type(config.connection_wait_delay) ~= "number" or config.connection_wait_delay < 0 then
    config.connection_wait_delay = M.defaults.connection_wait_delay
  end

  if type(config.queue_timeout) ~= "number" or config.queue_timeout <= 0 then
    config.queue_timeout = M.defaults.queue_timeout
  end

  if type(config.visual_demotion_delay_ms) ~= "number" or config.visual_demotion_delay_ms < 0 then
    config.visual_demotion_delay_ms = M.defaults.visual_demotion_delay_ms
  end

  if type(config.selection_debounce_ms) ~= "number" or config.selection_debounce_ms < 10 then
    config.selection_debounce_ms = M.defaults.selection_debounce_ms
  end

  if type(config.track_cursor_moves) ~= "boolean" then
    config.track_cursor_moves = M.defaults.track_cursor_moves
  end

  -- Ensure terminal_cmd is not empty
  if type(config.terminal_cmd) ~= "string" or config.terminal_cmd == "" then
    config.terminal_cmd = M.defaults.terminal_cmd
  end

  -- Ensure env is a table
  if type(config.env) ~= "table" then
    config.env = M.defaults.env
  end

  -- Ensure logger is properly configured
  if type(config.logger) ~= "table" then
    config.logger = M.defaults.logger
  end

  -- Validate logger level
  local valid_levels = { "debug", "info", "warn", "error" }
  local level_valid = false
  for _, level in ipairs(valid_levels) do
    if config.logger.level == level then
      level_valid = true
      break
    end
  end
  if not level_valid then
    config.logger.level = M.defaults.logger.level
  end

  -- Ensure models is a table
  if type(config.models) ~= "table" then
    config.models = M.defaults.models
  end

  return config
end

return M