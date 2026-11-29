{
  config,
  pkgs,
  lib,
  ...
}:

with lib;

{
  config = mkIf config.home.profiles.cli.enable {
    programs.zsh = {
      enable = true;
      enableCompletion = true;
      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;

      # Set dotDir to XDG config directory (modern approach)
      dotDir = "${config.xdg.configHome}/zsh";

      history = {
        size = 100000;
        save = 100000;
        path = "${config.xdg.dataHome}/zsh/history";
        ignoreDups = true;
        ignoreSpace = true;
        extended = true;
        share = true;
        expireDuplicatesFirst = true;
      };

      completionInit = ''
        autoload -Uz compinit
        compinit -C

        zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|=*' 'l:|=* r:|=*'
        zstyle ':completion:*' menu select
        zstyle ':completion:*' list-colors "'${("s.:.") LS_COLORS}"
        zstyle ':completion:*:descriptions' format '%F{cyan}-- %d --%f'
        zstyle ':completion:*' use-cache yes
        zstyle ':completion:*' cache-path "$XDG_CACHE_HOME/zsh/zcompcache"
        zstyle ':completion:*' list-suffixes
        zstyle ':completion:*' expand prefix suffix
        zstyle ':completion:*:*:*:*:processes' command "ps -u $USER -o pid,user,comm -w -w"
        zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#) ([0-9a-z-]#)*=01;34=0=01'
        zstyle ':completion:*:(scp|rsync):*' tag-order 'hosts:-host:host hosts:-domain:domain hosts:-ipaddr:ip\ address *'
        zstyle ':completion:*:(scp|rsync):*' group-order users files all-files hosts-domain hosts-host hosts-ipaddr
        zstyle ':completion:*:manuals' separate-sections true
        zstyle ':completion:*:manuals.*' insert-sections true
      '';

      sessionVariables = {
        XDG_CONFIG_HOME = "$HOME/.config";
        XDG_DATA_HOME = "$HOME/.local/share";
        XDG_CACHE_HOME = "$HOME/.cache";
        EDITOR = "nvim";
        VISUAL = "nvim";
        SUDO_EDITOR = "nvim";
        PAGER = "less";
        LESS = "-R";
        PATH = "$HOME/.local/bin:$HOME/.cargo/bin:$PATH";
        DISABLE_AUTO_TITLE = "true";
      };

      shellAliases = {
        # Navigation
        ".." = "cd ..";
        "..." = "cd ../..";
        "...." = "cd ../../..";
        "....." = "cd ../../../..";

        # Modern CLI replacements
        ls = "eza --icons --group-directories-first";
        ll = "eza -lah --icons --group-directories-first --git";
        la = "eza -a --icons";
        lt = "eza --tree --icons --level=2";
        llt = "eza -lah --tree --icons --level=2";
        cat = "bat --style=auto";
        du = "dust";
        df = "duf";
        top = "btm";
        ps = "procs";

        # Git shortcuts
        g = "git";
        gs = "git status --short --branch";
        gst = "git status";
        ga = "git add";
        gaa = "git add --all";
        gap = "git add --patch";
        gc = "git commit";
        gcm = "git commit -m";
        gca = "git commit --amend";
        gcan = "git commit --amend --no-edit";
        gp = "git push";
        gpf = "git push --force-with-lease";
        gpl = "git pull";
        gf = "git fetch";
        gfa = "git fetch --all";
        gco = "git checkout";
        gcb = "git checkout -b";
        gb = "git branch";
        gba = "git branch --all";
        gd = "git diff";
        gds = "git diff --staged";
        glo = "git log --oneline";
        glg = "git log --graph --oneline --decorate --all";
        gll = "git log --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit";
        gstash = "git stash";
        gstashp = "git stash pop";
        gwip = "git add -A && git commit -m 'WIP'";
        gunwip = "git reset HEAD~1";

        # NixOS management
        nos = "sudo nixos-rebuild switch --flake .#ares";
        nob = "sudo nixos-rebuild boot --flake .#ares";
        not = "sudo nixos-rebuild test --flake .#ares";

        # Nix utilities
        nd = "nix develop";
        ns = "nix shell nixpkgs#";
        nb = "nix build";
        nf = "nix flake";
        nfu = "nix flake update";
        nfc = "nix flake check";
        nfm = "nix flake metadata";
        cleanup = "nh clean all";
        diff-gen = "nvd diff /run/current-system result";

        # Docker shortcuts
        d = "docker";
        dc = "docker-compose";
        dcu = "docker-compose up";
        dcud = "docker-compose up -d";
        dcd = "docker-compose down";
        dcl = "docker-compose logs -f";
        dps = "docker ps";
        dpsa = "docker ps -a";
        di = "docker images";
        drm = "docker rm";
        drmi = "docker rmi";
        dex = "docker exec -it";
        dlogs = "docker logs -f";

        # Kubernetes shortcuts
        k = "kubectl";
        kgp = "kubectl get pods";
        kgs = "kubectl get svc";
        kgd = "kubectl get deployments";
        kl = "kubectl logs -f";
        kex = "kubectl exec -it";
        kdesc = "kubectl describe";
        kapp = "kubectl apply -f";
        kdel = "kubectl delete";

        # System shortcuts
        vim = "nvim";
        vi = "nvim";
        v = "nvim";
        h = "history";
        hg = "history | grep";
        ports = "portctl list";
        listening = "ss -tlnp";
        myip = "curl -s ifconfig.me";
        weather = "curl wttr.in";

        # Port management
        pf = "portctl find";
        pk = "portctl kill";
        pc = "portctl check";
        prec = "portctl recommend";

        # Directory shortcuts
        cdnix = "cd ~/Projects/nix-omarchy/nix";
        cdconfig = "cd ~/.config";
        cdprojects = "cd ~/Projects";
        cddocs = "cd ~/Documents";
        cddl = "cd ~/Downloads";

        # Safety aliases
        cp = "cp -i";
        mv = "mv -i";

        # Quick edits
        ezshrc = "nvim ~/.zshrc";
        ehypr = "nvim ~/.config/hypr/hyprland.lua";
        ewaybar = "nvim ~/.config/waybar/config";

        # Custom scripts
        update = "update-system";
        clean = "cleanup-system";
        check = "check-system";
        backup = "quick-backup";
        monitor = "sysmon";
        scripts = "scriptctl list";
        cds = "count-dirs";
        ces = "count-elements";

        # Power User Essentials
        ts = "tmux-sessionizer";
        tsa = "ts-tools";
        tl = "tmux list-sessions";
        ta = "tmux-attach"; # New helper function
        tk = "tmux-killer"; # Session closer
        yz = "yazi";
        ra = "ranger";

        # --- Vega Remote Compute Commands ---
        vqueue = "ssh jpolo@vega.local 'pueue add \"$@\"'";
        vstatus = "ssh jpolo@vega.local 'pueue status'";
        vlog = "ssh jpolo@vega.local 'pueue log'";
        vclear = "cleanup-walker && rm -f ~/.local/state/vega_notifications && clear && fastfetch"; 

        # --- Vega Sync & Execution ---
        vsync = "rsync -avz --exclude '.git' --exclude 'node_modules' --exclude 'target' --exclude 'venv' --exclude '.direnv' ./ jpolo@vega.local:~/jobs/$(basename $PWD)/";
        vpull = "rsync -avz jpolo@vega.local:~/jobs/$(basename $PWD)/ ./ --exclude '.git' --exclude 'node_modules' --exclude 'target' --exclude 'venv' --exclude '.direnv'";
        vrun = "vsync && ssh jpolo@vega.local \"cd ~/jobs/$(basename \\$PWD) && pueue add '$@'\"";
        vport = "ssh -L \"$1:localhost:$1\" jpolo@vega.local -N";

        # --- DGX-Spark Remote Operations (Self-Contained Nix Environment) ---
        dgx = "ssh dgx-spark";
        dgx-push = "rsync -avz --delete --delete-excluded --exclude '.git' --exclude 'secrets' --exclude 'pi-agent-data' --exclude '.omp' --exclude '.claude' --exclude '.antigravitycli' --exclude 'certs' --exclude 'result*' /etc/nixos/ dgx-spark:~/.config/nixos/";
        dgx-setup = "ssh dgx-spark 'mkdir -p ~/bin && curl -fsSL https://github.com/DavHau/nix-portable/releases/latest/download/nix-portable-\$(uname -m) > ~/bin/nix-portable && chmod +x ~/bin/nix-portable && (grep -q nix-portable ~/.bashrc 2>/dev/null || echo \"alias myenv=\\\"NP_GIT=\\\\\$(which git 2>/dev/null) ~/bin/nix-portable nix develop --no-write-lock-file ~/.config/nixos#remote\\\"\" >> ~/.bashrc)'";
        dgx-env = "ssh -t dgx-spark 'NP_GIT=\$(which git 2>/dev/null) ~/bin/nix-portable nix develop --no-write-lock-file \$( [ -d ~/.config/nixos ] && echo ~/.config/nixos#remote || echo github:jpolog/nix-os#remote )'";

        # Development
        serve = "python -m http.server";
        py = "python";
        ipy = "ipython";

        # AI Tools
        aider = "env -u PYTHONPATH aider";
        claude-qwen = "ANTHROPIC_AUTH_TOKEN=ollama ANTHROPIC_BASE_URL=http://localhost:11434 claude --model qwen3-coder-next";
        perplexity = "gemini";

        # Convenience
        clr = "clear";
        q = "exit";
        c = "clear";
        f = "fe"; # Quick edit with fzf
        explain = "resolve"; # Alias for the resolver
      };

      initContent = ''
        # Resolve: Expands aliases and functions to their raw commands
        # Useful for copying commands to remote servers
        resolve() {
          local target="$1"
          if [ -z "$target" ]; then
            echo "Usage: resolve <alias_or_function>"
            return 1
          fi

          # 1. Try to find if it's an alias
          local alias_def=$(alias "$target" 2>/dev/null)
          if [ -n "$alias_def" ]; then
            local expanded=$(echo "$alias_def" | sed -E "s/^$target=['\"](.*)['\"]$/\1/")
            echo -e "\033[0;34mAlias:\033[0m $expanded"
            return 0
          fi

          # 2. Try to find if it's a function
          if declare -f "$target" >/dev/null; then
            echo -e "\033[0;32mFunction:\033[0m"
            declare -f "$target"
            return 0
          fi

          # 3. Fallback to 'whence' (zsh specific, very descriptive)
          whence -v "$target"
        }

        # Count elements in subdirectories (differentiating files/dirs)
        count-dirs() {
          for dir in */; do
            if [ -d "$dir" ]; then
              dir_name="''${dir%/}"
              local files=$(command find "$dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
              local dirs=$(command find "$dir" -maxdepth 1 -type d 2>/dev/null | wc -l)
              # find counts the dir itself, so subtract 1 for dirs
              dirs=$((dirs - 1))
              # Ensure we don't have -1 if find failed
              [ $dirs -lt 0 ] && dirs=0
              local total=$((files + dirs))
              local last_element=$(eza -1 "$dir" 2>/dev/null | tail -n 1)
              if [ "$total" -eq 0 ]; then
                last_element="[Empty]"
              fi
              echo "Dir: \033[1;34m$dir_name\033[0m | Elements: \033[1;32m$total\033[0m (Files: $files, Dirs: $dirs) | Last: $last_element"
            fi
          done
        }

        # Count elements in current directory (differentiating files/dirs)
        count-elements() {
          local files=$(command find . -maxdepth 1 -type f 2>/dev/null | wc -l)
          local dirs=$(command find . -maxdepth 1 -type d 2>/dev/null | wc -l)
          dirs=$((dirs - 1)) # Exclude .
          [ $dirs -lt 0 ] && dirs=0
          local total=$((files + dirs))
          echo "Current Dir | Elements: \033[1;32m$total\033[0m (Files: $files, Dirs: $dirs)"
        }

        # Tmux Attach Helper: fzf through active sessions
        tmux-attach() {
          local session
          if [ -z "$1" ]; then
            session=$(tmux list-sessions -F "#S" 2>/dev/null | fzf --header="Attach to Active Session" --exit-0)
            [ -z "$session" ] && return
            tmux attach-session -t "$session"
          else
            tmux attach-session -t "$1"
          fi
        }

        # Prevent automatic window renaming in tmux/terminal
        export DISABLE_AUTO_TITLE="true"

        if [ -f /run/secrets/gemini_api_key ]; then
          export GEMINI_API_KEY=$(cat /run/secrets/gemini_api_key)
        fi

        if [ -f "$HOME/.nvm/nvm.sh" ]; then
          nvm() {
            unfunction nvm
            source "$HOME/.nvm/nvm.sh"
            nvm "$@"
          }
        fi

        eval "$(zoxide init zsh)"

        mkcd() { mkdir -p "$1" && cd "$1"; }

        extract() {
          if [ -f "$1" ]; then
            case "$1" in
              *.tar.bz2) tar xjf "$1" ;;
              *.tar.gz) tar xzf "$1" ;;
              *.bz2) bunzip2 "$1" ;;
              *.rar) unrar e "$1" ;;
              *.gz) gunzip "$1" ;;
              *.tar) tar xf "$1" ;;
              *.tbz2) tar xjf "$1" ;;
              *.tgz) tar xzf "$1" ;;
              *.zip) unzip "$1" ;;
              *.Z) uncompress "$1" ;;
              *.7z) 7z x "$1" ;;
              *) echo "'$1' cannot be extracted via extract()" ;;
            esac
          else
            echo "'$1' is not a valid file"
          fi
        }

        fe() {
          local file
          file=$(fd --type f --hidden --follow --exclude .git | fzf --preview 'bat --color=always --line-range :500 {}')
          [ -n "$file" ] && $EDITOR "$file"
        }

        fcd() {
          local dir
          dir=$(fd --type d --hidden --follow --exclude .git | fzf --preview 'eza --tree --color=always {} | head -200')
          [ -n "$dir" ] && cd "$dir"
        }

        fgl() {
          git log --graph --color=always --format="%C(auto)%h%d %s %C(black)%C(bold)%cr" "$@" | \
          fzf --ansi --no-sort --reverse --tiebreak=index \
              --preview 'echo {} | grep -o "[a-f0-9]\{7\}" | head -1 | xargs -I % git show --color=always %' \
              --bind "enter:execute:echo {} | grep -o '[a-f0-9]\{7\}' | head -1 | xargs -I % git show %"
        }

        fkill() {
          local pid
          pid=$(ps -ef | sed 1d | fzf -m | awk '{print $2}')
          [ -n "$pid" ] && kill -''${1:-9} $pid
        }

        dsh() {
          local cid
          cid=$(docker ps | sed 1d | fzf -1 -q "$1" | awk '{print $1}')
          [ -n "$cid" ] && docker exec -it "$cid" /bin/bash
        }

        note() {
          local note_file="$HOME/Documents/notes/$(date +%Y-%m-%d).md"
          mkdir -p "$(dirname "$note_file")"
          if [ $# -eq 0 ]; then
            $EDITOR "$note_file"
          else
            echo "$(date +%Y-%m-%d\ %H:%M:%S) - $*" >> "$note_file"
          fi
        }

        gwt-add() {
          git worktree add "../$(basename $(pwd))-$1" "$1"
        }

        # SSH compatibility for Kitty (enables remote clipboard & images)
        if [[ "$TERM" == "xterm-kitty" ]]; then
          alias ssh='kitten ssh'
        fi

        bindkey -v
        export KEYTIMEOUT=1

        function zle-keymap-select {
          if [[ ''${KEYMAP} == vicmd ]] || [[ $1 = 'block' ]]; then
            echo -ne '\e[1 q'
          elif [[ ''${KEYMAP} == main ]] || [[ ''${KEYMAP} == viins ]] || [[ -z ''${KEYMAP} ]] || [[ $1 = 'beam' ]]; then

            echo -ne '\e[5 q'
          fi
        }
        zle -N zle-keymap-select

        echo -ne '\e[5 q'

        # Tmux Sessionizer (Sesh) Binding (Ctrl+F)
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

        # Fuzzy directory chooser (inserts path into command line)
        fzf-dir-widget() {
          local dir=$(fd --type d --hidden | fzf --scheme=path --height 40% --layout=reverse --border --inline-info --preview 'eza --tree --color=always {} | head -200')
          if [ -n "$dir" ]; then
            LBUFFER="''${LBUFFER}''${dir}"
          fi
          zle reset-prompt
        }
        zle -N fzf-dir-widget
        # Ctrl+G picks a directory; Ctrl+T stays fzf's file picker

        # Alt+T (sent by kmonad: hold k + t): file search over all of $HOME
        fzf-home-file-widget() {
          local file=$(fd --type f --hidden --base-directory "$HOME" | fzf --scheme=path --height 40% --layout=reverse --border --inline-info --preview "bat --color=always --line-range :500 $HOME/{}")
          if [ -n "$file" ]; then
            LBUFFER="''${LBUFFER}''${(q)HOME}/''${(q)file}"
          fi
          zle reset-prompt
        }
        zle -N fzf-home-file-widget
        bindkey '^[t' fzf-home-file-widget
        bindkey '^g' fzf-dir-widget

        bindkey '^R' history-incremental-search-backward
        bindkey '^S' history-incremental-search-forward
        bindkey '^P' up-line-or-search
        bindkey '^N' down-line-or-search
        bindkey '^[[A' history-substring-search-up
        bindkey '^[[B' history-substring-search-down
        bindkey '^[[H' beginning-of-line
        bindkey '^[[F' end-of-line
        bindkey '^[[3~' delete-char
        bindkey '^[[1;5C' forward-word
        bindkey '^[[1;5D' backward-word

        if command -v fastfetch >/dev/null 2>&1; then
          fastfetch --config none --structure Title:Separator:OS:Host:Kernel:Uptime:Packages:Shell:Terminal
        elif command -v fastfetch >/dev/null 2>&1; then
          fastfetch --config none
        fi

        # Clear Walker launcher cache (removes entries for uninstalled apps)
        cleanup-walker() {
          echo -e "\033[0;34m🧹 Clearing Walker/Elephant cache...\033[0m"
          systemctl --user stop walker.service elephant.service 2>/dev/null || true
          rm -rf "$HOME/.cache/walker" "$HOME/.cache/elephant"
          systemctl --user start elephant.service walker.service 2>/dev/null || true
          echo -e "\033[0;32m✅ Walker cache cleared!\033[0m"
        }

        # --- Vega Remote Notifications System ---
        NOTIF_FILE="$HOME/.local/state/vega_notifications"
        if [ -f "$NOTIF_FILE" ]; then
          echo -e "\n\033[1;33m󰗠 Incoming Notifications from Vega:\033[0m"
          cat "$NOTIF_FILE"
          echo -e "\033[0;90m(Run 'vclear' to dismiss all notifications)\033[0m\n"
        fi

        # Remote notification receiver (called via SSH from Vega)
        # Usage: vega-notify "Message"
        vega-notify() {
          local msg="$1"
          local status="$2"
          mkdir -p "$(dirname "$NOTIF_FILE")"
          echo -e " [$(date +%H:%M)] \033[0;32m$status\033[0m: $msg" >> "$NOTIF_FILE"
          
          # Trigger desktop notification (Hyprland/KDE)
          # We search for the current DBUS session to make notify-send work over SSH
          local dbus_pid=$(pgrep -u $USER -n hyprland || pgrep -u $USER -n plasmashell)
          if [ -n "$dbus_pid" ]; then
            export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus"
            notify-send -u normal -a "Vega Node" "Job Finished" "$msg ($status)"
          fi
        }

        if [ -n "''${IN_NIX_SHELL:-}" ]; then
          echo "🐚 In nix-shell"
        fi

        # Auto-start Hyprland on TTY1 with bootloop protection and hyprlock login screen
        if [ -z "$WAYLAND_DISPLAY" ] && [ "$XDG_VTNR" = 1 ]; then
          if command -v Hyprland >/dev/null 2>&1; then
            # Launch hyprlock as login screen before Hyprland
            if command -v hyprlock >/dev/null 2>&1; then
              hyprlock &
              local hyprlock_pid=$!
              # Wait for successful unlock (hyprlock exits after unlock)
              wait $hyprlock_pid 2>/dev/null || true
            fi
            
            # Small delay to ensure graphics drivers are loaded
            sleep 1
            
            # Start Hyprland and track execution duration
            local start_time
            start_time=$(date +%s)
            Hyprland -c ~/.config/hypr/hyprland.lua
            local end_time
            end_time=$(date +%s)
            
            # If Hyprland ran for less than 5 seconds, it likely crashed
            if [ $((end_time - start_time)) -lt 5 ]; then
              echo -e "\n\033[1;31m⚠️ Hyprland crashed or exited too quickly!\033[0m"
              echo "Staying in TTY1 shell for debugging. Check ~/.hyprland.log if available."
            else
              logout
            fi
          else
            echo "Hyprland command not found. Staying in interactive shell."
          fi
        fi
      '';

      oh-my-zsh = {
        enable = true;
        plugins = [
          "git"
          "sudo"
        ]
        # macOS: `docker` is the podman shim, which reports podman's version;
        # the plugin then copies a read-only completion file into its cache
        # and fails to overwrite it on every new shell
        ++ optional (!pkgs.stdenv.hostPlatform.isDarwin) "docker"
        ++ [
          "docker-compose"
          "kubectl"
          "terraform"
          "rust"
          "golang"
          "python"
          "node"
          "npm"
          "systemd"
          "ssh-agent"
          "gpg-agent"
          "colored-man-pages"
          "command-not-found"
          "history-substring-search"
        ];
      };
    };
  };
}
