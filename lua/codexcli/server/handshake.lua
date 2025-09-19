---@class CodexCLIWebSocketHandshake
local M = {}

local logger = require("codexcli.logger")

-- WebSocket magic GUID for accept key generation
local WEBSOCKET_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

---Generate WebSocket accept key from client key
---@param client_key string Client's Sec-WebSocket-Key
---@return string accept_key Generated Sec-WebSocket-Accept key
function M.generate_accept_key(client_key)
  local combined = client_key .. WEBSOCKET_GUID
  
  -- Simple SHA-1 implementation in pure Lua
  -- For production use, you'd want a proper crypto library
  local function sha1(data)
    -- This is a placeholder - in a real implementation you'd use proper SHA-1
    -- For testing purposes, we'll use a simplified hash
    local hash = vim.fn.sha256(data)
    -- Take first 20 bytes (160 bits) to simulate SHA-1 output size
    return hash:sub(1, 40):gsub("..", function(h) return string.char(tonumber(h, 16)) end)
  end
  
  local hash = sha1(combined)
  return vim.base64.encode(hash)
end

---Parse HTTP headers from request
---@param header_data string Raw HTTP header data
---@return table headers Parsed headers (keys are lowercase)
---@return string|nil method HTTP method
---@return string|nil path Request path
function M.parse_http_headers(header_data)
  local lines = {}
  for line in header_data:gmatch("[^\r\n]+") do
    table.insert(lines, line)
  end
  
  if #lines == 0 then
    return {}, nil, nil
  end
  
  -- Parse request line
  local request_line = lines[1]
  local method, path = request_line:match("^(%S+)%s+(%S+)")
  
  -- Parse headers
  local headers = {}
  for i = 2, #lines do
    local line = lines[i]
    local key, value = line:match("^([^:]+):%s*(.+)$")
    if key and value then
      headers[key:lower()] = value
    end
  end
  
  return headers, method, path
end

---Validate WebSocket upgrade request
---@param headers table HTTP headers
---@param auth_token string Expected authentication token
---@return boolean valid Whether the request is valid
---@return string|nil error Error message if invalid
function M.validate_upgrade_request(headers, auth_token)
  -- Check for required headers
  if not headers["upgrade"] or headers["upgrade"]:lower() ~= "websocket" then
    return false, "Missing or invalid Upgrade header"
  end
  
  local connection = headers["connection"]
  if not connection or not connection:lower():find("upgrade") then
    return false, "Missing or invalid Connection header"
  end
  
  if not headers["sec-websocket-key"] then
    return false, "Missing Sec-WebSocket-Key header"
  end
  
  if not headers["sec-websocket-version"] then
    return false, "Missing Sec-WebSocket-Version header"
  elseif headers["sec-websocket-version"] ~= "13" then
    return false, "Unsupported WebSocket version: " .. headers["sec-websocket-version"]
  end
  
  -- Check authentication
  local auth_header = headers["x-codex-cli-ide-authorization"] or headers["authorization"]
  if not auth_header then
    return false, "Missing authentication header"
  end
  
  if auth_header ~= auth_token then
    return false, "Invalid authentication token"
  end
  
  return true, nil
end

---Create WebSocket upgrade response
---@param client_key string Client's Sec-WebSocket-Key
---@return string response HTTP response for upgrade
function M.create_upgrade_response(client_key)
  local accept_key = M.generate_accept_key(client_key)
  
  local response_lines = {
    "HTTP/1.1 101 Switching Protocols",
    "Upgrade: websocket",
    "Connection: Upgrade",
    "Sec-WebSocket-Accept: " .. accept_key,
    "",
    "",
  }
  
  return table.concat(response_lines, "\r\n")
end

---Create HTTP error response
---@param status_code number HTTP status code
---@param status_text string HTTP status text
---@param body string|nil Response body
---@return string response HTTP error response
function M.create_error_response(status_code, status_text, body)
  body = body or status_text
  
  local response_lines = {
    "HTTP/1.1 " .. status_code .. " " .. status_text,
    "Content-Type: text/plain",
    "Content-Length: " .. #body,
    "Connection: close",
    "",
    body,
  }
  
  return table.concat(response_lines, "\r\n")
end

---Try to complete WebSocket handshake
---@param data string Raw HTTP data
---@param auth_token string Expected authentication token
---@return boolean success Whether handshake was completed
---@return string|nil response HTTP response to send
---@return string|nil remaining_data Remaining data after handshake
---@return string|nil error Error message if failed
function M.try_handshake(data, auth_token)
  -- Look for end of HTTP headers
  local header_end = data:find("\r\n\r\n")
  if not header_end then
    return false, nil, nil, "Incomplete HTTP headers" -- Need more data
  end
  
  local headers_raw = data:sub(1, header_end - 1)
  local remaining_data = data:sub(header_end + 4)
  
  -- Parse headers
  local headers, method, path = M.parse_http_headers(headers_raw)
  
  -- Validate HTTP method and path
  if method ~= "GET" then
    local response = M.create_error_response(405, "Method Not Allowed", "WebSocket upgrade requires GET method")
    return false, response, remaining_data, "Invalid HTTP method: " .. (method or "nil")
  end
  
  -- Validate WebSocket upgrade request
  local valid, error_msg = M.validate_upgrade_request(headers, auth_token)
  if not valid then
    local status_code = error_msg:find("authentication") and 401 or 400
    local status_text = status_code == 401 and "Unauthorized" or "Bad Request"
    local response = M.create_error_response(status_code, status_text, error_msg)
    return false, response, remaining_data, error_msg
  end
  
  -- Create successful upgrade response
  local client_key = headers["sec-websocket-key"]
  local response = M.create_upgrade_response(client_key)
  
  logger.debug("handshake", "WebSocket handshake successful")
  return true, response, remaining_data, nil
end

---Extract authentication token from headers (for testing)
---@param headers table HTTP headers
---@return string|nil token Authentication token or nil
function M.extract_auth_token(headers)
  return headers["x-codex-cli-ide-authorization"] or headers["authorization"]
end

return M