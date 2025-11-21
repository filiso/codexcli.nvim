---@brief [[
--- Codex CLI Neovim Integration
--- This plugin integrates OpenAI's Codex CLI with Neovim, enabling
--- seamless AI-assisted coding experiences directly in Neovim.
---@brief ]]

---@module 'codexcli'
local M = {}

local logger = require("codexcli.logger")

--- Current plugin version
---@type CodexCLIVersion
M.version = {
  major = 0,
  minor = 1,
  patch = 0,
  prerelease = nil,
  string = function(self)
    local version = string.format("%d.%d.%d", self.major, self.minor, self.patch)
    if self.prerelease then
      version = version .. "-" .. self.prerelease
    end
    return version
  end,
}

-- Module state
---@type CodexCLIState
M.state = {
  config = require("codexcli.config").defaults,
  server = nil,
  port = nil,
  auth_token = nil,
  initialized = false,
  mention_queue = {},
  mention_timer = nil,
  connection_timer = nil,
}

---Check if Codex CLI is connected to WebSocket server
---@return boolean connected Whether Codex CLI has active connections
function M.is_codex_connected()
  if not M.state.server then
    return false
  end

  local server_module = require("codexcli.server.init")
  local status = server_module.get_status()
  if not status.running then
    return false
  end

  -- Check for connected clients with completed handshake
  if status.clients and #status.clients > 0 then
    for _, info in ipairs(status.clients) do
      if info.handshake_complete == true then
        return true
      end
    end
    return false
  else
    return status.client_count and status.client_count > 0
  end
end

---Send @ mention to Codex CLI, handling connection state automatically
---@param file_path string The file path to send
---@param start_line number|nil Start line (0-indexed for Codex)
---@param end_line number|nil End line (0-indexed for Codex)
---@param context string|nil Context for logging
---@return boolean success Whether the operation was successful
---@return string|nil error Error message if failed
function M.send_at_mention(file_path, start_line, end_line, context)
  context = context or "command"

  if not M.state.server then
    logger.error(context, "Codex CLI integration is not running")
    return false, "Codex CLI integration is not running"
  end

  -- For now, just broadcast immediately (we'll implement queuing later)
  local params = {
    filePath = file_path,
    lineStart = start_line,
    lineEnd = end_line,
  }

  local broadcast_success = M.state.server.broadcast("at_mentioned", params)
  if broadcast_success then
    logger.debug(context, "Sent @ mention: " .. file_path)
    return true, nil
  else
    local error_msg = "Failed to broadcast file " .. file_path
    logger.error(context, error_msg)
    return false, error_msg
  end
end

---Create the VimLeavePre autocmd for cleanup
---@private
local function create_shutdown_autocmd()
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("CodexCLIShutdown", { clear = true }),
    callback = function()
      if M.state.server then
        M.stop()
      end
    end,
    desc = "Automatically stop Codex CLI integration when exiting Neovim",
  })
end

---Apply configuration and setup modules
---@private
---@param opts table Configuration options
local function apply_configuration(opts)
  local config = require("codexcli.config")
  M.state.config = config.apply(opts)

  logger.setup(M.state.config)

  -- Setup terminal module
  local terminal_setup_ok, terminal_module = pcall(require, "codexcli.terminal")
  if terminal_setup_ok then
    if type(terminal_module.setup) == "function" then
      terminal_module.setup(opts.terminal, M.state.config.terminal_cmd, M.state.config.env)
    end
  else
    logger.error("init", "Failed to load codexcli.terminal module for setup.")
  end
end

---Ensure the plugin is initialized with defaults if not already initialized
---@private
---@return boolean success Whether initialization was successful
function M._ensure_initialized()
  if M.state.initialized then
    return true
  end

  -- Initialize with defaults
  local ok, err = pcall(apply_configuration, {})
  if not ok then
    logger.error("init", "Failed to initialize plugin during apply_configuration: " .. tostring(err))
    return false
  end

  -- Create shutdown autocmd
  create_shutdown_autocmd()

  M.state.initialized = true
  return true
end

---Set up the plugin with user configuration
---@param opts table|nil Optional configuration table to override defaults.
---@return table module The plugin module
function M.setup(opts)
  opts = opts or {}

  -- If already initialized, just update the config
  if M.state.initialized then
    apply_configuration(opts)
    -- Handle auto_start if configured and not already started
    if M.state.config and M.state.config.auto_start and not M.state.server then
      M.start(false) -- Suppress notification on auto-start
    end
    return M
  end

  -- First time initialization
  apply_configuration(opts)

  -- Handle auto_start if configured
  if M.state.config and M.state.config.auto_start and not M.state.server then
    M.start(false) -- Suppress notification on auto-start
  end

  -- Commands are registered in plugin/codexcli.lua during plugin load
  -- This design allows commands to work before setup() is called

  -- Create shutdown autocmd (only on first initialization)
  create_shutdown_autocmd()

  M.state.initialized = true
  return M
