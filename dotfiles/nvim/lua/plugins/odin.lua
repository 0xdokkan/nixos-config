-- Odin: LazyVim has no extra for it, so the language server is declared
-- here. ols comes from the Odin dev shell (templates/odin), next to the
-- compiler it has to match: Mason never installs it, and outside that
-- shell there is no Odin LSP. As for every language: enter the shell
-- first, then start nvim.
local has_ols = vim.fn.executable("ols") == 1

return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        ols = {
          enabled = has_ols,
          mason = false,
          init_options = {
            -- LazyVim formats on save through the language server, and
            -- odinfmt's style would rewrite nearly every existing file.
            -- Set this to true to format Odin on save.
            enable_format = false,
          },
        },
      },
    },
  },
}
