---@class CodexCLIWebSocketFrame
local M = {}

-- WebSocket opcodes
local OPCODES = {
  CONTINUATION = 0x0,
  TEXT = 0x1,
  BINARY = 0x2,
  CLOSE = 0x8,
  PING = 0x9,
  PONG = 0xA,
}

-- WebSocket magic GUID for handshake
local WEBSOCKET_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

---Parse WebSocket frame from binary data
---@param data string Binary frame data
---@return table|nil frame Parsed frame or nil if incomplete
---@return string remaining_data Remaining unparsed data
function M.parse_frame(data)
  if #data < 2 then
    return nil, data -- Not enough data for header
  end

  local pos = 1
  local byte1 = string.byte(data, pos)
  local byte2 = string.byte(data, pos + 1)
  pos = pos + 2

  -- Parse first byte
  local fin = (byte1 & 0x80) ~= 0
  local rsv1 = (byte1 & 0x40) ~= 0
  local rsv2 = (byte1 & 0x20) ~= 0
  local rsv3 = (byte1 & 0x10) ~= 0
  local opcode = byte1 & 0x0F

  -- Parse second byte
  local masked = (byte2 & 0x80) ~= 0
  local payload_len = byte2 & 0x7F

  -- Extended payload length
  if payload_len == 126 then
    if #data < pos + 1 then
      return nil, data -- Not enough data
    end
    payload_len = (string.byte(data, pos) << 8) | string.byte(data, pos + 1)
    pos = pos + 2
  elseif payload_len == 127 then
    if #data < pos + 7 then
      return nil, data -- Not enough data for 64-bit length
    end
    -- For simplicity, only handle up to 32-bit lengths
    pos = pos + 4 -- Skip first 4 bytes of 64-bit length
    payload_len = (string.byte(data, pos) << 24) | (string.byte(data, pos + 1) << 16) |
                  (string.byte(data, pos + 2) << 8) | string.byte(data, pos + 3)
    pos = pos + 4
  end

  -- Masking key
  local mask = nil
  if masked then
    if #data < pos + 3 then
      return nil, data -- Not enough data for mask
    end
    mask = { string.byte(data, pos, pos + 3) }
    pos = pos + 4
  end

  -- Payload
  if #data < pos + payload_len - 1 then
    return nil, data -- Not enough data for payload
  end

  local payload = data:sub(pos, pos + payload_len - 1)
  pos = pos + payload_len

  -- Unmask payload if needed
  if masked and mask then
    local unmasked = {}
    for i = 1, #payload do
      local mask_idx = ((i - 1) % 4) + 1
      unmasked[i] = string.char(string.byte(payload, i) ~ mask[mask_idx])
    end
    payload = table.concat(unmasked)
  end

  local frame = {
    fin = fin,
    rsv1 = rsv1,
    rsv2 = rsv2,
    rsv3 = rsv3,
    opcode = opcode,
    masked = masked,
    payload = payload,
  }

  local remaining_data = data:sub(pos)
  return frame, remaining_data
end

---Create WebSocket frame
---@param opcode number Frame opcode
---@param payload string Frame payload
---@param fin boolean|nil Whether this is the final frame (default: true)
---@return string frame Binary frame data
function M.create_frame(opcode, payload, fin)
  fin = fin ~= false -- Default to true

  local frame = {}
  
  -- First byte: FIN + RSV + opcode
  local byte1 = opcode
  if fin then
    byte1 = byte1 | 0x80
  end
  table.insert(frame, string.char(byte1))

  -- Second byte: MASK + payload length
  local payload_len = #payload
  local byte2 = 0 -- No masking for server-to-client frames

  if payload_len < 126 then
    byte2 = byte2 | payload_len
    table.insert(frame, string.char(byte2))
  elseif payload_len < 65536 then
    byte2 = byte2 | 126
    table.insert(frame, string.char(byte2))
    -- 16-bit extended length
    table.insert(frame, string.char((payload_len >> 8) & 0xFF))
    table.insert(frame, string.char(payload_len & 0xFF))
  else
    byte2 = byte2 | 127
    table.insert(frame, string.char(byte2))
    -- 64-bit extended length (only using lower 32 bits)
    table.insert(frame, string.rep(string.char(0), 4)) -- Upper 32 bits
    table.insert(frame, string.char((payload_len >> 24) & 0xFF))
    table.insert(frame, string.char((payload_len >> 16) & 0xFF))
    table.insert(frame, string.char((payload_len >> 8) & 0xFF))
    table.insert(frame, string.char(payload_len & 0xFF))
  end

  -- Add payload
  table.insert(frame, payload)

  return table.concat(frame)
end

---Create text frame
---@param text string Text payload
---@return string frame Binary frame data
function M.create_text_frame(text)
  return M.create_frame(OPCODES.TEXT, text)
end

---Create binary frame
---@param data string Binary payload
---@return string frame Binary frame data
function M.create_binary_frame(data)
  return M.create_frame(OPCODES.BINARY, data)
end

---Create close frame
---@param code number|nil Close code (default: 1000)
---@param reason string|nil Close reason
---@return string frame Binary frame data
function M.create_close_frame(code, reason)
  code = code or 1000
  reason = reason or ""
  
  local payload = ""
  if code then
    payload = string.char((code >> 8) & 0xFF, code & 0xFF) .. reason
  end
  
  return M.create_frame(OPCODES.CLOSE, payload)
end

---Create ping frame
---@param data string|nil Ping data
---@return string frame Binary frame data
function M.create_ping_frame(data)
  return M.create_frame(OPCODES.PING, data or "")
end

---Create pong frame
---@param data string|nil Pong data (should match ping data)
---@return string frame Binary frame data
function M.create_pong_frame(data)
  return M.create_frame(OPCODES.PONG, data or "")
end

---Check if frame is a control frame
---@param opcode number Frame opcode
---@return boolean is_control Whether this is a control frame
function M.is_control_frame(opcode)
  return opcode >= 0x8
end

---Get opcode name for debugging
---@param opcode number Frame opcode
---@return string name Opcode name
function M.get_opcode_name(opcode)
  for name, code in pairs(OPCODES) do
    if code == opcode then
      return name:lower()
    end
  end
  return "unknown_" .. tostring(opcode)
end

-- Export opcodes for external use
M.OPCODES = OPCODES

return M