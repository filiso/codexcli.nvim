-- Example lazy.nvim configuration for codexcli.nvim
-- Add this to your lazy.nvim plugin specification
--
-- Usage:
-- 1. Copy this file to your Neovim config directory
-- 2. Include it in your lazy.nvim setup
-- 3. Choose one of the configurations below based on your needs

-- Configuration 1: Simple setup with immediate loading
-- Best for: Users who want commands available immediately without complexity
local simple_config = {
  "filiso/codexcli.nvim",
  lazy = false, -- Load immediately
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
  end,
}

-- Configuration 2: Lazy loading with command triggers
-- Best for: Performance-conscious users who want faster Neovim startup
local lazy_config = {
  "filiso/codexcli.nvim",
  -- Specify commands to trigger lazy loading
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
      auto_start = false,
      terminal_cmd = "codex",
      focus_after_send = true,
      logger = {
        level = "info",
        enabled = true,
      },
    })
  end,
}

-- Configuration 3: Advanced setup with keymaps
-- Best for: Users who want quick access via keybindings
local advanced_config = {
  "filiso/codexcli.nvim",
  lazy = false,
  keys = {
    { "<leader>cs", ":CodexCLIStart<CR>", desc = "Start Codex CLI" },
    { "<leader>cq", ":CodexCLIStop<CR>", desc = "Stop Codex CLI" },
    { "<leader>ct", ":CodexCLI<CR>", desc = "Toggle Codex CLI terminal" },
    { "<leader>ca", ":CodexCLIAdd %<CR>", desc = "Add current file to Codex" },
    { "<leader>cb", ":CodexCLISend<CR>", desc = "Send buffer to Codex" },
    { "<leader>cv", ":'<,'>CodexCLISend<CR>", mode = "v", desc = "Send selection to Codex" },
  },
  config = function()
    require("codexcli").setup({
      auto_start = false,
      terminal_cmd = "codex",
      focus_after_send = true,
      track_selection = true,
      track_cursor_moves = false, -- Keep disabled for performance
      selection_debounce_ms = 300,
      logger = {
        level = "info",
        enabled = true,
      },
    })
  end,
}

-- Configuration 4: Auto-start with debugging
-- Best for: Development and troubleshooting
local debug_config = {
  "filiso/codexcli.nvim",
  lazy = false,
  config = function()
    require("codexcli").setup({
      auto_start = true, -- Start automatically
      terminal_cmd = "codex",
      focus_after_send = true,
      track_selection = true,
      logger = {
        level = "debug",
        enabled = true,
        file = vim.fn.expand("~/codexcli-debug.log"),
      },
    })
  end,
}

-- Configuration 5: Minimal with lazy loading and event triggers
-- Best for: Maximum performance with event-based loading
local event_config = {
  "filiso/codexcli.nvim",
  event = "VeryLazy", -- Load after startup is complete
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
      auto_start = false,
      terminal_cmd = "codex",
      logger = {
        level = "info",
        enabled = true,
      },
    })
  end,
}

-- Return the configuration you want to use
-- Uncomment one of the following lines:

return simple_config  -- Recommended for most users
-- return lazy_config
-- return advanced_config
-- return debug_config
-- return event_config
