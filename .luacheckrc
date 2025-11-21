-- Luacheck configuration for codexcli.nvim

std = "luajit"
cache = true

-- Global vim object and common Neovim globals
globals = {
    "vim",
    "_G",
    "package",
    "require",
    "pcall",
    "xpcall",
    "type",
    "pairs",
    "ipairs",
    "next",
    "tostring",
    "tonumber",
    "string",
    "math",
    "table",
    "io",
    "os",
    "select"
}

-- Ignore certain warnings
ignore = {
    "212", -- Unused argument
    "213", -- Unused loop variable
    "312", -- Value assigned to a local variable is unused
    "631", -- Line is too long (we'll handle this with formatting)
}

-- Exclude generated or vendor files
exclude_files = {
    "**/node_modules/**",
    "**/vendor/**",
    "**/.git/**",
}

-- File-specific configurations
files = {
    ["plugin/*.lua"] = {
        globals = { "vim" },
        ignore = { "122" }, -- Setting read-only global variable 'vim'
    },
    ["lua/codexcli/**/*.lua"] = {
        globals = { "vim" },
    },
}

-- Maximum line length (can be overridden by stylua)
max_line_length = 120