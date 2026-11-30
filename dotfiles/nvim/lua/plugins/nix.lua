-- Lazy manages the plugins; Mason manages the external executables. The
-- bootstrap and lazy-lock.json stay unchanged. Open nvim AFTER nix develop /
-- direnv: the devshell's environment does not reach an editor already open.
local uv = vim.uv or vim.loop

local function nix_executable(command)
  if type(command) ~= "string" then
    return nil
  end
  local path = vim.fn.exepath(command)
  local real = path ~= "" and uv.fs_realpath(path) or nil
  if real and real:sub(1, 11) == "/nix/store/" then
    return path
  end
end

-- NixOS, or an environment with Nix binaries in PATH (on Arch too).
-- Detected before Mason can prepend its own bin directory.
local using_nix = uv.fs_stat("/etc/NIXOS") ~= nil
for directory in (vim.env.PATH or ""):gmatch("[^:]+") do
  local real = uv.fs_realpath(directory)
  if real and real:sub(1, 11) == "/nix/store/" then
    using_nix = true
    break
  end
end
if not using_nix then
  return {}
end

-- Only packages replaceable by these commands. Finding "codelldb" is not
-- enough: the Rust extra also uses its libraries inside $MASON.
local tool_commands = {
  stylua = { "stylua" },
  shfmt = { "shfmt" },
  shellcheck = { "shellcheck" },
  goimports = { "goimports" },
  gofumpt = { "gofumpt" },
  gomodifytags = { "gomodifytags" },
  impl = { "impl" },
  ["golangci-lint"] = { "golangci-lint" },
  cmakelang = { "cmake-format", "cmake-lint" },
  cmakelint = { "cmakelint" },
  ["erb-formatter"] = { "erb-format" },
  ["erb-lint"] = { "erblint" },
  sqlfluff = { "sqlfluff" },
}

return {
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      -- Conform/nvim-lint and the LSPs find HM wrappers and devshells first.
      -- Mason stays the fallback for the extras not yet provided by Nix.
      opts.PATH = "append"
      opts.ensure_installed = vim.tbl_filter(function(tool)
        local commands = tool_commands[tool]
        if not commands then
          return true
        end
        for _, command in ipairs(commands) do
          if not nix_executable(command) then
            return true
          end
        end
        return false
      end, opts.ensure_installed or {})
    end,
  },
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      for server, server_opts in pairs(opts.servers or {}) do
        if server ~= "*" and server_opts ~= false then
          local settings = server_opts == true and {} or server_opts
          if settings.enabled ~= false then
            local defaults = vim.lsp.config[server] or {}
            local cmd = settings.cmd or defaults.cmd
            local command = type(cmd) == "table" and cmd[1] or nil
            -- jdtls has a function cmd in lspconfig, while LazyVim delegates
            -- startup to nvim-jdtls. Don't replace other custom function cmds.
            if server == "jdtls" and settings.cmd == nil then
              command = "jdtls"
            end
            if nix_executable(command) then
              settings.mason = false
              opts.servers[server] = settings
            end
          end
        end
      end
    end,
  },
  {
    "mfussenegger/nvim-jdtls",
    optional = true,
    opts = function(_, opts)
      if not nix_executable(type(opts.cmd) == "table" and opts.cmd[1] or nil) then
        return
      end
      -- The Java extra adds this jar only because Mason is enabled, even
      -- if jdtls comes from Nix. Leave Lombok to the Nix wrapper/devshell
      -- and keep every other argument, including any custom javaagent.
      local mason_lombok = "--jvm-arg=-javaagent:" .. vim.fn.expand("$MASON/share/jdtls/lombok.jar")
      opts.cmd = vim.tbl_filter(function(argument)
        return argument ~= mason_lombok
      end, opts.cmd)
    end,
  },
}
