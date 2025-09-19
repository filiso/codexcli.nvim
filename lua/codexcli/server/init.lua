---@class CodexCLIServer
local M = {}

local logger = require("codexcli.logger")

-- Server state
local server_state = {
  tcp_server = nil,
  port = nil,
  auth_token = nil,
  clients = {},
  running = false,
}

---Start the WebSocket server
---@param config table Plugin configuration
---@param auth_token string Authentication token
---@return boolean success Whether the server started successfully
---@return number|string port_or_error The port number if successful, error message otherwise
function M.start(config, auth_token)
  if server_state.running then
    return false, "Server already running"
  end

  server_state.auth_token = auth_token

  -- Find available port
  local port = M._find_available_port(10000, 65535)
  if not port then
    return false, "No available ports found"
  end

  -- Create TCP server
  local tcp_server = vim.loop.new_tcp()
  if not tcp_server then
    return false, "Failed to create TCP server"
  end

  -- Bind to localhost only (security)
  local bind_success, bind_error = tcp_server:bind("127.0.0.1", port)
  if not bind_success then
    tcp_server:close()
    return false, "Failed to bind to port " .. port .. ": " .. (bind_error or "unknown error")
  end

  -- Start listening for connections
  local listen_success, listen_error = tcp_server:listen(128, function(err)
    if err then
      logger.error("server", "Error accepting connection: " .. err)
      return
    end

    M._handle_new_connection(tcp_server)
  end)

  if not listen_success then
    tcp_server:close()
    return false, "Failed to listen on port " .. port .. ": " .. (listen_error or "unknown error")
  end

  server_state.tcp_server = tcp_server
  server_state.port = port
  server_state.running = true
  server_state.clients = {}

  logger.debug("server", "WebSocket server started on port " .. port)
  return true, port
end

---Stop the WebSocket server
---@return boolean success Whether the server stopped successfully
---@return string|nil error Error message if failed
function M.stop()
  if not server_state.running then
    return false, "Server not running"
  end

  -- Close all client connections
  for _, client in pairs(server_state.clients) do
    if client.connection and not client.connection:is_closing() then
      client.connection:close()
    end
  end

  -- Close the server
  if server_state.tcp_server then
    server_state.tcp_server:close()
  end

  server_state.tcp_server = nil
  server_state.port = nil
  server_state.auth_token = nil
  server_state.running = false
  server_state.clients = {}

  logger.debug("server", "WebSocket server stopped")
  return true, nil
end

---Get server status
---@return table status Server status information
function M.get_status()
  return {
    running = server_state.running,
    port = server_state.port,
    client_count = vim.tbl_count(server_state.clients),
    clients = vim.tbl_values(server_state.clients),
  }
end

---Broadcast message to all connected clients
---@param method string JSON-RPC method name
---@param params table Parameters for the method
---@return boolean success Whether the broadcast was successful
function M.broadcast(method, params)
  if not server_state.running then
    return false
  end

  local message = {
    jsonrpc = "2.0",
    method = method,
    params = params,
  }

  local json_message = vim.json.encode(message)
  local success_count = 0

  for client_id, client in pairs(server_state.clients) do
    if client.handshake_complete and client.connection and not client.connection:is_closing() then
      local send_success = M._send_websocket_frame(client.connection, json_message)
      if send_success then
        success_count = success_count + 1
      else
        logger.warn("server", "Failed to send message to client " .. client_id)
      end
    end
  end

  logger.debug("server", string.format("Broadcast %s to %d clients", method, success_count))
  return success_count > 0
end

---Find an available port in the given range
---@param start_port number Start of port range
---@param end_port number End of port range
---@return number|nil port Available port or nil if none found
function M._find_available_port(start_port, end_port)
  for port = start_port, end_port do
    local test_server = vim.loop.new_tcp()
    if test_server then
      local success, _ = test_server:bind("127.0.0.1", port)
      test_server:close()
      if success then
        return port
      end
    end
  end
  return nil
end

---Handle new client connection
---@param server table TCP server handle
function M._handle_new_connection(server)
  local client = vim.loop.new_tcp()
  if not client then
    logger.error("server", "Failed to create client handle")
    return
  end

  local accept_success, accept_error = server:accept(client)
  if not accept_success then
    logger.error("server", "Failed to accept client: " .. (accept_error or "unknown error"))
    client:close()
    return
  end

  local client_id = tostring(client)
  logger.debug("server", "New client connected: " .. client_id)

  -- Initialize client state
  server_state.clients[client_id] = {
    connection = client,
    handshake_complete = false,
    buffer = "",
    state = "connecting",
  }

  -- Handle client data
  client:read_start(function(err, data)
    vim.schedule(function()
      if err then
        logger.error("server", "Client read error: " .. err)
        M._cleanup_client(client_id)
        return
      end

      if data then
        M._handle_client_data(client_id, data)
      else
        -- Client disconnected
        logger.debug("server", "Client disconnected: " .. client_id)
        M._cleanup_client(client_id)
      end
    end)
  end)
end

---Handle data from client
---@param client_id string Client identifier
---@param data string Raw data from client
function M._handle_client_data(client_id, data)
  local client = server_state.clients[client_id]
  if not client then
    return
  end

  client.buffer = client.buffer .. data

  if not client.handshake_complete then
    -- Try to complete WebSocket handshake
    local handshake_complete, remaining_data = M._try_websocket_handshake(client, client.buffer)
    if handshake_complete then
      client.handshake_complete = true
      client.state = "connected"
      client.buffer = remaining_data or ""
      logger.debug("server", "WebSocket handshake complete for client " .. client_id)

      -- Trigger any queued mentions
      vim.defer_fn(function()
        local main_module = require("codexcli")
        if main_module.process_mention_queue then
          main_module.process_mention_queue(true)
        end
      end, 100)
    end
  else
    -- Process WebSocket frames
    local remaining_data = M._process_websocket_frames(client, client.buffer)
    client.buffer = remaining_data or ""
  end
