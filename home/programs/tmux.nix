{ config, pkgs, lib, flakePath ? /etc/nixos, ... }:

with lib;

let
  # System clipboard reader (Wayland on ares, native on macOS)
  pasteCmd = if pkgs.stdenv.hostPlatform.isDarwin then "pbpaste" else "wl-paste";
  copyCmd = if pkgs.stdenv.hostPlatform.isDarwin then "pbcopy" else "${pkgs.wl-clipboard}/bin/wl-copy";
  # Advanced Tmux Sessionizer (Powered by Sesh + FZF)
  # Discovers projects, zoxide directories, active tmux sessions, and persistent configured sessions
  tmux-sessionizer = pkgs.writeShellScriptBin "tmux-sessionizer" ''
    #!/usr/bin/env bash
    set -eo pipefail

    # Ensure stdin is attached to a terminal (e.g. when called from a ZLE widget)
    if [[ ! -t 0 ]]; then
      exec < /dev/tty 2>/dev/null || exec <&1
    fi

    if [[ $# -eq 1 ]]; then
      exec ${pkgs.sesh}/bin/sesh connect "$1"
    fi

    # Interactive session picker with preview and live source switching
    # Keybindings:
    #   ctrl-a: all sessions & directories (default)
    #   ctrl-t: active tmux sessions
    #   ctrl-g: configured / saved sessions (from ~/.config/sesh/sesh.toml)
    #   ctrl-x: zoxide recent directories
    #   ctrl-d: kill selected tmux session
    session=$(${pkgs.sesh}/bin/sesh list --icons | ${pkgs.fzf}/bin/fzf --height 65% --reverse --ansi \
      --border-label ' ⚡ Sesh / Tmux Sessionizer ' \
      --prompt '⚡ ' \
      --header ' ^a all │ ^t tmux │ ^g configs │ ^x zoxide │ ^d kill ' \
      --bind 'tab:down,btab:up' \
      --bind 'ctrl-a:change-prompt(⚡ )+reload(${pkgs.sesh}/bin/sesh list --icons)' \
      --bind 'ctrl-t:change-prompt(🪟 )+reload(${pkgs.sesh}/bin/sesh list -t --icons)' \
      --bind 'ctrl-g:change-prompt(⚙️ )+reload(${pkgs.sesh}/bin/sesh list -c --icons)' \
      --bind 'ctrl-x:change-prompt(📁 )+reload(${pkgs.sesh}/bin/sesh list -z --icons)' \
      --bind 'ctrl-d:execute(tmux kill-session -t {2..} 2>/dev/null)+change-prompt(⚡ )+reload(${pkgs.sesh}/bin/sesh list --icons)')

    [[ -z "$session" ]] && exit 0
    exec ${pkgs.sesh}/bin/sesh connect "$session"
  '';

  # Power user kill session tool
  tmux-killer = pkgs.writeShellScriptBin "tmux-killer" ''
    #!/usr/bin/env bash
    if [[ $# -eq 1 ]]; then
        session=$1
    else
        session=$(tmux list-sessions -F "#S" 2>/dev/null | fzf --header="Kill Tmux Session")
    fi

    if [[ -n "$session" ]]; then
        # Check if it's the current session
        current_session=$(tmux display-message -p '#S' 2>/dev/null)
        if [[ "$session" == "$current_session" ]]; then
            echo "You are currently in '$session'. Switch to another session first."
            exit 1
        fi
        
        tmux kill-session -t "$session"
        echo "Killed session: $session"
    fi
  '';

  ts-tools = pkgs.writeShellScriptBin "ts-tools" ''
    #!/usr/bin/env bash
    if ! tmux has-session -t="ai" 2>/dev/null; then
        tmux new-session -d -s "ai" -n "claude" -c "$HOME"
        tmux send-keys -t "ai:claude" "claude" C-m
        echo "Started AI session"
    fi
    if ! tmux has-session -t="system" 2>/dev/null; then
        tmux new-session -d -s "system" -n "monitor" -c "$HOME"
        tmux send-keys -t "system:monitor" "btop" C-m
        echo "Started System session"
    fi
  '';
in
{
  # Per-machine accent for the status bar, so a tmux on another host (over
  # SSH) is told apart at a glance. Hosts with Noctalia (ares) take the
  # shell palette instead.
  options.programs.tmux.accent = mkOption {
    type = types.str;
    default = "#cba6f7"; # Catppuccin Mocha mauve
    example = "#fab387";
    description = "Accent colour of the tmux status bar and active pane border.";
  };

  config = mkIf config.home.profiles.cli.enable {
    programs.tmux = {
      enable = true;
      terminal = "tmux-256color";
      historyLimit = 100000;
      keyMode = "vi";
      baseIndex = 1;
      mouse = true;
      
      plugins = with pkgs.tmuxPlugins; [
        resurrect
        continuum
        yank
        tmux-which-key # Provides a guide/menu
        extrakto   # Fuzzy extract text from pane via prefix + tab
        tmux-fzf   # Manage sessions/windows/panes via fzf (prefix + F)
        logging    # Save pane history to file via prefix + shift + P
        # Hints on everything copyable on screen (prefix + Space): type the
        # letters and it is in the system clipboard; an UPPERCASE hint also
        # pastes it into the pane
        {
          plugin = tmux-thumbs;
          extraConfig = ''
            set -g @thumbs-command 'echo -n {} | ${copyCmd} && tmux display-message "Copiado: {}"'
            set -g @thumbs-upcase-command 'echo -n {} | ${copyCmd} && tmux set-buffer -- {} && tmux paste-buffer'
          '';
        }
        # easymotion/flash for copy mode (prefix + g): type a character, then
        # the label shown over the place to jump to
        {
          plugin = jump;
          extraConfig = "set -g @jump-key 'g'";
        }
        fzf-tmux-url      # Open URLs from pane via fzf (prefix + u)
        open              # Open highlighted text in system default or editor (o or Ctrl-o)
        tmux-sessionx     # Ultimate visual session manager with previews (prefix + o)
        tmux-floax        # Floating scratchpad terminal (prefix + p)
        vim-tmux-navigator # Seamless Ctrl+h/j/k/l navigation between vim and tmux
        prefix-highlight  # Visual indicator when prefix is pressed
        {
          plugin = fuzzback;
          extraConfig = "set -g @fuzzback-bind '/'"; # Fuzzy search scrollback (prefix + /)
        }
      ];


      extraConfig = ''
        # --- Environment & Memory Fixes ---
        set -g update-environment "DISPLAY SSH_ASKPASS SSH_AUTH_SOCK SSH_AGENT_PID SSH_CONNECTION WINDOWID XAUTHORITY"
        set -g @resurrect-capture-pane-contents 'on'
        set -g @continuum-restore 'on'
        set -as terminal-features ",xterm-256color:RGB"
        
        # Enable undercurl support (useful for Neovim diagnostics)
        set -as terminal-overrides ',*:Smulx=\E[4::%p1%dm'
        set -as terminal-overrides ',*:Setulc=\E[58::2::%p1%{65536}%/%d::%p1%{256}%/%{255}%&%d::%p1%{255}%&%d%;m'
        
        # Enable focus events (useful for Neovim autoread)
        set-option -g focus-events on

        # Let nvim (snacks.image) draw images through tmux via the kitty graphics protocol
        set -gq allow-passthrough on

        # --- Window Management & Naming ---
        # Allow native automatic renaming (can be overridden manually via prefix + ,)
        set -g automatic-rename on
        set -g allow-rename on
        setw -g automatic-rename on
        setw -g allow-rename on
        
        # Disable terminal emulator title updates (can sometimes trigger renames)
        set -g set-titles off

        # --- Clipboard integration & Vim Copy Mode ---
        set -s set-clipboard on
        # Paste with the terminal (Ctrl+Shift+V / Cmd+V); C-v stays free for
        # Neovim's visual block. prefix+C-v pastes the system clipboard
        # (prefix+P belongs to the logging plugin).
        bind C-v run "tmux set-buffer \"$(${pasteCmd})\"; tmux paste-buffer"
        
        # Enter copy mode with Enter
        bind Enter copy-mode
        
        # Vim-style copy mode
        bind-key -T copy-mode-vi v send-keys -X begin-selection
        bind-key -T copy-mode-vi C-v send-keys -X rectangle-toggle
        bind-key -T copy-mode-vi y send-keys -X copy-selection-and-cancel
        bind-key -T copy-mode-vi H send-keys -X start-of-line
        bind-key -T copy-mode-vi L send-keys -X end-of-line

        # --- Prefix & Navigation ---
        unbind C-b
        set-option -g prefix C-a
        bind-key C-a send-prefix
        bind | split-window -h -c "#{pane_current_path}"
        bind - split-window -v -c "#{pane_current_path}"
        set -s escape-time 0
        
        # New Session creation
        bind C-c new-session
        
        # Fast mouse toggle
        bind m set -g mouse \; display "Mouse Mode: #{?mouse,ON,OFF}"
        
        # Vim-style pane navigation
        bind h select-pane -L
        bind j select-pane -D
        bind k select-pane -U
        bind l select-pane -R
        
        # Vim-style pane resizing
        bind -r M-h resize-pane -L 5
        bind -r M-j resize-pane -D 5
        bind -r M-k resize-pane -U 5
        bind -r M-l resize-pane -R 5
        
        # --- Advanced Window & Pane Management ---
        # Open current pane scrollback in Neovim (temporary buffer)
        bind-key e new-window -n "scrollback" 'tmux capture-pane -p -S - -t #{pane_id} > /tmp/tmux-scrollback-#{pane_id}.txt && nvim -c "set buftype=nofile" -c "normal G" /tmp/tmux-scrollback-#{pane_id}.txt && rm /tmp/tmux-scrollback-#{pane_id}.txt'
        
        bind c new-window -c "#{pane_current_path}"
        bind b break-pane
        bind J command-prompt -p "join pane from:" "join-pane -s '%%'"
        bind S set-window-option synchronize-panes \; display-message "Synchronize-panes #{?pane_synchronized,on,off}"
        bind > swap-pane -D
        bind < swap-pane -U
        
        # --- No-prefix keys: the keyboard's "hold d" layer sends these ---
        # (modules/keyboard/kanata-layout.nix). Alt+digit/,/./c/z/s are not
        # used by LazyVim, so nothing inside Neovim is shadowed.
        ${lib.concatMapStrings (n: "bind -n M-${toString n} select-window -t :=${toString n}\n        ") (lib.range 1 9)}bind -n M-, previous-window
        bind -n M-. next-window
        bind -n M-c new-window -c "#{pane_current_path}"
        bind -n M-z resize-pane -Z
        # Copy helpers without the prefix (kanata: hold d + f / g / x). Alt+
        # Shift, so zsh keeps Alt+F/Alt+X
        bind -n M-F run-shell -b ${pkgs.tmuxPlugins.tmux-thumbs}/share/tmux-plugins/tmux-thumbs/tmux-thumbs.sh
        bind -n M-G run-shell -b ${pkgs.tmuxPlugins.jump}/share/tmux-plugins/jump/scripts/tmux-jump.sh
        bind -n M-X run-shell "\"${pkgs.tmuxPlugins.extrakto}/share/tmux-plugins/extrakto/scripts/open.sh\" \"#{pane_id}\""
        bind -n M-s display-popup -E -w 70% -h 70% "tmux-sessionizer"

        # Shift arrow to switch windows
        bind -n S-Left  previous-window
        bind -n S-Right next-window
        
        # Alt arrow to swap windows
        bind -n M-Left swap-window -t -1\; select-window -t -1
        bind -n M-Right swap-window -t +1\; select-window -t +1

        # Popups for custom scripts
        bind-key -r f display-popup -E -w 70% -h 70% "tmux-sessionizer"
        bind-key X display-popup -E -w 50% -h 50% "tmux-killer"
        
        # Quick reload
        bind r source-file ~/.config/tmux/tmux.conf \; display "Reloaded tmux config!"

        # --- Nested tmux (this one wrapping another over SSH) ---
        # F12 (kanata: hold d + t, on any keyboard) switches this tmux off: no prefix and no
        # root bindings, so every key, Alt+N included, reaches the inner one.
        # The status bar turns grey with OFF; F12 again switches it back.
        bind -T root F12 \
          set prefix None \; \
          set key-table off \; \
          set status-style "fg=#6c7086,bg=default" \; \
          if -F '#{pane_in_mode}' 'send-keys -X cancel' \; \
          refresh-client -S
        bind -T off F12 \
          set -u prefix \; \
          set -u key-table \; \
          set -u status-style \; \
          refresh-client -S
        
        # --- Pane Renaming & Borders ---
        bind-key T command-prompt -p "Rename Pane: " -I "#{pane_title}" "select-pane -T '%%'"
        
        # --- UI & Styling (Pro Minimalist) ---
        # Colours below are the Catppuccin Mocha fallback; Noctalia overrides
        # them at the end of this file when its shell theme is applied.
        set -g base-index 1
        bind-key 0 select-window -t :=10  # Make prefix+0 select window 10
        setw -g pane-base-index 1
        set -g renumber-windows on
        set -g status-position top
        
        # QoL Settings
        set -g display-time 4000
        set -g status-interval 1
        setw -g monitor-activity on
        set -g visual-activity off
        
        # Pane borders (Mocha palette)
        set -g pane-border-style fg=#313244
        set -g pane-active-border-style fg=${config.programs.tmux.accent}
        
        # Message style
        set -g message-style bg=#1e1e2e,fg=${config.programs.tmux.accent},bold
        
        # Status Bar Design
        set -g status-bg default
        set -g status-style bg=default
        set -g status-justify left
        set -g status-left-length 90
        set -g status-right-length 90
        
        # Left status: Just the Session name
        set -g status-left "#[fg=#1e1e2e,bg=${config.programs.tmux.accent},bold]  #S #[bg=default] "
        
        # Right status: prefix indicator and the host, to tell machines apart
        set -g status-right "#{?#{==:#{client_key_table},off},#[fg=#1e1e2e#,bg=#6c7086#,bold] OFF #[default] ,}#{prefix_highlight} #[fg=${config.programs.tmux.accent},bold]#h "
        # Window status
        setw -g window-status-format "#[fg=#6c7086,bg=default] #I:#W "
        setw -g window-status-current-format "#[fg=${config.programs.tmux.accent},bold,bg=default]  #I:#W "

        # --- Palette sync with the Noctalia shell ---
        # Rendered by the "tmux" user template declared in home/hyprland/noctalia.nix
        # and re-sourced by its post_hook whenever the shell theme changes.
        # Sourced last so it wins over the Catppuccin fallback above; -q keeps
        # tmux quiet on hosts where Noctalia has not rendered it (yet).
        source-file -q ~/.config/tmux/themes/noctalia.conf
      '';
    };

    xdg.configFile."sesh/sesh.toml".text = ''
      [default_session]
      preview_command = "${pkgs.eza}/bin/eza --all --git --icons --color=always {} 2>/dev/null || ls -la {}"

      [[session]]
      name = "NixOS Config"
      path = "${toString flakePath}"
      startup_command = "nvim"

      [[session]]
      name = "AI Workspace"
      path = "~"
      startup_command = "codex"

      [[session]]
      name = "System Monitor"
      path = "~"
      startup_command = "btop"

      [[session]]
      name = "Projects"
      path = "~/Projects"

      [[session]]
      name = "Documents"
      path = "~/Documents"
    '';

    home.packages = [ 
      pkgs.sesh
      pkgs.tmuxp
      tmux-sessionizer 
      tmux-killer
      ts-tools
    ];
  };
}
