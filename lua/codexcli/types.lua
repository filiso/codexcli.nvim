---@alias CodexCLILogLevel "debug" | "info" | "warn" | "error"

---@class CodexCLIVersion
---@field major number
---@field minor number
---@field patch number
---@field prerelease string|nil
---@field string fun(self: CodexCLIVersion): string

---@class CodexCLIState
---@field config CodexCLIConfig
---@field server table|nil
---@field port number|nil
---@field auth_token string|nil
---@field initialized boolean
---@field mention_queue table[]
---@field mention_timer table|nil
---@field connection_timer table|nil

---@class CodexCLIModel
---@field name string Display name for the model
---@field value string API model name

---@class CodexCLILoggerConfig
---@field level CodexCLILogLevel
---@field enabled boolean
---@field file string|nil

---@class CodexCLITerminalConfig
---@field git_repo_cwd boolean|nil
---@field cwd string|nil
---@field cwd_provider string|nil

return {}