end

---Start the Codex CLI integration
---@param show_startup_notification? boolean Whether to show a notification upon successful startup (defaults to true)
---@return boolean success Whether the operation was successful
---@return number|string port_or_error The WebSocket port if successful, or error message if failed
function M.start(show_startup_notification)
  if show_startup_notification == nil then
    show_startup_notification = true
  end
  if M.state.server then
    local msg = "Codex CLI integration is already running on port " .. tostring(M.state.port)
    logger.warn("init", msg)
    return false, "Already running"
  end

  local server = require("codexcli.server.init")
  local lockfile = require("codexcli.lockfile")

  -- Generate auth token
  local auth_token = lockfile.generate_auth_token()
  if not auth_token then
    logger.error("init", "Failed to generate authentication token")
    return false, "Failed to generate authentication token"
  end

  local success, result = server.start(M.state.config, auth_token)

  if not success then
    local error_msg = "Failed to start Codex CLI server: " .. (result or "unknown error")
    logger.error("init", error_msg)
    return false, error_msg
  end

  M.state.server = server
  M.state.port = tonumber(result)
  M.state.auth_token = auth_token

  local lock_success, lock_result = lockfile.create(M.state.port, auth_token)

  if not lock_success then
    server.stop()
    M.state.server = nil
    M.state.port = nil
    M.state.auth_token = nil

    local error_msg = "Failed to create lock file: " .. (lock_result or "unknown error")
    logger.error("init", error_msg)
    return false, error_msg
  end

  -- Enable selection tracking if configured
  if M.state.config.track_selection then
    local selection = require("codexcli.selection")
    selection.enable(
      M.state.server,
      M.state.config.visual_demotion_delay_ms,
      M.state.config.selection_debounce_ms,
      M.state.config.track_cursor_moves
    )
  end

  if show_startup_notification then
    logger.info("init", "Codex CLI integration started on port " .. tostring(M.state.port))
  end

  return true, M.state.port
end

---Stop the Codex CLI integration
---@return boolean success Whether the operation was successful
---@return string|nil error Error message if operation failed
function M.stop()
  if not M.state.server then
    logger.warn("init", "Codex CLI integration is not running")
    return false, "Not running"
  end

  local lockfile = require("codexcli.lockfile")
  local lock_success, lock_error = lockfile.remove(M.state.port)

  if not lock_success then
    logger.warn("init", "Failed to remove lock file: " .. lock_error)
  end

  -- Disable selection tracking if it was enabled
  if M.state.config.track_selection then
    local selection = require("codexcli.selection")
    selection.disable()
  end

  local success, error = M.state.server.stop()

  if not success then
    logger.error("init", "Failed to stop Codex CLI integration: " .. error)
    return false, error
  end

  M.state.server = nil
  M.state.port = nil
  M.state.auth_token = nil

  logger.info("init", "Codex CLI integration stopped")

  return true
end

