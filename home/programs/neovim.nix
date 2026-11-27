{
  config,
  pkgs,
  lib,
  flakePath ? /etc/nixos,
  ...
}:
# Neovim with a stock LazyVim setup.
#
# The config lives in ./nvim as a plain LazyVim starter directory and is
# linked (not copied) to ~/.config/nvim, so :LazyExtras, :Lazy update
# (lazy-lock.json) and edits land straight in the repo and are shared by every
# host. lazy.nvim installs the plugins; Nix only provides Neovim and the
# external tools LazyVim expects on $PATH (Mason is disabled, see
# nvim/lua/plugins/nix.lua).
let
  profiles = config.home.profiles;
  enabled =
    profiles.cli.enable
    || (profiles.desktop.enable && profiles.desktop.powerUserTools.enable);
in {
  config = lib.mkIf enabled {
    programs.neovim = {
      enable = true;
      defaultEditor = true;
      viAlias = true;
      vimAlias = true;
      vimdiffAlias = true;
      withRuby = false;
      withPython3 = false;

      # Only visible to nvim (wrapper PATH), not the rest of the system.
      extraPackages = with pkgs;
        [
          # LazyVim requirements
          git
          curl
          ripgrep
          fd
          fzf
          lazygit
          tree-sitter # builds treesitter parsers (nvim-treesitter main)

          # Core LazyVim (lua, shell)
          lua-language-server
          stylua
          shfmt

          # lang.typescript / lang.json
          vtsls
          vscode-langservers-extracted

          # lang.markdown
          marksman
          markdownlint-cli2
          markdown-toc

          # lang.python
          pyright
          ruff

          # lang.go (the go toolchain itself comes from project dev-shells)
          gopls
          gotools # goimports
          gofumpt
          gomodifytags
          impl

          # lang.rust (rustaceanvim)
          rust-analyzer

          # lang.nix
          nil
          statix
          alejandra

          # lang.tex (vimtex + texlab)
          texlab

          # snacks.image: images, PDFs and LaTeX math inline
          imagemagick
          ghostscript
        ]
        # C compiler for treesitter parsers; macOS uses Xcode CLT's clang.
        # trash for the snacks explorer; macOS ships /usr/bin/trash.
        ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [gcc trash-cli];

      # snacks.picker frecency/history db. macOS finds the system libsqlite3 on
      # its own; NixOS has no global lib path, so point snacks at Nix's.
      extraWrapperArgs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        "--set"
        "SNACKS_SQLITE3"
        "${lib.getLib pkgs.sqlite}/lib/libsqlite3.so"
      ];
    };

    xdg = {
      configFile."nvim".source =
        config.lib.file.mkOutOfStoreSymlink "${toString flakePath}/home/programs/nvim";
      # HM writes an init.lua that only disables providers; it would land inside
      # the linked directory. nvim/lua/config/options.lua does the same instead.
      configFile."nvim/init.lua".enable = lib.mkForce false;

      desktopEntries.nvim = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        name = "Neovim";
        genericName = "Text Editor";
        exec = "kitty nvim %U";
        terminal = false;
        type = "Application";
        categories = ["Utility" "TextEditor"];
        mimeType = ["text/plain"];
      };
    };
  };
}
