# codexcli.nvim

Neovim integration for OpenAI's Codex CLI, inspired by claudecode.nvim's architecture.

## Features

- **WebSocket Integration**: Pure Lua WebSocket server implementation for seamless communication with Codex CLI
- **@ Mentions**: Send files and code selections to Codex CLI using @ mentions
- **Terminal Integration**: Built-in terminal management for running Codex CLI
- **Discovery Protocol**: Automatic discovery via lock files compatible with Codex CLI
- **Model Selection**: Support for OpenAI's latest models (o1, GPT-4, etc.)
- **Zero Dependencies**: Built entirely with Neovim built-ins (`vim.loop`, `vim.json`)

## Requirements

- Neovim >= 0.8.0
- OpenAI Codex CLI (`npm install -g @openai/codex`)
- Valid OpenAI API key configured for Codex CLI

## Installation

### Using [lazy.nvim](https://github.com/folke/lazy.nvim)

**Option 1: Load immediately (simplest)**
```lua
{
  "filiso/codexcli.nvim",
  lazy = false, -- Load immediately so commands are available
  config = function()
    require("codexcli").setup({
      -- Optional configuration
      auto_start = false,
      terminal_cmd = "codex",
      focus_after_send = true,
    })
  end,
}
```

**Option 2: Lazy load with command triggers (recommended for better startup performance)**
```lua
{
  "filiso/codexcli.nvim",
  cmd = {
    "CodexCLI",
    "CodexCLIStart",
    "CodexCLIStop",
    "CodexCLIStatus",
    "CodexCLIOpen",
    "CodexCLIClose",
    "CodexCLIAdd",
    "CodexCLISend",
  },
  config = function()
    require("codexcli").setup({
      -- Optional configuration
      auto_start = false,
      terminal_cmd = "codex",
      focus_after_send = true,
    })
  end,
}
```

> **Note**: If you don't specify `lazy = false` or `cmd`, lazy.nvim will lazy-load the plugin by default, and commands won't be available until the plugin is loaded. Use one of the options above to ensure commands are registered.

### Using [packer.nvim](https://github.com/wbthomason/packer.nvim)

```lua
use {
  "filiso/codexcli.nvim",
  config = function()
    require("codexcli").setup()
  end,
}
```

## Configuration

The plugin comes with sensible defaults but can be customized:

```lua
require("codexcli").setup({
  -- Start integration automatically when Neovim loads
  auto_start = false,
  
  -- Connection settings
  connection_timeout = 10000, -- 10 seconds
  connection_wait_delay = 200, -- 200ms delay after connection
  queue_timeout = 30000, -- 30 seconds for queued messages
  
  -- UI behavior
  focus_after_send = false, -- Focus terminal after sending @ mention
  track_selection = true, -- Track and send selection changes
  track_cursor_moves = false, -- Track cursor movements (can impact performance, disabled by default)
  selection_debounce_ms = 250, -- Debounce delay for cursor tracking (higher = better performance)
  
  -- Terminal configuration
  terminal_cmd = "codex", -- Command to run Codex CLI
  env = {
    ENABLE_IDE_INTEGRATION = "true",
  },
  
  -- Logging
  logger = {
    level = "info", -- "debug", "info", "warn", "error"
    enabled = true,
    file = nil, -- Optional log file path
  },
  
  -- Available models for selection
  models = {
    { name = "o1-mini (default)", value = "o1-mini" },
    { name = "o1-preview", value = "o1-preview" },
    { name = "gpt-4o", value = "gpt-4o" },
    -- Add more models as needed
  },
})
```

### Performance Note

By default, cursor movement tracking is **disabled** (`track_cursor_moves = false`) to avoid performance impact during rapid navigation. The plugin will still track visual mode selections and explicit commands. If you want real-time cursor position updates sent to Codex CLI, you can enable it:

```lua
require("codexcli").setup({
  track_cursor_moves = true,  -- Enable cursor tracking (may impact performance)
  selection_debounce_ms = 300, -- Increase debounce for better performance
})
```

## Usage

### Basic Commands

- `:CodexCLIStart` - Start the Codex CLI integration
- `:CodexCLIStop` - Stop the integration
- `:CodexCLIStatus` - Check integration status
- `:CodexCLI` - Toggle Codex CLI terminal window
- `:CodexCLIOpen` - Open Codex CLI terminal
- `:CodexCLIClose` - Close Codex CLI terminal

### Sending Files to Codex

- `:CodexCLIAdd <file> [start_line] [end_line]` - Add file/range to Codex context
- `:CodexCLISend` - Send current buffer to Codex
- `:'<,'>CodexCLISend` - Send visual selection to Codex

### Example Workflow

1. Start the integration: `:CodexCLIStart`
2. Add files to context: `:CodexCLIAdd src/main.py`
3. Send current selection: `:'<,'>CodexCLISend`
4. Open Codex terminal: `:CodexCLI`
5. Interact with Codex CLI in the terminal

## How It Works

The plugin implements a WebSocket server that Codex CLI connects to automatically:

1. **Discovery**: Creates lock files in `~/.codex/ide/` for Codex CLI to discover
2. **WebSocket Server**: Starts a local WebSocket server on random port
3. **Authentication**: Uses secure token-based authentication
4. **@ Mentions**: Sends file content as @ mentions to Codex CLI
5. **Bidirectional Communication**: Supports both sending data to Codex and receiving responses

## Architecture

Based on claudecode.nvim's proven architecture:

- **Pure Lua Implementation**: No external dependencies
- **Thread Safety**: Uses `vim.schedule()` for Neovim API calls
- **Resource Management**: Automatic cleanup on exit
- **Modular Design**: Clean separation of concerns

## Troubleshooting

### Common Issues

1. **Commands not available (typing `:CodexCLI` and pressing Tab doesn't show completions)**:
   - **Cause**: Plugin is being lazy-loaded by your plugin manager without command triggers
   - **Solution for lazy.nvim**: Add `lazy = false` or specify `cmd` list in your configuration (see Installation section above)
   - **Verification**: Run `:lua print(vim.g.loaded_codexcli)` - should output `1` if plugin is loaded
   - **Alternative**: Run any CodexCLI command (e.g., `:CodexCLIStart`) to trigger plugin loading

2. **Codex CLI not connecting**:
   - Ensure Codex CLI is installed: `npm install -g @openai/codex`
   - Check API key configuration: `codex auth`
   - Verify port environment variable is set

3. **Authentication errors**:
   - Restart the integration: `:CodexCLIStop` then `:CodexCLIStart`
   - Check lock file permissions in `~/.codex/ide/`

4. **Terminal not opening**:
   - Verify `terminal_cmd` is correct in configuration
   - Check if Codex CLI is in your PATH

### Debug Mode

Enable debug logging to troubleshoot issues:

```lua
require("codexcli").setup({
  logger = {
    level = "debug",
    file = vim.fn.expand("~/codexcli.log"), -- Optional log file
  },
})
```

## Contributing

Contributions are welcome! Please feel free to submit issues and pull requests.

## License

MIT License - see [LICENSE](LICENSE) file for details.

## Acknowledgments

- Inspired by [claudecode.nvim](https://github.com/coder/claudecode.nvim)
- Built for [OpenAI Codex CLI](https://github.com/openai/codex)
