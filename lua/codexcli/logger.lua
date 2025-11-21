---@class CodexCLILogger
local M = {}

local levels = {
  DEBUG = 1,
  INFO = 2,
  WARN = 3,
  ERROR = 4,
}

local level_names = {
  [levels.DEBUG] = "DEBUG",
  [levels.INFO] = "INFO",
  [levels.WARN] = "WARN",
  [levels.ERROR] = "ERROR",
}

-- Default configuration
local config = {
  level = "info",
  enabled = true,
  file = nil,
}

---Initialize logger with configuration
---@param user_config table|nil Logger configuration
function M.setup(user_config)
  if user_config and user_config.logger then
    config = vim.tbl_extend("force", config, user_config.logger)
  end
end

---Get numeric level from string
---@param level_str string Level name
---@return number level Numeric level
local function get_level_num(level_str)
  local level_map = {
    debug = levels.DEBUG,
    info = levels.INFO,
    warn = levels.WARN,
    error = levels.ERROR,
  }
  return level_map[level_str:lower()] or levels.INFO
end

---Check if a message should be logged based on level
---@param msg_level number Message level
---@return boolean should_log Whether to log the message
local function should_log(msg_level)
  if not config.enabled then
    return false
  end
  return msg_level >= get_level_num(config.level)
end

---Format log message
---@param level string Level name
---@param context string Context/component
---@param message string Log message
---@return string formatted_message Formatted log message
local function format_message(level, context, message)
  local timestamp = os.date("%H:%M:%S")
  return string.format("[%s] CodexCLI.%s: %s", timestamp, context, message)
end

---Log message to appropriate output
---@param level_num number Numeric log level
---@param context string Context/component
---@param message string Log message
local function log_message(level_num, context, message)
  if not should_log(level_num) then
    return
  end

  local level_name = level_names[level_num] or "INFO"
  local formatted = format_message(level_name, context, message)

  -- Log to file if configured
  if config.file then
    local file = io.open(config.file, "a")
    if file then
      file:write(formatted .. "\n")
      file:close()
    end
  end

  -- Log to Neovim
  if level_num >= levels.ERROR then
    vim.notify(formatted, vim.log.levels.ERROR)
  elseif level_num >= levels.WARN then
    vim.notify(formatted, vim.log.levels.WARN)
  elseif level_num >= levels.INFO then
    vim.notify(formatted, vim.log.levels.INFO)
  else
    -- Debug messages go to messages history but don't show notifications
    vim.api.nvim_echo({{formatted, "Comment"}}, false, {})
  end
end

---Log debug message
---@param context string Context/component
---@param message string Log message
---@param ... any Additional format arguments
function M.debug(context, message, ...)
  if select("#", ...) > 0 then
    message = string.format(message, ...)
  end
  log_message(levels.DEBUG, context, message)
end

---Log info message
---@param context string Context/component
---@param message string Log message
---@param ... any Additional format arguments
function M.info(context, message, ...)
  if select("#", ...) > 0 then
    message = string.format(message, ...)
  end
  log_message(levels.INFO, context, message)
end

---Log warning message
---@param context string Context/component
---@param message string Log message
---@param ... any Additional format arguments
function M.warn(context, message, ...)
  if select("#", ...) > 0 then
    message = string.format(message, ...)
  end
  log_message(levels.WARN, context, message)
end

---Log error message
---@param context string Context/component
---@param message string Log message
---@param ... any Additional format arguments
function M.error(context, message, ...)
  if select("#", ...) > 0 then
    message = string.format(message, ...)
  end
  log_message(levels.ERROR, context, message)
end

return M