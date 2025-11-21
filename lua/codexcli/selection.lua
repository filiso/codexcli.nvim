---@class CodexCLISelection
local M = {}

local logger = require("codexcli.logger")

-- Selection tracking state
local selection_state = {
  enabled = false,
  server = nil,
  timer = nil,
  visual_demotion_delay_ms = 100,
  selection_debounce_ms = 250,
  track_cursor_moves = false,
  last_selection = nil,
}

---Enable selection tracking
---@param server table WebSocket server instance
---@param visual_demotion_delay_ms number Delay before demoting visual selection
---@param selection_debounce_ms number|nil Debounce delay for cursor tracking (default: 250ms)
---@param track_cursor_moves boolean|nil Whether to track cursor movements (default: false)
function M.enable(server, visual_demotion_delay_ms, selection_debounce_ms, track_cursor_moves)
  if selection_state.enabled then
    return
  end

  selection_state.enabled = true
  selection_state.server = server
  selection_state.visual_demotion_delay_ms = visual_demotion_delay_ms or 100
  selection_state.selection_debounce_ms = selection_debounce_ms or 250
  selection_state.track_cursor_moves = track_cursor_moves or false

  -- Set up selection tracking autocmds
  local group = vim.api.nvim_create_augroup("CodexCLISelection", { clear = true })

  -- Only track cursor movements if explicitly enabled (can impact performance)
  if selection_state.track_cursor_moves then
    vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
      group = group,
      callback = function()
        -- Only track if Codex is connected to avoid unnecessary overhead
        local main_module = require("codexcli")
        if main_module.is_codex_connected() then
          M._debounce_selection_update()
        end
      end,
      desc = "Track cursor movements for Codex CLI (when connected)",
    })
    logger.debug("selection", "Cursor movement tracking enabled (debounce: " .. selection_state.selection_debounce_ms .. "ms)")
  end

  -- Track visual mode changes (always enabled when selection tracking is on)
  vim.api.nvim_create_autocmd("ModeChanged", {
    group = group,
    callback = function()
      M._handle_mode_change()
    end,
    desc = "Track mode changes for Codex CLI",
  })

  logger.debug("selection", "Selection tracking enabled")
end

---Disable selection tracking
function M.disable()
  if not selection_state.enabled then
    return
  end

  selection_state.enabled = false
  selection_state.server = nil

  -- Stop timer if running
  if selection_state.timer then
    selection_state.timer:stop()
    selection_state.timer:close()
    selection_state.timer = nil
  end

  -- Clear autocmds
  pcall(vim.api.nvim_del_augroup_by_name, "CodexCLISelection")

  logger.debug("selection", "Selection tracking disabled")
end

---Debounce selection updates to avoid spam
function M._debounce_selection_update()
  if not selection_state.enabled then
    return
  end

  -- Cancel existing timer
  if selection_state.timer then
    selection_state.timer:stop()
    selection_state.timer:close()
  end

  -- Set new timer
  selection_state.timer = vim.loop.new_timer()
  selection_state.timer:start(selection_state.selection_debounce_ms, 0, vim.schedule_wrap(function()
    M._send_selection_update()
    if selection_state.timer then
      selection_state.timer:close()
      selection_state.timer = nil
    end
  end))
end

---Handle mode changes (entering/leaving visual mode)
function M._handle_mode_change()
  if not selection_state.enabled then
    return
  end

  local mode = vim.fn.mode()
  local is_visual = mode == "v" or mode == "V" or mode == "\22" -- \22 is Ctrl-V

  if is_visual then
    -- Entering visual mode - send immediate update
    vim.defer_fn(function()
      M._send_selection_update()
    end, 10)
  else
    -- Leaving visual mode - send with demotion delay
    vim.defer_fn(function()
      M._send_selection_update()
    end, selection_state.visual_demotion_delay_ms)
  end
end

