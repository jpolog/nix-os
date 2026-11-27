-- Community-maintained fork (epwalsh/obsidian.nvim is archived).
-- Only loads on machines that actually have the vault.
local vault = vim.fn.expand("~/Vault")

return {
  {
    "obsidian-nvim/obsidian.nvim",
    version = "*",
    ft = "markdown",
    cond = vim.fn.isdirectory(vault) == 1,
    opts = {
      workspaces = { { name = "personal", path = vault } },
      legacy_commands = false,
    },
  },
}
