-- Example configuration for codexcli.nvim
-- Save this as ~/.config/nvim/lua/config/codexcli.lua
-- Then require it in your init.lua with: require("config.codexcli")

return {
  -- Basic setup with minimal configuration
  basic = function()
    require("codexcli").setup({
      -- Start automatically when Neovim loads
      auto_start = false,
      
      -- Terminal integration
      terminal_cmd = "codex", -- Make sure codex is in your PATH
      focus_after_send = true,
      
      -- Logger
      logger = {
        level = "info",
        enabled = true,
      },
    })
  end,
  
  -- Advanced setup with debugging and custom models
  advanced = function()
    require("codexcli").setup({
      -- Enable auto-start for convenience
      auto_start = true,
      
      -- Connection settings
      connection_timeout = 15000, -- 15 seconds
      connection_wait_delay = 300, -- 300ms delay
      queue_timeout = 45000,       -- 45 seconds
      
      -- UI behavior
      focus_after_send = true,
      track_selection = true,
      track_cursor_moves = false,  -- Keep disabled for better performance
      selection_debounce_ms = 300, -- Higher debounce for smoother experience
      visual_demotion_delay_ms = 150,
      
      -- Terminal configuration
      terminal_cmd = "codex",
      env = {
        ENABLE_IDE_INTEGRATION = "true",
        -- Add custom environment variables if needed
        -- OPENAI_API_KEY = "your-key-here", -- Better to set this in your shell
      },
      
      -- Debug logging
      logger = {
        level = "debug",
        enabled = true,
        file = vim.fn.expand("~/codexcli-debug.log"), -- Log to file for debugging
      },
      
      -- Custom model selection
      models = {
        { name = "o1-mini (fast)", value = "o1-mini" },
        { name = "o1-preview (advanced)", value = "o1-preview" },
        { name = "o1-pro (premium)", value = "o1-pro" },
        { name = "GPT-4o", value = "gpt-4o" },
        { name = "GPT-4o-mini", value = "gpt-4o-mini" },
        { name = "GPT-4 Turbo", value = "gpt-4-turbo" },
      },
    })
    
    -- Optional: Set up keymaps for convenience
    local opts = { noremap = true, silent = true }
    vim.keymap.set("n", "<leader>cs", ":CodexCLIStart<CR>", opts)
    vim.keymap.set("n", "<leader>cq", ":CodexCLIStop<CR>", opts)
    vim.keymap.set("n", "<leader>ct", ":CodexCLI<CR>", opts)
    vim.keymap.set("n", "<leader>ca", ":CodexCLIAdd %<CR>", opts) -- Add current file
    vim.keymap.set("n", "<leader>cb", ":CodexCLISend<CR>", opts)  -- Send current buffer
    vim.keymap.set("v", "<leader>cb", ":'<,'>CodexCLISend<CR>", opts) -- Send visual selection
  end,
  
  -- Development/testing setup
  development = function()
    require("codexcli").setup({
      auto_start = false, -- Manual start for testing
      
      -- Shorter timeouts for development
      connection_timeout = 5000,
      connection_wait_delay = 100,
      queue_timeout = 10000,
      
      -- Enable all tracking for testing (with reasonable performance)
      track_selection = true,
      track_cursor_moves = false, -- Still off by default even in dev mode
      selection_debounce_ms = 200, -- Lower for more responsive testing
      focus_after_send = false, -- Don't steal focus during testing
      
      -- Detailed logging
      logger = {
        level = "debug",
        enabled = true,
        file = vim.fn.expand("~/codexcli-dev.log"),
      },
      
      -- Development environment
      terminal_cmd = "codex",
      env = {
        ENABLE_IDE_INTEGRATION = "true",
        -- Add any development-specific env vars
      },
    })
    
    -- Development keymaps
    local opts = { noremap = true, silent = true }
    vim.keymap.set("n", "<F9>", ":CodexCLIStart<CR>", opts)
    vim.keymap.set("n", "<F10>", ":CodexCLIStop<CR>", opts)
    vim.keymap.set("n", "<F11>", ":CodexCLIStatus<CR>", opts)
    vim.keymap.set("n", "<F12>", ":CodexCLI<CR>", opts)
    
    -- Debug helpers
    vim.api.nvim_create_user_command("CodexCLIDebug", function()
      local codexcli = require("codexcli")
      local status = codexcli.state
      print("CodexCLI Debug Info:")
      print("  Initialized:", status.initialized)
      print("  Server:", status.server ~= nil)
      print("  Port:", status.port)
      print("  Connected:", codexcli.is_codex_connected())
      print("  Queue size:", #status.mention_queue)
    end, { desc = "Show debug information" })
  end,
}