---Send current selection to Codex CLI
function M._send_selection_update()
  if not selection_state.enabled or not selection_state.server then
    return
  end

  local selection_info = M._get_current_selection()
  if not selection_info then
    return
  end

  -- Check if selection has changed
  if selection_state.last_selection and M._selections_equal(selection_state.last_selection, selection_info) then
    return -- No change, don't send duplicate
  end

  selection_state.last_selection = selection_info

  -- Send selection update to server
  local params = {
    text = selection_info.text,
    filePath = selection_info.file_path,
    fileUrl = "file://" .. selection_info.file_path,
    selection = {
      start = {
        line = selection_info.start_line,
        character = selection_info.start_char,
      },
      ["end"] = {
        line = selection_info.end_line,
        character = selection_info.end_char,
      },
      isEmpty = selection_info.is_empty,
    },
  }

  local success = selection_state.server.broadcast("selection_changed", params)
  if success then
    logger.debug("selection", string.format("Sent selection update: %s:%d-%d", 
      selection_info.file_path, selection_info.start_line + 1, selection_info.end_line + 1))
  end
end

---Get current selection information
---@return table|nil selection Selection information or nil if no valid selection
function M._get_current_selection()
  local bufnr = vim.api.nvim_get_current_buf()
  local file_path = vim.api.nvim_buf_get_name(bufnr)

  if file_path == "" then
    return nil -- No file associated with buffer
  end

  -- Get cursor position
  local cursor_pos = vim.api.nvim_win_get_cursor(0)
  local cursor_line = cursor_pos[1] - 1 -- Convert to 0-indexed
  local cursor_col = cursor_pos[2]

  -- Check if we're in visual mode
  local mode = vim.fn.mode()
  local is_visual = mode == "v" or mode == "V" or mode == "\22"

  local start_line, start_char, end_line, end_char, text

  if is_visual then
    -- Get visual selection
    local start_pos = vim.fn.getpos("'<")
    local end_pos = vim.fn.getpos("'>")
    
    start_line = start_pos[2] - 1 -- Convert to 0-indexed
    start_char = start_pos[3] - 1
    end_line = end_pos[2] - 1
    end_char = end_pos[3] - 1

    -- Get selected text
    local lines = vim.api.nvim_buf_get_lines(bufnr, start_line, end_line + 1, false)
    if #lines == 1 then
      text = lines[1]:sub(start_char + 1, end_char + 1)
    else
      -- Multi-line selection
      lines[1] = lines[1]:sub(start_char + 1)
      lines[#lines] = lines[#lines]:sub(1, end_char + 1)
      text = table.concat(lines, "\n")
    end
  else
    -- No visual selection, use cursor position
    start_line = cursor_line
    start_char = cursor_col
    end_line = cursor_line
    end_char = cursor_col
    text = ""
  end

  return {
    file_path = file_path,
    start_line = start_line,
    start_char = start_char,
    end_line = end_line,
    end_char = end_char,
    text = text,
    is_empty = text == "",
  }
end

---Compare two selections for equality
---@param sel1 table First selection
---@param sel2 table Second selection
---@return boolean equal Whether selections are equal
function M._selections_equal(sel1, sel2)
  return sel1.file_path == sel2.file_path
    and sel1.start_line == sel2.start_line
    and sel1.start_char == sel2.start_char
    and sel1.end_line == sel2.end_line
    and sel1.end_char == sel2.end_char
    and sel1.text == sel2.text
end

---Send @ mention for visual selection (for manual commands)
---@param line1 number|nil Start line (1-indexed)
---@param line2 number|nil End line (1-indexed)
---@return boolean success Whether the mention was sent successfully
function M.send_at_mention_for_visual_selection(line1, line2)
  local bufnr = vim.api.nvim_get_current_buf()
  local file_path = vim.api.nvim_buf_get_name(bufnr)

  if file_path == "" then
    logger.error("selection", "No file associated with current buffer")
    return false
  end

  local start_line, end_line = nil, nil

  if line1 and line2 then
    -- Use provided range (convert to 0-indexed)
    start_line = line1 - 1
    end_line = line2 - 1
  else
    -- Try to get visual selection marks
    local start_pos = vim.fn.getpos("'<")
    local end_pos = vim.fn.getpos("'>")
    
    if start_pos[2] > 0 and end_pos[2] > 0 then
      start_line = start_pos[2] - 1 -- Convert to 0-indexed
      end_line = end_pos[2] - 1
    end
  end

  -- Send @ mention
  local main_module = require("codexcli")
  local success, error_msg = main_module.send_at_mention(file_path, start_line, end_line, "selection")
  
  if not success then
    logger.error("selection", "Failed to send @ mention: " .. (error_msg or "unknown error"))
    return false
  end

  logger.info("selection", "Sent @ mention for selection in " .. file_path)
  return true
end

return M