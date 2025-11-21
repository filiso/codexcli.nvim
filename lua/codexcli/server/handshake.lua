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
  -- Minimal pure Lua SHA-1 implementation (from https://github.com/kikito/sha1.lua)
  local function sha1(data)
    -- This is a minimal SHA-1 implementation for handshake purposes
    local
      string_char, string_byte, string_sub, math_floor =
      string.char, string.byte, string.sub, math.floor

    local function leftrotate(n, b)
      return ((n << b) | (n >> (32 - b))) & 0xffffffff
    end

    local bytes = {string_byte(data, 1, #data)}
    local orig_len_in_bits = #bytes * 8
    table.insert(bytes, 0x80)
    while (#bytes % 64) ~= 56 do
      table.insert(bytes, 0)
    end
    for i = 1, 8 do
      table.insert(bytes, math_floor(orig_len_in_bits / 2 ^ (8 * (8 - i))) % 256)
    end

    local w = {}
    local h0, h1, h2, h3, h4 =
      0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0

    for chunk_start = 1, #bytes, 64 do
      for i = 0, 15 do
        w[i] = bytes[chunk_start + i * 4] * 2^24 +
               bytes[chunk_start + i * 4 + 1] * 2^16 +
               bytes[chunk_start + i * 4 + 2] * 2^8 +
               bytes[chunk_start + i * 4 + 3]
      end
      for i = 16, 79 do
        w[i] = leftrotate(w[i-3] ~ w[i-8] ~ w[i-14] ~ w[i-16], 1)
      end
      local a, b, c, d, e = h0, h1, h2, h3, h4
      for i = 0, 79 do
        local f, k
        if i < 20 then
          f = (b & c) | ((~b) & d)
          k = 0x5A827999
        elseif i < 40 then
          f = b ~ c ~ d
          k = 0x6ED9EBA1
        elseif i < 60 then
          f = (b & c) | (b & d) | (c & d)
          k = 0x8F1BBCDC
        else
          f = b ~ c ~ d
          k = 0xCA62C1D6
        end
        local temp = (leftrotate(a, 5) + f + e + k + w[i]) & 0xffffffff
        e = d
        d = c
        c = leftrotate(b, 30)
        b = a
        a = temp
      end
      h0 = (h0 + a) & 0xffffffff
      h1 = (h1 + b) & 0xffffffff
      h2 = (h2 + c) & 0xffffffff
      h3 = (h3 + d) & 0xffffffff
      h4 = (h4 + e) & 0xffffffff
    end
    local function to_bytes(n)
      return string_char(
        (n >> 24) & 0xff,
        (n >> 16) & 0xff,
        (n >> 8) & 0xff,
        n & 0xff
      )
    end
    return to_bytes(h0) .. to_bytes(h1) .. to_bytes(h2) .. to_bytes(h3) .. to_bytes(h4)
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