-- Catppuccin; `NVIM_LIGHT=1 nvim` (the `nvl` shell function) opens in latte
local light = vim.env.NVIM_LIGHT == "1"

return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    opts = {
      flavour = light and "latte" or "mocha",
      -- LazyVim already lists the integrations; auto-detection calls
      -- vim.pack.get(), which creates an empty site/pack/core and makes
      -- :checkhealth lazy warn about "existing packages".
      auto_integrations = false,
    },
  },
  { "LazyVim/LazyVim", opts = { colorscheme = "catppuccin" } },
}
