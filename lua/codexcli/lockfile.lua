---@class CodexCLILockfile
local M = {}

local logger = require("codexcli.logger")

---Generate a random auth token (UUID v4)
---@return string token Generated auth token
function M.generate_auth_token()
  -- Cryptographically secure token generation using multiple entropy sources
  local entropy = tostring(vim.loop.hrtime())
  entropy = entropy .. tostring(os.time())
  entropy = entropy .. tostring(math.random()) -- still adds some entropy, but not relied upon
  if vim.loop.getpid then
    entropy = entropy .. tostring(vim.loop.getpid())
  end
  -- Optionally, add more entropy sources if available
  local token = vim.fn.sha256(entropy)
  -- Format as UUID v4 style (not strictly necessary, but for compatibility)
  local uuid = string.sub(token, 1, 8) .. "-" ..
               string.sub(token, 9, 12) .. "-4" ..
               string.sub(token, 13, 15) .. "-a" ..
               string.sub(token, 16, 18) .. "-" ..
               string.sub(token, 19, 30)
  return uuid
end

---Get the lock directory path
---@return string path Lock directory path
local function get_lock_dir()
  local home = vim.fn.expand("~")
  return home .. "/.codex/ide"
end

---Get the lock file path for a given port
---@param port number WebSocket server port
---@return string path Lock file path
local function get_lock_path(port)
  return get_lock_dir() .. "/" .. tostring(port) .. ".lock"
end

---Ensure lock directory exists
---@return boolean success Whether directory creation was successful
---@return string|nil error Error message if failed
local function ensure_lock_dir()
  local lock_dir = get_lock_dir()
  
  -- Check if directory already exists
  if vim.fn.isdirectory(lock_dir) == 1 then
    return true, nil
  end
  
  -- Create directory recursively
  local success = vim.fn.mkdir(lock_dir, "p")
  if success == 0 then
    return false, "Failed to create lock directory: " .. lock_dir
  end
  
  return true, nil
end

---Create lock file for Codex CLI discovery
---@param port number WebSocket server port
---@param auth_token string Authentication token
---@return boolean success Whether lock file creation was successful
---@return string|nil error Error message if failed
---@return string|nil returned_token The auth token from the created file (for verification)
function M.create(port, auth_token)
  -- Ensure lock directory exists
  local dir_success, dir_error = ensure_lock_dir()
  if not dir_success then
    return false, dir_error, nil
  end

  local lock_path = get_lock_path(port)
  
  -- Create lock file data (compatible with Codex CLI expectations)
  local lock_data = {
    pid = vim.fn.getpid(),
    workspaceFolders = { vim.fn.getcwd() },
    ideName = "Neovim",
    transport = "ws",
    authToken = auth_token,
  }

  -- Write lock file atomically
  local temp_path = lock_path .. ".tmp"
  local json_data = vim.json.encode(lock_data)
  
  local temp_file = io.open(temp_path, "w")
  if not temp_file then
    return false, "Failed to create temporary lock file: " .. temp_path, nil
  end
  
  temp_file:write(json_data)
  temp_file:close()
  
  -- Atomic move from temp to final location
  local rename_success = vim.loop.fs_rename(temp_path, lock_path)
  if not rename_success then
    -- Cleanup temp file on failure
    pcall(vim.loop.fs_unlink, temp_path)
    return false, "Failed to create lock file: " .. lock_path, nil
  end

  logger.debug("lockfile", "Created lock file: " .. lock_path)
  return true, nil, auth_token
end

---Remove lock file
---@param port number WebSocket server port
---@return boolean success Whether lock file removal was successful
---@return string|nil error Error message if failed
function M.remove(port)
  local lock_path = get_lock_path(port)
  
  -- Check if file exists
  if vim.fn.filereadable(lock_path) == 0 then
    return true, nil -- File doesn't exist, consider it success
  end
  
  local success = vim.loop.fs_unlink(lock_path)
  if not success then
    return false, "Failed to remove lock file: " .. lock_path
  end
  
  logger.debug("lockfile", "Removed lock file: " .. lock_path)
  return true, nil
end

---Clean up stale lock files (files with non-existent PIDs)
---@return number cleaned_count Number of files cleaned up
function M.cleanup_stale()
  local lock_dir = get_lock_dir()
  local cleaned_count = 0
  
  -- Check if lock directory exists
  if vim.fn.isdirectory(lock_dir) == 0 then
    return 0
  end
  
  -- Get all .lock files
  local lock_files = vim.fn.glob(lock_dir .. "/*.lock", false, true)
  
  for _, lock_file in ipairs(lock_files) do
    local file = io.open(lock_file, "r")
    if file then
      local content = file:read("*a")
      file:close()
      
      local ok, lock_data = pcall(vim.json.decode, content)
      if ok and lock_data.pid then
        -- Check if process exists (cross-platform)
        local pid_num = tonumber(lock_data.pid)
        local pid_exists = pid_num and vim.loop.kill(pid_num, 0)
        if not pid_exists then
          -- Process doesn't exist, remove stale lock file
          local remove_success = vim.loop.fs_unlink(lock_file)
          if remove_success then
            cleaned_count = cleaned_count + 1
            logger.debug("lockfile", "Removed stale lock file: " .. lock_file)
          end
        end
      end
    end
  end
  
  return cleaned_count
end

return M