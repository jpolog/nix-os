return {
  {
    "folke/snacks.nvim",
    opts = {
      scroll = { enabled = false }, -- no smooth scrolling
      image = {}, -- inline images/LaTeX math in kitty (replaces image.nvim)
      picker = {
        db = { sqlite3_path = vim.env.SNACKS_SQLITE3 }, -- set by the Nix wrapper on NixOS
        sources = {
          explorer = {
            hidden = true, -- show dotfiles (H toggles)
            ignored = true, -- show gitignored files (I toggles)
            auto_preview = false,
            layout = { preset = "sidebar", preview = "bottom" },
            win = { list = { keys = { ["P"] = "toggle_preview" } } },
          },
        },
      },
    },
  },
}
