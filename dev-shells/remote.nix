{ pkgs }:

let
  # 1. Sesh config
  seshToml = pkgs.writeText "sesh.toml" ''
    [default_session]
    preview_command = "${pkgs.eza}/bin/eza --all --git --icons --color=always {} 2>/dev/null || ls -la {}"

    [[session]]
    name = "Workspace 💻"
    path = "~"

    [[session]]
    name = "Projects 📂"
    path = "~/Projects"
  '';

  seshWrapped = pkgs.writeShellScriptBin "sesh" ''
    exec ${pkgs.sesh}/bin/sesh -C ${seshToml} "$@"
  '';

  tmuxSessionizer = pkgs.writeShellScriptBin "tmux-sessionizer" ''
    #!/usr/bin/env bash
    set -eo pipefail

    # Ensure stdin is attached to a terminal (e.g. when called from a ZLE widget)
    if [[ ! -t 0 ]]; then
      exec < /dev/tty 2>/dev/null || exec <&1
    fi

    if [[ $# -eq 1 ]]; then
      exec ${seshWrapped}/bin/sesh connect "$1"
    fi

    session=$(${seshWrapped}/bin/sesh list --icons | ${pkgs.fzf}/bin/fzf --height 65% --reverse --ansi \
      --border-label ' ⚡ Sesh / Tmux Sessionizer ' \
      --prompt '⚡ ' \
      --header ' ^a all │ ^t tmux │ ^g configs │ ^x zoxide │ ^d kill ' \
      --bind 'tab:down,btab:up' \
      --bind 'ctrl-a:change-prompt(⚡ )+reload(${seshWrapped}/bin/sesh list --icons)' \
      --bind 'ctrl-t:change-prompt(🪟 )+reload(${seshWrapped}/bin/sesh list -t --icons)' \
      --bind 'ctrl-g:change-prompt(⚙️ )+reload(${seshWrapped}/bin/sesh list -c --icons)' \
      --bind 'ctrl-x:change-prompt(📁 )+reload(${seshWrapped}/bin/sesh list -z --icons)' \
      --bind 'ctrl-d:execute(tmux kill-session -t {2..} 2>/dev/null)+change-prompt(⚡ )+reload(${seshWrapped}/bin/sesh list --icons)')

    [[ -z "$session" ]] && exit 0
    exec ${seshWrapped}/bin/sesh connect "$session"
  '';

  # 2. Tmux configuration (completely self-contained in the Nix store)
  tmuxConf = pkgs.writeText "tmux.conf" ''
    set -g default-terminal "tmux-256color"
    set -as terminal-features ",xterm-256color:RGB"
    set -s escape-time 0
    set -g mouse on
    set -g history-limit 50000
    setw -g mode-keys vi

    # Prefix C-a
    unbind C-b
    set-option -g prefix C-a
    bind-key C-a send-prefix

    # Splits
    bind | split-window -h -c "#{pane_current_path}"
    bind - split-window -v -c "#{pane_current_path}"

    # Vim-style navigation
    bind h select-pane -L
    bind j select-pane -D
    bind k select-pane -U
    bind l select-pane -R

    # Sessionizer popup (prefix + f)
    bind-key -r f display-popup -E -w 75% -h 75% "${tmuxSessionizer}/bin/tmux-sessionizer"

    # Status styling
    set -g status-position top
    set -g status-style bg=default
    set -g status-left "#[fg=#1e1e2e,bg=#cba6f7,bold]  #S #[bg=default] "
    set -g status-left-length 50
    set -g status-right "#[fg=#cba6f7,bold]%H:%M "
    setw -g window-status-format "#[fg=#6c7086] #I:#W "
    setw -g window-status-current-format "#[fg=#cba6f7,bold]  #I:#W "
  '';

  tmuxWrapped = pkgs.writeShellScriptBin "tmux" ''
    exec ${pkgs.tmux}/bin/tmux -f ${tmuxConf} "$@"
  '';

  # 3. Neovim plugins linkFarm and LazyVim config in the Nix store
  lazyPlugins = pkgs.linkFarm "lazy-plugins" (with pkgs.vimPlugins; [
    { name = "lazy.nvim"; path = lazy-nvim; }
    { name = "LazyVim"; path = LazyVim; }
    { name = "bufferline.nvim"; path = bufferline-nvim; }
    { name = "lualine.nvim"; path = lualine-nvim; }
    { name = "tokyonight.nvim"; path = tokyonight-nvim; }
    { name = "catppuccin"; path = catppuccin-nvim; }
    { name = "nvim-cmp"; path = nvim-cmp; }
    { name = "cmp-buffer"; path = cmp-buffer; }
    { name = "cmp-path"; path = cmp-path; }
    { name = "cmp-nvim-lsp"; path = cmp-nvim-lsp; }
    { name = "nvim-lspconfig"; path = nvim-lspconfig; }
    { name = "telescope.nvim"; path = telescope-nvim; }
    { name = "plenary.nvim"; path = plenary-nvim; }
    { name = "which-key.nvim"; path = which-key-nvim; }
    { name = "gitsigns.nvim"; path = gitsigns-nvim; }
    { name = "nvim-treesitter"; path = nvim-treesitter; }
    { name = "conform.nvim"; path = conform-nvim; }
    { name = "mini.ai"; path = mini-ai; }
    { name = "mini.pairs"; path = mini-pairs; }
    { name = "mini.surround"; path = mini-surround; }
    { name = "vim-tmux-navigator"; path = vim-tmux-navigator; }
  ]);

  nvimConfig = pkgs.runCommand "nvim-remote-config" { } ''
    mkdir -p $out/nvim/lua/config
    
    cat << 'EOF' > $out/nvim/init.lua
vim.opt.rtp:prepend("${pkgs.vimPlugins.lazy-nvim}")
require("config.options")
require("config.lazy")
require("config.keymaps")
EOF

    cat << 'EOF' > $out/nvim/lua/config/options.lua
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

local opt = vim.opt
opt.autowrite = true
opt.clipboard = "unnamedplus"
opt.completeopt = "menu,menuone,noselect"
opt.confirm = true
opt.cursorline = true
opt.expandtab = true
opt.ignorecase = true
opt.mouse = "a"
opt.number = true
opt.relativenumber = true
opt.shiftround = true
opt.shiftwidth = 2
opt.smartcase = true
opt.smartindent = true
opt.splitbelow = true
opt.splitright = true
opt.tabstop = 2
opt.termguicolors = true
opt.timeoutlen = 300
opt.undofile = true
opt.updatetime = 200
EOF

    cat << 'EOF' > $out/nvim/lua/config/lazy.lua
local lazypath = "${lazyPlugins}"
require("lazy").setup({
  spec = {
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },
    { import = "lazyvim.plugins.extras.lang.typescript" },
    { import = "lazyvim.plugins.extras.lang.json" },
    { import = "lazyvim.plugins.extras.lang.markdown" },
    { import = "lazyvim.plugins.extras.lang.rust" },
    { import = "lazyvim.plugins.extras.lang.python" },
    { import = "lazyvim.plugins.extras.lang.go" },
  },
  defaults = { lazy = false, version = false },
  dev = {
    path = lazypath,
    patterns = { "" },
    fallback = true,
  },
  performance = {
    rtp = {
      reset = false,
    },
  },
})
EOF

    cat << 'EOF' > $out/nvim/lua/config/keymaps.lua
local map = vim.keymap.set
map("n", "<leader>w", "<cmd>w<cr>", { desc = "Save File" })
map("n", "<leader>q", "<cmd>q<cr>", { desc = "Quit" })
map("n", "<C-h>", "<C-w>h", { desc = "Go to Left Window" })
map("n", "<C-j>", "<C-w>j", { desc = "Go to Lower Window" })
map("n", "<C-k>", "<C-w>k", { desc = "Go to Upper Window" })
map("n", "<C-l>", "<C-w>l", { desc = "Go to Right Window" })
EOF
  '';

  # 4. Zsh configuration directory (ZDOTDIR)
  zshDir = pkgs.runCommand "zsh-remote-dir" { } ''
    mkdir -p $out
    cat << 'EOF' > $out/.zshrc
# Self-contained Nix Zsh environment
export TERM=xterm-256color
export EDITOR="nvim"
export VISUAL="nvim"

# Starship prompt
eval "$(${pkgs.starship}/bin/starship init zsh)"

# History in user home to preserve history across sessions
HISTFILE="$HOME/.zsh_history_remote"
HISTSIZE=10000
SAVEHIST=10000
setopt HIST_IGNORE_DUPS SHARE_HISTORY

# Aliases
alias l="${pkgs.eza}/bin/eza -lh --icons"
alias ll="${pkgs.eza}/bin/eza -lha --icons"
alias la="${pkgs.eza}/bin/eza -a --icons"
alias lt="${pkgs.eza}/bin/eza --tree --icons"
alias cat="${pkgs.bat}/bin/bat"
alias grep="${pkgs.ripgrep}/bin/rg"
alias find="${pkgs.fd}/bin/fd"
alias py="python3"
alias ipy="ipython"
alias ts="tmux-sessionizer"

# Tmux Sessionizer (Ctrl+F)
sesh-widget() {
  {
    exec </dev/tty 2>/dev/null
    exec <&1
    tmux-sessionizer
  } always {
    zle reset-prompt
  }
}
zle -N sesh-widget
bindkey '^f' sesh-widget

# Vi mode
bindkey -v
EOF
  '';

in
pkgs.mkShell {
  name = "remote-cli-env";

  packages = with pkgs; [
    # Wrapped self-contained tools
    tmuxWrapped
    seshWrapped
    tmuxSessionizer
    tmuxp
    neovim
    codex # Lightweight coding agent for changes on the spot

    # Shell & prompt
    zsh
    starship

    # Fast CLI tools
    fzf
    ripgrep
    fd
    eza
    bat
    jq
    git
  ];

  shellHook = ''
    export XDG_CONFIG_HOME="${nvimConfig}"
    export ZDOTDIR="${zshDir}"
    export SHELL="${pkgs.zsh}/bin/zsh"
    export EDITOR="nvim"
    export VISUAL="nvim"

    echo ""
    echo "⚡ Welcome to your Self-Contained Remote Environment!"
    echo "   • Neovim, Tmux, Sesh, and Zsh are loaded entirely from the Nix store."
    echo "   • Zero files written to host \$HOME (no dotfiles copied)."
    echo "   • Press Ctrl+F in the shell or Prefix+f in Tmux for Sesh."
    echo ""

    # Auto-launch zsh if interactive
    if [ -z "$IN_REMOTE_SHELL" ] && [ -t 1 ]; then
      export IN_REMOTE_SHELL=1
      exec ${pkgs.zsh}/bin/zsh -i
    fi
  '';
}
