-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- vimtex: native PDF viewer per OS (both support SyncTeX forward/inverse search)
-- (zathura_simple: no xdotool needed, which is X11-only anyway on Hyprland)
vim.g.vimtex_view_method = vim.fn.has("mac") == 1 and "skim" or "zathura_simple"
vim.g.vimtex_view_skim_sync = 1 -- forward search after each compile
vim.g.vimtex_view_skim_activate = 1 -- bring Skim to front on \lv

-- No remote-plugin providers (nothing here needs them; silences checkhealth)
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_python3_provider = 0
vim.g.loaded_ruby_provider = 0