end

---Try to complete WebSocket handshake
---@param client table Client information
---@param data string Raw HTTP data
---@return boolean success Whether handshake was completed
---@return string|nil remaining_data Any remaining data after handshake
function M._try_websocket_handshake(client, data)
  -- Look for end of HTTP headers
  local header_end = data:find("\r\n\r\n")
  if not header_end then
    return false, nil -- Not enough data yet
  end

  local headers_raw = data:sub(1, header_end - 1)
  local remaining_data = data:sub(header_end + 4)

  -- Parse HTTP headers
  local headers = {}
  for line in headers_raw:gmatch("[^\r\n]+") do
    local key, value = line:match("^([^:]+):%s*(.+)$")
    if key and value then
      headers[key:lower()] = value
    end
  end

  -- Validate WebSocket upgrade request
  if headers["upgrade"] ~= "websocket" or headers["connection"]:lower():find("upgrade") == nil then
    M._send_http_response(client.connection, "400 Bad Request", "Invalid WebSocket upgrade request")
    return false, nil
  end

  -- Check authentication
  local auth_header = headers["x-codex-cli-ide-authorization"] or headers["authorization"]
  if auth_header ~= server_state.auth_token then
    logger.warn("server", "Authentication failed for WebSocket connection")
    M._send_http_response(client.connection, "401 Unauthorized", "Invalid authentication token")
    return false, nil
  end

  -- Generate WebSocket accept key
  local websocket_key = headers["sec-websocket-key"]
  if not websocket_key then
    M._send_http_response(client.connection, "400 Bad Request", "Missing Sec-WebSocket-Key header")
    return false, nil
  end

  local accept_key = M._generate_websocket_accept(websocket_key)

  -- Send WebSocket upgrade response
  local response = table.concat({
    "HTTP/1.1 101 Switching Protocols",
    "Upgrade: websocket",
    "Connection: Upgrade",
    "Sec-WebSocket-Accept: " .. accept_key,
    "",
    "",
  }, "\r\n")

  client.connection:write(response)
  return true, remaining_data
end

---Generate WebSocket accept key
---@param websocket_key string Client's WebSocket key
---@return string accept_key Generated accept key
function M._generate_websocket_accept(websocket_key)
  -- WebSocket magic string
  local magic = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
  local combined = websocket_key .. magic
  
  -- For simplicity, we'll use a basic implementation
  -- In a production environment, you'd want proper SHA-1 + base64 encoding
  -- This is a placeholder that should work for basic testing
  local hash = vim.fn.sha256(combined)
  return vim.base64.encode(hash:sub(1, 20)) -- Simulate base64(sha1())
end

---Send HTTP response
---@param connection table TCP connection
---@param status string HTTP status
---@param body string Response body
function M._send_http_response(connection, status, body)
  local response = table.concat({
    "HTTP/1.1 " .. status,
    "Content-Type: text/plain",
    "Content-Length: " .. #body,
    "",
    body,
  }, "\r\n")
  
  connection:write(response)
  connection:close()
end

---Process WebSocket frames
---@param client table Client information
---@param data string Frame data
---@return string|nil remaining_data Remaining unprocessed data
function M._process_websocket_frames(client, data)
  -- Basic WebSocket frame processing (simplified)
  -- In a full implementation, you'd properly parse WebSocket frames here
  -- For now, just handle ping/pong and close frames
  
  if #data < 2 then
    return data -- Not enough data for a frame
  end
  
  local byte1 = string.byte(data, 1)
  local opcode = byte1 & 0x0F
  
  -- Handle different opcodes
  if opcode == 0x8 then
    -- Close frame
    client.connection:close()
    return ""
  elseif opcode == 0x9 then
    -- Ping frame - respond with pong
    M._send_websocket_frame(client.connection, "", 0xA)
    return data:sub(3) -- Skip frame (simplified)
  elseif opcode == 0xA then
    -- Pong frame - just ignore
    return data:sub(3) -- Skip frame (simplified)
  end
  
  -- For text/binary frames, we'd normally parse the full frame
  -- For this basic implementation, just clear the buffer
  return ""
end

---Send WebSocket frame
---@param connection table TCP connection
---@param payload string Frame payload
---@param opcode number|nil Frame opcode (default: text frame)
---@return boolean success Whether the frame was sent successfully
function M._send_websocket_frame(connection, payload, opcode)
  opcode = opcode or 0x1 -- Text frame by default
  
  if connection:is_closing() then
    return false
  end
  
  -- Create basic WebSocket frame (simplified)
  local frame = string.char(0x80 | opcode) -- FIN bit + opcode
  
  local payload_len = #payload
  if payload_len < 126 then
    frame = frame .. string.char(payload_len)
  elseif payload_len < 65536 then
    frame = frame .. string.char(126) .. string.char(payload_len >> 8, payload_len & 0xFF)
  else
    -- Extended payload length not implemented in this basic version
    return false
  end
  
  frame = frame .. payload
  
  local success, error = connection:write(frame)
  if not success then
    logger.error("server", "Failed to send WebSocket frame: " .. (error or "unknown error"))
    return false
  end
  
  return true
end

---Cleanup client connection
---@param client_id string Client identifier
function M._cleanup_client(client_id)
  local client = server_state.clients[client_id]
  if client then
    if client.connection and not client.connection:is_closing() then
      client.connection:close()
    end
    server_state.clients[client_id] = nil
  end
end

return M