-- LSP servers, formatters and linters are installed by Nix
-- (home/programs/neovim.nix), so ares and athena run identical versions and
-- nothing gets downloaded into ~/.local at runtime. LazyVim supports this:
-- with Mason disabled, lspconfig/conform/nvim-lint just use what is on $PATH.
return {
  { "mason-org/mason.nvim", enabled = false },
  { "mason-org/mason-lspconfig.nvim", enabled = false },

  -- Repo formatter is alejandra (flake.nix `formatter`), not LazyVim's nixfmt
  {
    "stevearc/conform.nvim",
    opts = { formatters_by_ft = { nix = { "alejandra" } } },
  },
}
