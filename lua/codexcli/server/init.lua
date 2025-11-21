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
  local handshake = require("codexcli.server.handshake")
  
  local success, response, remaining_data, error_msg = handshake.try_handshake(data, server_state.auth_token)
  
  if response then
    client.connection:write(response)
  end
  
  if not success and error_msg then
    logger.warn("server", "WebSocket handshake failed: " .. error_msg)
  end
  
  return success, remaining_data
end



---Process WebSocket frames
---@param client table Client information
---@param data string Frame data
---@return string|nil remaining_data Remaining unprocessed data
function M._process_websocket_frames(client, data)
  local frame_module = require("codexcli.server.frame")
  local remaining_data = data
  
  while remaining_data and #remaining_data > 0 do
    local frame, new_remaining = frame_module.parse_frame(remaining_data)
    
    if not frame then
      -- Not enough data for complete frame
      break
    end
    
    remaining_data = new_remaining
    
    -- Handle different frame types
    if frame.opcode == frame_module.OPCODES.CLOSE then
      -- Close frame - respond and close connection
      logger.debug("server", "Received close frame from client")
      local close_frame = frame_module.create_close_frame()
      client.connection:write(close_frame)
      client.connection:close()
      return ""
    elseif frame.opcode == frame_module.OPCODES.PING then
      -- Ping frame - respond with pong
      logger.debug("server", "Received ping frame, sending pong")
      local pong_frame = frame_module.create_pong_frame(frame.payload)
      client.connection:write(pong_frame)
    elseif frame.opcode == frame_module.OPCODES.PONG then
      -- Pong frame - just log
      logger.debug("server", "Received pong frame")
    elseif frame.opcode == frame_module.OPCODES.TEXT then
      -- Text frame - could be JSON-RPC message from client
      logger.debug("server", "Received text frame: " .. frame.payload:sub(1, 100) .. (frame.payload:len() > 100 and "..." or ""))
      -- In a full implementation, you'd handle incoming JSON-RPC messages here
    elseif frame.opcode == frame_module.OPCODES.BINARY then
      -- Binary frame - not expected for JSON-RPC
      logger.debug("server", "Received binary frame (ignoring)")
    end
  end
  
  return remaining_data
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
  
  local frame_module = require("codexcli.server.frame")
  local frame = frame_module.create_frame(opcode, payload)
  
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