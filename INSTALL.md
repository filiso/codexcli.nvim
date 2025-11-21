# Installation and Setup Guide

This guide will walk you through setting up codexcli.nvim with OpenAI's Codex CLI.

## Prerequisites

### 1. Install Neovim (>= 0.8.0)

```bash
# macOS (using Homebrew)
brew install neovim

# Ubuntu/Debian
sudo apt update && sudo apt install neovim

# Arch Linux
sudo pacman -S neovim

# Or download from https://github.com/neovim/neovim/releases
```

### 2. Install OpenAI Codex CLI

```bash
# Install via npm (requires Node.js)
npm install -g @openai/codex

# Verify installation
codex --version
```

### 3. Setup OpenAI API Key

```bash
# Authenticate with OpenAI (this will open a browser)
codex auth

# Or set environment variable
export OPENAI_API_KEY="your-api-key-here"
```

## Plugin Installation

### Using lazy.nvim (Recommended)

Add to your `~/.config/nvim/lua/plugins/init.lua` or similar:

```lua
return {
  "filiso/codexcli.nvim",
  config = function()
    require("codexcli").setup({
      auto_start = false,
      terminal_cmd = "codex",
      focus_after_send = true,
      logger = {
        level = "info",
        enabled = true,
      },
    })
    
    -- Optional keymaps
    local opts = { noremap = true, silent = true }
    vim.keymap.set("n", "<leader>cs", ":CodexCLIStart<CR>", opts)
    vim.keymap.set("n", "<leader>cq", ":CodexCLIStop<CR>", opts)
    vim.keymap.set("n", "<leader>ct", ":CodexCLI<CR>", opts)
    vim.keymap.set("n", "<leader>ca", ":CodexCLIAdd %<CR>", opts)
    vim.keymap.set("v", "<leader>cb", ":'<,'>CodexCLISend<CR>", opts)
  end,
}
```

### Using packer.nvim

Add to your packer configuration:

```lua
use {
  "filiso/codexcli.nvim",
  config = function()
    require("codexcli").setup()
  end,
}
```

### Using vim-plug

Add to your `~/.config/nvim/init.vim`:

```vim
Plug 'filiso/codexcli.nvim'

lua << EOF
require("codexcli").setup()
EOF
```

## Basic Usage

### 1. Start the Integration

```vim
:CodexCLIStart
```

This will:
- Start a WebSocket server on a random port
- Create a lock file for Codex CLI discovery
- Set up environment variables

### 2. Open Codex CLI Terminal

```vim
:CodexCLI
```

This opens Codex CLI in a terminal window. The Codex CLI should automatically connect to the WebSocket server.

### 3. Send Files to Codex

```vim
" Add current file to Codex context
:CodexCLIAdd %

" Add specific file
:CodexCLIAdd src/main.py

" Add file with line range
:CodexCLIAdd src/main.py 10 25

" Send current buffer
:CodexCLISend

" Send visual selection
:'<,'>CodexCLISend
```

### 4. Stop the Integration

```vim
:CodexCLIStop
```

## Advanced Configuration

### Custom Configuration

Create `~/.config/nvim/lua/config/codexcli.lua`:

```lua
require("codexcli").setup({
  -- Auto-start when Neovim loads
  auto_start = true,
  
  -- Connection settings
  connection_timeout = 15000,
  connection_wait_delay = 300,
  queue_timeout = 45000,
  
  -- UI behavior
  focus_after_send = true,
  track_selection = true,
  visual_demotion_delay_ms = 150,
  
  -- Terminal
  terminal_cmd = "codex",
  env = {
    ENABLE_IDE_INTEGRATION = "true",
  },
  
  -- Logging (for debugging)
  logger = {
    level = "debug",
    enabled = true,
    file = vim.fn.expand("~/codexcli.log"),
  },
  
  -- Model selection
  models = {
    { name = "o1-mini (default)", value = "o1-mini" },
    { name = "o1-preview", value = "o1-preview" },
    { name = "GPT-4o", value = "gpt-4o" },
    { name = "GPT-4o-mini", value = "gpt-4o-mini" },
  },
})
```

Then require it in your `init.lua`:

```lua
require("config.codexcli")
```

### Keymaps

Add these to your configuration for quick access:

```lua
local opts = { noremap = true, silent = true }

-- Integration management
vim.keymap.set("n", "<leader>cs", ":CodexCLIStart<CR>", opts)
vim.keymap.set("n", "<leader>cq", ":CodexCLIStop<CR>", opts)
vim.keymap.set("n", "<leader>cx", ":CodexCLIStatus<CR>", opts)

-- Terminal
vim.keymap.set("n", "<leader>ct", ":CodexCLI<CR>", opts)
vim.keymap.set("n", "<leader>co", ":CodexCLIOpen<CR>", opts)
vim.keymap.set("n", "<leader>cc", ":CodexCLIClose<CR>", opts)

-- File operations
vim.keymap.set("n", "<leader>ca", ":CodexCLIAdd %<CR>", opts)
vim.keymap.set("n", "<leader>cb", ":CodexCLISend<CR>", opts)
vim.keymap.set("v", "<leader>cb", ":'<,'>CodexCLISend<CR>", opts)
```

## Troubleshooting

### Common Issues

#### 1. Codex CLI Not Found

```bash
# Check if codex is in PATH
which codex

# If not found, install it:
npm install -g @openai/codex

# Or add to PATH if installed locally
export PATH="$PATH:$(npm prefix -g)/bin"
```

#### 2. Authentication Issues

```bash
# Check authentication status
codex auth status

# Re-authenticate if needed
codex auth

# Or set API key manually
export OPENAI_API_KEY="your-key-here"
```

#### 3. Connection Issues

Enable debug logging to diagnose:

```lua
require("codexcli").setup({
  logger = {
    level = "debug",
    file = vim.fn.expand("~/codexcli-debug.log"),
  },
})
```

Then check the log file:

```bash
tail -f ~/codexcli-debug.log
```

#### 4. WebSocket Server Issues

Check if the server is running:

```vim
:CodexCLIStatus
```

If issues persist, restart the integration:

```vim
:CodexCLIStop
:CodexCLIStart
```

### Debug Commands

```vim
" Check plugin status
:CodexCLIStatus

" Debug information (if configured)
:CodexCLIDebug

" View logs
:edit ~/codexcli.log
```

## Example Workflow

1. **Start your session**:
   ```vim
   :CodexCLIStart
   ```

2. **Add your project files**:
   ```vim
   :CodexCLIAdd src/main.py
   :CodexCLIAdd tests/test_main.py
   :CodexCLIAdd README.md
   ```

3. **Open Codex CLI**:
   ```vim
   :CodexCLI
   ```

4. **Work with specific code**:
   - Select code in visual mode
   - Press `<leader>cb` to send selection

5. **Chat with Codex**:
   - Type in the terminal to interact with Codex
   - Codex will have context of all sent files

6. **Clean up**:
   ```vim
   :CodexCLIStop
   ```

## Next Steps

- Check out the [examples/config.lua](examples/config.lua) for more configuration options
- Read the full documentation in [doc/codexcli.md](doc/codexcli.md)
- Report issues or contribute at [GitHub](https://github.com/filiso/codexcli.nvim)

Happy coding with AI! 🚀