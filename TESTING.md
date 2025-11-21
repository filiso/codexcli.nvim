# Testing Guide for codexcli.nvim

This guide explains how to test the codexcli.nvim plugin in Neovim, both for development and for verifying the plugin works correctly.

## Quick Start Testing

### Method 1: Test Locally Without Installation

The easiest way to test the plugin without installing it permanently:

```bash
# Clone the repository (if not already cloned)
git clone https://github.com/filiso/codexcli.nvim.git
cd codexcli.nvim

# Start Neovim with the plugin loaded (using absolute path)
nvim --cmd "set rtp+=$(pwd)" --cmd "lua require('codexcli').setup()" test_file.lua
```

Or if you're already in the plugin directory:

```bash
# Ensure you're in the codexcli.nvim directory
cd /path/to/codexcli.nvim

# Start Neovim with the plugin loaded
nvim --cmd "lua vim.opt.rtp:prepend(vim.fn.getcwd())" --cmd "lua require('codexcli').setup()" test_file.lua
```

This adds the current directory to Neovim's runtime path and sets up the plugin immediately.

### Method 2: Test with Minimal init.lua

Create a minimal test configuration:

```bash
# Navigate to the plugin directory
cd /path/to/codexcli.nvim

# Create a test file
cat > test_init.lua << 'EOF'
-- Add the plugin to runtime path (adjust path as needed)
local plugin_path = vim.fn.expand('<sfile>:p:h')
vim.opt.rtp:prepend(plugin_path)

-- Setup the plugin
require("codexcli").setup({
  auto_start = false,
  terminal_cmd = "codex",
  logger = {
    level = "debug",
    file = vim.fn.expand("~/codexcli-test.log"),
  },
})

-- Add some test keymaps
local opts = { noremap = true, silent = true }
vim.keymap.set("n", "<leader>cs", ":CodexCLIStart<CR>", opts)
vim.keymap.set("n", "<leader>ct", ":CodexCLI<CR>", opts)
vim.keymap.set("n", "<leader>ca", ":CodexCLIAdd %<CR>", opts)

print("codexcli.nvim loaded! Try :CodexCLIStart")
EOF

# Launch Neovim with this config
nvim -u test_init.lua
```

### Method 3: Using a Test Script

For the most reliable testing, use this approach:

```bash
# Navigate to the plugin directory
cd /path/to/codexcli.nvim

# Create a test runner script
cat > run_test.sh << 'EOF'
#!/bin/bash
PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
nvim --cmd "lua vim.opt.rtp:prepend('$PLUGIN_DIR')" \
     --cmd "lua require('codexcli').setup()" \
     "$@"
EOF

chmod +x run_test.sh

# Run Neovim with the plugin
./run_test.sh test_file.lua
```

print("codexcli.nvim loaded! Try :CodexCLIStart")
EOF

# Launch Neovim with this config
nvim -u init.lua
```

## Step-by-Step Testing Process

### 1. Prerequisites Check

Before testing, ensure all requirements are met:

```bash
# Check Neovim version (must be >= 0.8.0)
nvim --version

# Check if Codex CLI is installed
which codex
codex --version

# Check authentication
codex auth status
```

If any of these fail, refer to [INSTALL.md](INSTALL.md) for setup instructions.

### 2. Basic Plugin Loading Test

Test if the plugin loads without errors:

```vim
" Start Neovim and run these commands:

" 1. Check if the plugin is loaded
:lua print(vim.g.loaded_codexcli)
" Should output: 1

" 2. Check if the module can be required
:lua local ok, codexcli = pcall(require, "codexcli"); print(ok, codexcli ~= nil)
" Should output: true true

" 3. Check available commands
:CodexCLI<Tab>
" Should show: CodexCLI, CodexCLIAdd, CodexCLIClose, CodexCLIOpen, CodexCLISend, CodexCLIStart, CodexCLIStatus, CodexCLIStop
```

### 3. WebSocket Server Test

Test the WebSocket server functionality:

```vim
" 1. Start the integration
:CodexCLIStart
" Expected output: "CodexCLI.init: Codex CLI integration started on port XXXXX"

" 2. Check status
:CodexCLIStatus
" Expected output: "CodexCLI.command: Codex CLI integration is running on port XXXXX"

" 3. Verify lock file was created
:!ls -la ~/.codex/ide/
" Should show a .lock file with the port number