---Set up user commands
---@private
function M._create_commands()
  vim.api.nvim_create_user_command("CodexCLIStart", function()
    if not M._ensure_initialized() then
      logger.error("command", "Failed to initialize plugin")
      return
    end
    M.start()
  end, {
    desc = "Start Codex CLI integration",
  })

  vim.api.nvim_create_user_command("CodexCLIStop", function()
    if not M._ensure_initialized() then
      logger.error("command", "Failed to initialize plugin")
      return
    end
    M.stop()
  end, {
    desc = "Stop Codex CLI integration",
  })

  vim.api.nvim_create_user_command("CodexCLIStatus", function()
    if not M._ensure_initialized() then
      logger.error("command", "Failed to initialize plugin")
      return
    end
    if M.state.server and M.state.port then
      logger.info("command", "Codex CLI integration is running on port " .. tostring(M.state.port))
    else
      logger.info("command", "Codex CLI integration is not running")
    end
  end, {
    desc = "Show Codex CLI integration status",
  })

  -- Add file to Codex context
  vim.api.nvim_create_user_command("CodexCLIAdd", function(opts)
    if not M._ensure_initialized() then
      logger.error("command", "Failed to initialize plugin")
      return
    end
    if not M.state.server then
      logger.error("command", "CodexCLIAdd: Codex CLI integration is not running.")
      return
    end

    if not opts.args or opts.args == "" then
      logger.error("command", "CodexCLIAdd: No file path provided")
      return
    end

    local function parse_args(str)
      local args = {}
      local i = 1
      while i <= #str do
        -- skip whitespace
        while i <= #str and str:sub(i,i):match("%s") do i = i + 1 end
        if i > #str then break end
        local c = str:sub(i,i)
        local arg = ""
        if c == '"' or c == "'" then
          local quote = c
          i = i + 1
          while i <= #str and str:sub(i,i) ~= quote do
            arg = arg .. str:sub(i,i)
            i = i + 1
          end
          i = i + 1 -- skip closing quote
        else
          while i <= #str and not str:sub(i,i):match("%s") do
            arg = arg .. str:sub(i,i)
            i = i + 1
          end
        end
        if #arg > 0 then table.insert(args, arg) end
      end
      return args
    end

    local args = parse_args(opts.args)
    local file_path = args[1]
    local start_line = args[2] and tonumber(args[2]) or nil
    local end_line = args[3] and tonumber(args[3]) or nil

    -- Convert from 1-indexed to 0-indexed for Codex
    local codex_start_line = start_line and (start_line - 1) or nil
    local codex_end_line = end_line and (end_line - 1) or nil

    file_path = vim.fn.expand(file_path)
    if vim.fn.filereadable(file_path) == 0 and vim.fn.isdirectory(file_path) == 0 then
      logger.error("command", "CodexCLIAdd: File or directory does not exist: " .. file_path)
      return
    end

    local success, error_msg = M.send_at_mention(file_path, codex_start_line, codex_end_line, "CodexCLIAdd")
    if not success then
      logger.error("command", "CodexCLIAdd: " .. (error_msg or "Failed to add file"))
    else
      logger.info("command", "CodexCLIAdd: Successfully added " .. file_path)
    end
  end, {
    nargs = "+",
    complete = "file",
    desc = "Add specified file or directory to Codex CLI context with optional line range",
  })

  -- Send current buffer/selection
  vim.api.nvim_create_user_command("CodexCLISend", function(opts)
    if not M._ensure_initialized() then
      logger.error("command", "Failed to initialize plugin")
      return
    end
    if not M.state.server then
      logger.error("command", "CodexCLISend: Codex CLI integration is not running.")
      return
    end

    local current_file = vim.api.nvim_buf_get_name(0)
    if current_file == "" then
      logger.error("command", "CodexCLISend: No file in current buffer")
      return
    end

    local start_line, end_line = nil, nil
    if opts.range and opts.range > 0 then
      start_line, end_line = opts.line1 - 1, opts.line2 - 1 -- Convert to 0-indexed
    end

    local success, error_msg = M.send_at_mention(current_file, start_line, end_line, "CodexCLISend")
    if not success then
      logger.error("command", "CodexCLISend: " .. (error_msg or "Failed to send file"))
    else
      local message = "CodexCLISend: Successfully sent " .. current_file
      if start_line ~= nil and end_line ~= nil then
        message = message .. " (lines " .. (start_line + 1) .. "-" .. (end_line + 1) .. ")"
      end
      logger.info("command", message)
    end
  end, {
    range = true,
    desc = "Send current buffer or selection to Codex CLI",
  })

  -- Terminal commands
  local terminal_ok, terminal = pcall(require, "codexcli.terminal")
  if terminal_ok then
    vim.api.nvim_create_user_command("CodexCLI", function(opts)
      if not M._ensure_initialized() then
        logger.error("command", "Failed to initialize plugin")
        return
      end
      local current_mode = vim.fn.mode()
      if current_mode == "v" or current_mode == "V" or current_mode == "\22" then
        vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
      end
      local cmd_args = opts.args and opts.args ~= "" and opts.args or nil
      terminal.simple_toggle({}, cmd_args)
    end, {
      nargs = "*",
      desc = "Toggle the Codex CLI terminal window with optional arguments",
    })

    vim.api.nvim_create_user_command("CodexCLIOpen", function(opts)
      if not M._ensure_initialized() then
        logger.error("command", "Failed to initialize plugin")
        return
      end
      local cmd_args = opts.args and opts.args ~= "" and opts.args or nil
      terminal.open({}, cmd_args)
    end, {
      nargs = "*",
      desc = "Open the Codex CLI terminal window with optional arguments",
    })

    vim.api.nvim_create_user_command("CodexCLIClose", function()
      if not M._ensure_initialized() then
        logger.error("command", "Failed to initialize plugin")
        return
      end
      terminal.close()
    end, {
      desc = "Close the Codex CLI terminal window",
    })
  end
end

---Get version information
---@return { version: string, major: integer, minor: integer, patch: integer, prerelease: string|nil }
function M.get_version()
  return {
    version = M.version:string(),
    major = M.version.major,
    minor = M.version.minor,
    patch = M.version.patch,
    prerelease = M.version.prerelease,
  }
end

return M