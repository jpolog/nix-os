{ config, pkgs, lib, ... }:

with lib;

{
  config = mkIf config.home.profiles.cli.enable {
    # Zellij - Modern terminal multiplexer (alternative to tmux)
    programs.zellij = {
      enable = true;
      
      settings = {
        theme = "catppuccin-mocha";
        default_shell = "zsh";
        pane_frames = false;
        
        # Keybindings mode
        keybinds = {
          normal = {
            "bind \"Alt h\"" = { MoveFocus = "Left"; };
            "bind \"Alt l\"" = { MoveFocus = "Right"; };
            "bind \"Alt j\"" = { MoveFocus = "Down"; };
            "bind \"Alt k\"" = { MoveFocus = "Up"; };
          };
        };
      };
    };
    
    # Atuin - Better shell history
    programs.atuin = {
      enable = true;
      
      settings = {
        auto_sync = true;
        sync_frequency = "5m";
        sync_address = "https://api.atuin.sh";
        search_mode = "fuzzy";
        filter_mode = "global";
        style = "compact";
        inline_height = 20;
        show_preview = true;
        enter_accept = true;
        
        # Keybindings
        keymap_mode = "vim-normal";
      };
    };
    
    # Direnv - Automatic environment loading
    programs.direnv = {
      enable = true;
      nix-direnv.enable = true;
      
      # Better prompt integration
      config = {
        global = {
          load_dotenv = true;
          strict_env = false;
        };
      };
    };
    
    # Zoxide - Smarter cd
    programs.zoxide = {
      enable = true;
      enableZshIntegration = true;
    };
    
    # FZF - Fuzzy finder
    programs.fzf = {
      enable = true;
      enableZshIntegration = true;
      
      # Hidden files are included, junk is dropped via ~/.config/fd/ignore.
      # No --follow: symlinks into /nix/store only surface binary names.
      defaultCommand = "fd --type f --hidden";
      defaultOptions = [
        "--height 40%"
        "--layout=reverse"
        "--border"
        "--inline-info"
        "--color=bg+:#313244,bg:#1e1e2e,spinner:#f5e0dc,hl:#f38ba8"
        "--color=fg:#cdd6f4,header:#f38ba8,info:#cba6f7,pointer:#f5e0dc"
        "--color=marker:#f5e0dc,fg+:#cdd6f4,prompt:#cba6f7,hl+:#f38ba8"
      ];
      
      fileWidget = {
        command = "fd --type f --hidden";
        options = [
          "--scheme=path"
          "--preview 'bat --color=always --line-range :500 {}'"
        ];
      };
      
      changeDirWidget = {
        command = "fd --type d --hidden";
        options = [ "--scheme=path" "--preview 'tree -C {} | head -200'" ];
      };

      historyWidget = {
        command = "";
      };
    };
    
    # Global fd ignore list: keeps fzf/fd away from caches, toolchains and
    # build output while still showing dotfiles like ~/.config
    xdg.configFile."fd/ignore".text = ''
      .git/
      .cache/
      .direnv/
      .nix-profile/
      .nix-defexpr/
      .local/share/Trash/
      .local/share/Steam/
      .local/share/flatpak/
      .var/
      .npm/
      .cargo/registry/
      .rustup/
      node_modules/
      __pycache__/
      target/
      result
      result-*
    '';

    # Bat - Better cat
    programs.bat = {
      enable = true;
      config = {
        theme = "Catppuccin-mocha";
        style = "numbers,changes,header";
        pager = "less -FR";
      };
    };

    # Yazi - Terminal File Manager
    programs.yazi = {
      enable = true;
      enableZshIntegration = true;
      shellWrapperName = "yy";
      settings = {
        # NOTE: yazi >= 25.x renamed [manager] to [mgr], moved the status-bar
        # separators into theme.toml, and replaced the shell-style "$@" opener
        # placeholder with its own %s splatter syntax. %s is already
        # shell-escaped by yazi, so it must NOT be wrapped in quotes.
        mgr = {
          show_hidden = false; # Start with hidden files off (like Ranger)
          sort_by = "mtime";
          sort_dir_first = true;
          sort_reverse = true;
          linemode = "smart_mtime"; # single compact column; no permissions
          ratio = [ 1 3 4 ];
        };
        # Linux: the ares apps. macOS: `open` hands files to the app macOS
        # has set as default (Finder > Get Info > Open with); Preview and
        # Skim (SyncTeX with vimtex) as the named choices.
        opener = if pkgs.stdenv.hostPlatform.isDarwin then {
          view_image = [
            { run = "open -a Preview %s"; desc = "View Image (Preview)"; block = false; }
            { run = "open %s"; desc = "Open with default app"; block = false; }
          ];
          view_video = [
            { run = "open %s"; desc = "Play Video (default app)"; block = false; }
          ];
          edit_text = [
            { run = "nvim %s"; desc = "Edit Text (nvim)"; block = true; }
            { run = "open -t %s"; desc = "Open in default text editor"; block = false; }
          ];
          open_pdf = [
            { run = "open -a Skim %s"; desc = "Open PDF (Skim)"; block = false; }
            { run = "zathura %s"; desc = "Open PDF (Zathura)"; block = false; orphan = true; }
            { run = "open -a Preview %s"; desc = "Open PDF (Preview)"; block = false; }
          ];
          default_open = [
            { run = "open %s"; desc = "Open with default app"; block = false; }
            { run = "open -R %s1"; desc = "Reveal in Finder"; block = false; }
          ];
        } else {
          view_image = [
            { run = "imv %s"; desc = "View Image (imv)"; block = false; }
          ];
          view_video = [
            { run = "mpv %s"; desc = "Play Video (mpv)"; block = false; }
          ];
          edit_text = [
            { run = "nvim %s"; desc = "Edit Text (nvim)"; block = true; }
          ];
          open_pdf = [
            { run = "zathura %s"; desc = "Open PDF (Zathura)"; block = false; }
            { run = "okular %s"; desc = "Open PDF (Okular)"; block = false; }
          ];
          default_open = [
            { run = "xdg-open %s1"; desc = "Open with default application"; block = false; }
          ];
        };
        open = {
          rules = [
            { mime = "image/*"; use = "view_image"; }
            { mime = "{video,audio}/*"; use = "view_video"; }
            { mime = "application/pdf"; use = "open_pdf"; }
            # Text and code files
            { mime = "text/*"; use = "edit_text"; }
            { mime = "application/{json,javascript,typescript,xml,x-yaml,x-toml,x-shellscript}"; use = "edit_text"; }
            # Everything else (Office documents, archives...): on macOS the
            # default app first; on Linux nvim first, then xdg-open
            { url = "*"; use = if pkgs.stdenv.hostPlatform.isDarwin
                then [ "default_open" "edit_text" ]
                else [ "edit_text" "default_open" ]; }
          ];
        };
      };

      # Status-bar separators moved out of yazi.toml into theme.toml in yazi 25.x.
      theme = {
        status = {
          sep_left = { open = ""; close = ""; };
          sep_right = { open = ""; close = ""; };
        };
      };

      keymap = {
        mgr.prepend_keymap = [
          # Sorting keybindings (Ranger-like)
          { on = [ "s" "n" ]; run = "sort name"; desc = "Sort by name"; }
          { on = [ "s" "m" ]; run = "sort mtime --reverse"; desc = "Sort by modification time (newest first)"; }
          { on = [ "s" "s" ]; run = "sort size --reverse"; desc = "Sort by size (largest first)"; }
          { on = [ "s" "e" ]; run = "sort extension"; desc = "Sort by extension"; }
          
          # Toggle hidden files (Ranger uses 'zh' or '.', many use '.')
          { on = [ "." ]; run = "hidden toggle"; desc = "Toggle hidden files"; }
          
          # UI toggles
          { on = [ "M" ]; run = "linemode"; desc = "Cycle linemode (size/mtime/permissions)"; }
          
          # External commands
          { on = [ "e" ]; run = "shell --block 'nvim %s'"; desc = "Edit with nvim"; }
          { on = [ "C" ]; run = ''shell --block 'tmux new-window -c "$PWD" -n nvim "nvim ."' ''; desc = "Open nvim in new tmux window"; }

          # Help (standard is '?' or '~')
          { on = [ "?" ]; run = "help"; desc = "Open help/commands list"; }
          { on = [ "~" ]; run = "help"; desc = "Open help/commands list"; }
        ];
      };
    };

    # Custom Yazi Linemode: Permissions + Size + Mtime (Very informative)
    xdg.configFile."yazi/init.lua".text = ''
      -- Compact mtime: HH:MM if modified today, otherwise the date
      -- (without year if it is the current year)
      function Linemode:smart_mtime()
        local mtime = math.floor(self._file.cha.mtime or 0)
        if mtime == 0 then
          return ""
        end
        local now = os.time()
        local fmt = "%d %b %y"
        if os.date("%Y-%m-%d", mtime) == os.date("%Y-%m-%d", now) then
          fmt = "%H:%M"
        elseif os.date("%Y", mtime) == os.date("%Y", now) then
          fmt = "%d %b"
        end
        return os.date(fmt, mtime)
      end

      function Linemode:size_mtime()
        local time = os.date("%Y-%m-%d %H:%M", math.floor(self._file.cha.mtime or 0))
        local size = self._file:size()
        local permissions = self._file.cha:perm()
        return ui.Line(string.format("%s | %s | %s", permissions or "---------", size and ya.readable_size(size) or "-", time))
      end
    '';

    # Fastfetch - System information
    programs.fastfetch = {
      enable = true;
    };
    
    # Eza - Better ls
    programs.eza = {
      enable = true;
      enableZshIntegration = true;
      
      extraOptions = [
        "--group-directories-first"
        "--header"
        "--icons"
      ];
    };
    
    # Ripgrep - Better grep
    programs.ripgrep = {
      enable = true;
      
      arguments = [
        "--max-columns=150"
        "--max-columns-preview"
        "--glob=!.git/*"
        "--glob=!node_modules/*"
        "--glob=!target/*"
        "--smart-case"
        "--hidden"
      ];
    };
    
    # Btop - Resource monitor (Matugen themed)
    programs.btop = {
      enable = true;
      settings = {
        color_theme = "noctalia";
        theme_background = false;
        presets = "cpu:1:default,proc:0:default cpu:0:default,proc:0:default";
      };
    };

    # Ranger file manager (moved here from neovim.nix; yazi is the primary one)
    home.shellAliases.rr = mkIf pkgs.stdenv.hostPlatform.isLinux "ranger";
    programs.ranger = mkIf pkgs.stdenv.hostPlatform.isLinux {
      enable = true;
      extraConfig = ''
        set preview_images true
        set preview_images_method kitty
        set draw_borders both
        set unicode_ellipsis true
      '';
      extraPackages = with pkgs; [
        poppler-utils # PDF previews
        ffmpegthumbnailer # Video previews
        imagemagick # Image manipulation for previews
        highlight # Syntax highlighting for code previews
        atool # Archive previews
        libcaca # ASCII art previews (fallback)
        w3m # Fallback image support
        font-awesome # Icons if supported
      ];
    };

    # Interactive Bash Shell
    programs.bash = {
      enable = true;
      enableCompletion = true;
      historyControl = [ "ignoredups" ];
    };

    home.packages = with pkgs; [
      bashInteractive
      shellcheck
      shfmt
    ];

    # Alacritty - Terminal Emulator (Matugen themed)
    programs.alacritty = {
      enable = true;
      settings = {
        import = [ "${config.xdg.configHome}/alacritty/themes/noctalia.toml" ];
        
        font = {
          normal = { family = "JetBrainsMono Nerd Font"; style = "Regular"; };
          bold = { family = "JetBrainsMono Nerd Font"; style = "Bold"; };
          italic = { family = "JetBrainsMono Nerd Font"; style = "Italic"; };
          size = 11;
        };
        
        window = {
          opacity = 0.95;
          padding = { x = 5; y = 5; };
          dynamic_padding = true;
        };
      };
    };
  };
}