" 4. Check lock file content
:!cat ~/.codex/ide/*.lock
" Should show JSON with pid, workspaceFolders, ideName, transport, authToken
```

### 4. Terminal Integration Test

Test the terminal functionality:

```vim
" 1. Make sure integration is started
:CodexCLIStart

" 2. Open the terminal
:CodexCLI
" Expected: A new vertical split opens with Codex CLI running
" The terminal should show Codex CLI starting up

" 3. Check environment variables in terminal
" In the terminal, type (if you have access to shell):
echo $CODEX_CLI_SSE_PORT
echo $ENABLE_IDE_INTEGRATION

" 4. Close the terminal
:CodexCLIClose
" Expected: Terminal window closes

" 5. Toggle terminal
:CodexCLI
" Expected: Terminal opens again
:CodexCLI
" Expected: Terminal closes
```

### 5. File Addition Test

Test sending files to Codex:

```vim
" 1. Create a test file
:edit /tmp/test.lua
:put ='print(\"Hello from Codex CLI\")'
:write

" 2. Add current file to Codex context
:CodexCLIAdd %
" Expected output: "CodexCLI.command: CodexCLIAdd: Successfully added /tmp/test.lua"

" 3. Add a file with line range
:CodexCLIAdd /tmp/test.lua 1 1
" Expected: File added with specific line range

" 4. Check debug logs (if enabled)
:edit ~/codexcli-test.log
" Should show WebSocket broadcast messages for at_mentioned
```

### 6. Selection Send Test

Test sending visual selections:

```vim
" 1. Create a test file with multiple lines
:edit /tmp/test.py
:put =['def hello():', '    print(\"Hello\")', '    return True']
:write

" 2. Send entire buffer
:CodexCLISend
" Expected: Current buffer content sent as @ mention

" 3. Select lines in visual mode
:normal! ggVG
" Press : while in visual mode
:'<,'>CodexCLISend
" Expected: Selected lines sent to Codex
```

### 7. Connection Test

Test if Codex CLI can connect to the WebSocket server:

```vim
" 1. Start integration with debug logging
:lua require("codexcli").setup({ logger = { level = "debug", file = vim.fn.expand("~/codexcli-debug.log") }})
:CodexCLIStart

" 2. Open Codex CLI terminal
:CodexCLI

" 3. Wait a few seconds for Codex to connect

" 4. Check if connection was established
:lua print(require("codexcli").is_codex_connected())
" Expected: true (if Codex CLI is running and connected)

" 5. Check debug logs
:edit ~/codexcli-debug.log
" Look for messages like:
"   "WebSocket handshake successful"
"   "New client connected"
```

## Automated Testing

### Using Neovim Headless Mode

For automated testing without UI:

```bash
#!/bin/bash
# test_plugin.sh

# Start Neovim in headless mode and run tests
nvim --headless -u NONE \
  -c "set rtp+=." \
  -c "lua require('codexcli').setup({ auto_start = false })" \
  -c "lua local ok, err = pcall(require, 'codexcli'); print('Load test:', ok)" \
  -c "CodexCLIStart" \
  -c "lua vim.defer_fn(function() vim.cmd('quit') end, 100)" \
  2>&1 | tee test_output.log

# Check output
if grep -q "Load test: true" test_output.log; then
  echo "✓ Plugin loads successfully"
else
  echo "✗ Plugin failed to load"
  exit 1
fi
```

### Manual Test Checklist

Use this checklist to verify all functionality:

- [ ] Plugin loads without errors
- [ ] `:CodexCLIStart` starts WebSocket server
- [ ] Lock file is created in `~/.codex/ide/`
- [ ] `:CodexCLIStatus` shows correct status
- [ ] `:CodexCLI` opens terminal with Codex CLI
- [ ] `:CodexCLIAdd` sends file to Codex
- [ ] `:CodexCLISend` sends buffer content
- [ ] Visual selection send works with `:'<,'>CodexCLISend`
- [ ] `:CodexCLIStop` cleans up server and lock files
- [ ] Debug logs show connection and messages (if enabled)
- [ ] Codex CLI connects to WebSocket server
- [ ] @ mentions appear in Codex CLI context

## Troubleshooting Test Issues

### Plugin Not Loading

If you get an error like `module 'codexcli' not found`:

```
Error: E5108: Error executing lua [string ":lua"]:1: module 'codexcli' not found
```

**Solution 1: Use absolute path**
```bash
cd /path/to/codexcli.nvim
nvim --cmd "lua vim.opt.rtp:prepend(vim.fn.getcwd())" --cmd "lua require('codexcli').setup()" test.lua
```

**Solution 2: Set runtime path first, then require**
```bash
cd /path/to/codexcli.nvim
nvim --cmd "set rtp+=$PWD" -c "lua require('codexcli').setup()" test.lua
```

**Solution 3: Create a dedicated test config**
```bash
cd /path/to/codexcli.nvim

cat > test_config.vim << 'EOF'
" Add plugin to runtime path
execute 'set rtp+=' . getcwd()

" Load the plugin
lua << LUAEOF
require('codexcli').setup({
  auto_start = false,
  logger = { level = "debug" }
})
print("codexcli.nvim loaded successfully!")
LUAEOF
EOF

nvim -u test_config.vim test.lua
```

**Verification:**
To verify the plugin is loaded correctly:
```vim
:lua print(vim.inspect(package.loaded.codexcli))
```
This should show the loaded module table, not `nil`.

### Plugin Loads But Commands Don't Work

```vim
" Check for errors
:messages

" Try loading manually
:lua require("codexcli")

" Check if plugin file exists
:echo globpath(&rtp, "plugin/codexcli.lua")
```

### WebSocket Server Not Starting

```bash
# Check if port range is available
netstat -an | grep LISTEN | grep -E "10[0-9]{3}"

# Check Neovim version supports vim.loop
nvim --version | grep -i libuv

# Check for port conflicts
lsof -i :10000-65535 | grep LISTEN
```

### Codex CLI Not Connecting

```bash
# Verify lock file format
cat ~/.codex/ide/*.lock | jq .

# Check if Codex CLI can read the port
CODEX_CLI_SSE_PORT=$(cat ~/.codex/ide/*.lock | jq -r '.pid' | head -1)
echo "Port from lock file: $CODEX_CLI_SSE_PORT"

# Test WebSocket connection manually (requires wscat)
# npm install -g wscat
TOKEN=$(cat ~/.codex/ide/*.lock | jq -r '.authToken' | head -1)
PORT=$(ls ~/.codex/ide/*.lock | grep -o '[0-9]\+')
wscat -c "ws://localhost:$PORT" -H "x-codex-cli-ide-authorization: $TOKEN"
```

### Debug Logging

Enable comprehensive debug logging:

```lua
require("codexcli").setup({
  logger = {
    level = "debug",
    enabled = true,
    file = vim.fn.expand("~/codexcli-debug.log"),
  },
})
```

Then monitor the log in real-time:

```bash
tail -f ~/codexcli-debug.log
```

## Performance Testing

### Memory Usage

```vim
" Start Neovim and check initial memory
:lua print(collectgarbage("count"))

" Load and start plugin
:CodexCLIStart

" Check memory after starting
:lua print(collectgarbage("count"))

" Send multiple files
:CodexCLIAdd file1.lua
:CodexCLIAdd file2.lua
:CodexCLIAdd file3.lua

" Check memory again
:lua print(collectgarbage("count"))

" Stop and cleanup
:CodexCLIStop
:lua collectgarbage()
:lua print(collectgarbage("count"))
```

### Connection Latency

```vim
" Enable debug logging with timestamps
:lua require("codexcli").setup({ logger = { level = "debug", file = "~/codexcli-debug.log" }})

" Start and measure time to first connection
:CodexCLIStart
:CodexCLI

" Check logs for timing:
:!grep -E "WebSocket|handshake|connected" ~/codexcli-debug.log
```

## Integration Testing with Codex CLI

### Full Workflow Test

```vim
" 1. Clean slate
:CodexCLIStop
:!rm -rf ~/.codex/ide/*.lock

" 2. Start fresh
:CodexCLIStart

" 3. Create a sample project
:!mkdir -p /tmp/test-project
:cd /tmp/test-project
:edit main.py

" 4. Add some code
:put =['def calculate(a, b):', '    return a + b', '', 'print(calculate(5, 3))']
:write

" 5. Send to Codex
:CodexCLIAdd %

" 6. Open Codex terminal
:CodexCLI

" 7. In the terminal, ask Codex a question about the code
" Type: "Can you explain what this code does?"

" 8. Verify Codex has the context
" Codex should reference the main.py file in its response

" 9. Send a selection for more specific questions
:visual
:normal! V2j
:'<,'>CodexCLISend

" 10. Clean up
:CodexCLIStop
```

## Continuous Integration Testing

For CI/CD pipelines, create a test script:

```bash
#!/bin/bash
# ci_test.sh

set -e

echo "Testing codexcli.nvim..."

# Test 1: Plugin loads
echo "Test 1: Loading plugin..."
nvim --headless -u NONE \
  -c "set rtp+=." \
  -c "lua require('codexcli').setup()" \
  -c "quit" 2>&1 | grep -v "^$" && echo "✓ Plugin loads" || (echo "✗ Failed"; exit 1)

# Test 2: Commands are registered
echo "Test 2: Commands registered..."
nvim --headless -u NONE \
  -c "set rtp+=." \
  -c "lua require('codexcli').setup()" \
  -c "lua vim.cmd('CodexCLIStatus')" \
  -c "quit" 2>&1 | grep -q "not running" && echo "✓ Commands work" || (echo "✗ Failed"; exit 1)

echo "All tests passed!"
```

## Next Steps

After testing the plugin:

1. Review the [README.md](README.md) for usage examples
2. Check [INSTALL.md](INSTALL.md) for installation instructions
3. See [examples/config.lua](examples/config.lua) for configuration options
4. Report any issues on [GitHub](https://github.com/filiso/codexcli.nvim/issues)

## Need Help?

If you encounter issues during testing:

1. Check the troubleshooting sections in this guide
2. Enable debug logging and check the logs
3. Verify all prerequisites are installed correctly
4. Open an issue with debug logs and steps to reproduce
