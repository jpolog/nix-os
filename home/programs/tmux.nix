{ config, pkgs, lib, ... }:

with lib;

let
  # Unified Tmux Sessionizer (ThePrimeagen + Active Sessions)
  tmux-sessionizer = pkgs.writeShellScriptBin "tmux-sessionizer" ''
    #!/usr/bin/env bash

    # 1. Gather all potential project paths
    projects=$( (
        find "$HOME/Projects" -mindepth 1 -maxdepth 3 -type d -not -path '*/.*' 2>/dev/null
        find "$HOME/Documents" -mindepth 1 -maxdepth 2 -type d -not -path '*/.*' 2>/dev/null
        echo "$HOME/.config/nixos"
        echo "$HOME"
    ) | grep -vE "/(node_modules|target|.git|dist|build|venv|.direnv|__pycache__)(/|$)" )

    # 2. Gather active sessions
    active_sessions=$(tmux list-sessions -F "#S" 2>/dev/null)

    # 3. Combine them for fzf
    # We add a visual indicator for active sessions
    all_targets=$( (
        while read -r s; do
            [ -n "$s" ] && echo "[ACTIVE] $s"
        done <<< "$active_sessions"
        echo "$projects"
    ) | sort -u )

    if [[ $# -eq 1 ]]; then
        selected=$1
    else
        selected=$(echo "$all_targets" | fzf --header="Select Project or Active Session")
    fi

    if [[ -z $selected ]]; then
        exit 0
    fi

    # Handle the [ACTIVE] prefix if present
    if [[ "$selected" =~ ^\[ACTIVE\]\  ]]; then
        selected_name=$(echo "$selected" | sed 's/^\[ACTIVE\] //')
        # For active sessions, we don't need a path, we just attach/switch
        if [[ -z $TMUX ]]; then
            tmux attach-session -t "$selected_name"
        else
            tmux switch-client -t "$selected_name"
        fi
        exit 0
    fi

    # Standard path-based logic
    selected_name=$(basename "$selected" | tr . _)
    tmux_running=$(pgrep tmux)

    if [[ -z $TMUX ]] && [[ -z $tmux_running ]]; then
        tmux new-session -s "$selected_name" -c "$selected"
        exit 0
    fi

    if ! tmux has-session -t="$selected_name" 2> /dev/null; then
        tmux new-session -ds "$selected_name" -c "$selected"
    fi

    if [[ -z $TMUX ]]; then
        tmux attach-session -t "$selected_name"
    else
        tmux switch-client -t "$selected_name"
    fi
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
        tmux-thumbs # Fast copy-paste like Vimium (prefix + space)
        better-mouse-mode # Smoother mouse scrolling
        fzf-tmux-url      # Open URLs from pane via fzf (prefix + u)
        copycat           # Advanced regex searches in copy mode
        open              # Open highlighted text in system default or editor (o or Ctrl-o)
        tmux-sessionx     # Ultimate visual session manager with previews (prefix + o)
        tmux-floax        # Floating scratchpad terminal (prefix + p)
        vim-tmux-navigator # Seamless Ctrl+h/j/k/l navigation between vim and tmux
        prefix-highlight  # Visual indicator when prefix is pressed
        {
          plugin = sidebar;
          extraConfig = "set -g @sidebar-tree-command 'tree -C'"; # Needs custom binding below to avoid tab conflict
        }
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
        bind-key -n C-v run "tmux set-buffer \"$(wl-paste)\"; tmux paste-buffer"
        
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
        bind -r H resize-pane -L 5
        bind -r J resize-pane -D 5
        bind -r K resize-pane -U 5
        bind -r L resize-pane -R 5
        
        # --- Advanced Window & Pane Management ---
        # Open current pane scrollback in Neovim (temporary buffer)
        bind-key e new-window -n "scrollback" 'tmux capture-pane -p -S - -t #{pane_id} > /tmp/tmux-scrollback-#{pane_id}.txt && nvim -c "set buftype=nofile" -c "normal G" /tmp/tmux-scrollback-#{pane_id}.txt && rm /tmp/tmux-scrollback-#{pane_id}.txt'
        
        bind c new-window -c "#{pane_current_path}"
        bind b break-pane
        bind j command-prompt -p "join pane from:" "join-pane -s '%%'"
        bind S set-window-option synchronize-panes \; display-message "Synchronize-panes #{?pane_synchronized,on,off}"
        bind > swap-pane -D
        bind < swap-pane -U
        
        # Shift arrow to switch windows
        bind -n S-Left  previous-window
        bind -n S-Right next-window
        
        # Alt arrow to swap windows
        bind -n M-Left swap-window -t -1\; select-window -t -1
        bind -n M-Right swap-window -t +1\; select-window -t +1

        # Popups for custom scripts
        bind-key -r f display-popup -E -w 70% -h 70% "tmux-sessionizer"
        bind-key -r K display-popup -E -w 50% -h 50% "tmux-killer"
        
        # Quick reload
        bind r source-file ~/.config/tmux/tmux.conf \; display "Reloaded tmux config!"
        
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
        set -g pane-active-border-style fg=#cba6f7
        
        # Message style
        set -g message-style bg=#1e1e2e,fg=#cba6f7,bold
        
        # Status Bar Design
        set -g status-bg default
        set -g status-style bg=default
        set -g status-justify left
        set -g status-left-length 90
        set -g status-right-length 90
        
        # Left status: Just the Session name
        set -g status-left "#[fg=#1e1e2e,bg=#cba6f7,bold]  #S #[bg=default] "
        
        # Right status: Just the Prefix Highlight indicator
        set -g status-right "#{prefix_highlight} "
        # Configure Sidebar keys (override defaults to avoid conflict with extrakto)
        set -g @sidebar-tree 'B'
        set -g @sidebar-tree-focus 'C-b'
        # Window status
        setw -g window-status-format "#[fg=#6c7086,bg=default] #I:#W "
        setw -g window-status-current-format "#[fg=#cba6f7,bold,bg=default]  #I:#W "

        # --- Palette sync with the Noctalia shell ---
        # Rendered by the "tmux" user template declared in home/hyprland/noctalia.nix
        # and re-sourced by its post_hook whenever the shell theme changes.
        # Sourced last so it wins over the Catppuccin fallback above; -q keeps
        # tmux quiet on hosts where Noctalia has not rendered it (yet).
        source-file -q ~/.config/tmux/themes/noctalia.conf
      '';
    };

    home.packages = [ 
      tmux-sessionizer 
      tmux-killer
      ts-tools
    ];
  };
}
