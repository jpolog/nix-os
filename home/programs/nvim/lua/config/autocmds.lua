-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
-- Add any additional autocmds here

-- The nixos repo is not alejandra-clean yet; format Nix by hand (<leader>cf)
-- instead of rewriting whole files on save.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "nix",
  callback = function()
    vim.b.autoformat = false
  end,
})
