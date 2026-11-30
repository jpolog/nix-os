{
  config,
  lib,
  pkgs,
  flakePath,
  ...
}:
# jpolo on athena. Same shell, editor, git and terminal tools as ares; GUI
# apps are native casks (hosts/athena/configuration.nix). Heavy or
# project-specific tooling (kubectl, terraform, cloud CLIs, compilers...)
# belongs in per-project dev-shells, not here.
let
  inherit ((import ../../home/users/lib.nix {inherit lib;})) mkUser;
in
  mkUser {
    username = "jpolo";
    fullName = "Javier Polo Gambin";
    email = "javier.polog@outlook.com";

    profiles = {
      cli.enable = true;
      development = {
        enable = true;
        web.enable = false; # Linux .desktop web apps
        editors.vscode.enable = false;
        ai.tools = {
          claude-code.enable = true;
          codex.enable = false;
          pi-coding-agent.enable = false;
          antigravity-cli.enable = false;
          github-copilot-cli.enable = false;
        };
      };
    };

    extraConfig = {
      imports = [
        ../../home/users/jpolo-ssh.nix
      ];

      home.homeDirectory = "/Users/jpolo";

      programs.ghostty.enable = true;
      # Ghostty's own colours; true switches back to Catppuccin Mocha
      programs.ghostty.catppuccin = false;
      programs.ai-tools.headroom.enable = false; # plain claude-code for now
      # `psync`: sync ~/Projects (+ Claude/omp conversations) with ares on demand
      programs.psync = {
        enable = true;
        remote = "ares";
      };

      # tmux in Catppuccin peach here (ares: the Noctalia palette), so the
      # two machines look different side by side or over SSH
      programs.tmux.accent = "#fab387";

      # tmux only on athena
      programs.zellij.enable = lib.mkForce false;
      programs.alacritty.enable = lib.mkForce false;

      programs.nh = {
        enable = true;
        flake = flakePath;
      };

      # ares' rebuild aliases, pointed at nix-darwin
      programs.zsh.shellAliases = {
        nos = lib.mkForce "nh darwin switch";
        nob = lib.mkForce "nh darwin build";
        not = lib.mkForce "nh darwin switch --dry";
      };

      home.packages = with pkgs; [
        # GNU userland: macOS ships BSD sed/grep/find/date/tar, which break
        # scripts written on ares in subtle ways
        coreutils
        gnused
        gnugrep
        findutils
        gawk
        gnutar

        # Files and disks
        dust
        gdu
        p7zip
        unzip
        zip
        rsync
        rclone

        # Monitoring (btop comes from terminal-tools)
        macmon # Apple Silicon CPU/GPU/power/temperature, no sudo
        procs
        gping
        mtr
        bandwhich

        # Network
        xh
        doggo
        nmap

        # Data
        jq
        yq-go
        fx
        jless
        miller
        dasel
        sqlite
        litecli

        # Dev utilities
        gh-dash
        gitleaks
        git-crypt
        pre-commit
        ast-grep
        yamllint
        tealdeer
        hyperfine
        parallel
        glow
        tokei
        hexyl
        samply # profiler (replaces perf/heaptrack/valgrind here)
        (writeShellScriptBin "nix-search" (builtins.readFile ../../scripts/dev/nix-search))

        # Containers: the runtime (podman or OrbStack) and `docker` come from
        # modules/darwin/containers.nix; these talk to it through DOCKER_HOST
        lazydocker
        dive

        # Research: LaTeX compiled locally (medium scheme + thesis staples)
        (texliveMedium.withPackages (ps: [ps.latexmk ps.biblatex ps.biber]))
        pandoc
        pdfpc # talks; config and `pdfpc-here` further down
        (writeShellScriptBin "pdfpc-here" ''exec ${pdfpc}/bin/pdfpc --windowed=both "$@"'')
      ];

      # SSH keys: the same ones as ares, from secrets/athena.yaml (sops,
      # readable only with ares' and athena's age keys; athena's lives in
      # ~/.config/sops/age/keys.txt and never leaves the Mac). sops-nix's
      # launchd agent decrypts them at login straight to ~/.ssh, 0600.
      sops = {
        age.keyFile = "/Users/jpolo/.config/sops/age/keys.txt";
        defaultSopsFile = ../../secrets/athena.yaml;
        secrets = {
          ssh_key.path = "/Users/jpolo/.ssh/id_ed25519";
          id_um.path = "/Users/jpolo/.ssh/id_um";
          cispa.path = "/Users/jpolo/.ssh/cispa";
          aws_prac2.path = "/Users/jpolo/.ssh/WebserverKey-PUBLIC-Prac2.pem";
          # Fixed Syncthing identity (device ID M7AFXG3-...), already known to
          # ares and apollo, so pairing needs no clicks
          syncthing_cert.path = "/Users/jpolo/.local/share/syncthing-identity/cert.pem";
          syncthing_key.path = "/Users/jpolo/.local/share/syncthing-identity/key.pem";
        };
      };
      # Passphrases (if any) remembered in the macOS Keychain
      programs.ssh.settings."*" = {
        IgnoreUnknown = "UseKeychain";
        UseKeychain = "yes";
      };

      # Obsidian vault, synced with ares (pair the devices once in the web UI)
      # Syncthing: the Obsidian vault (only phd/, see .stignore below),
      # tuned for battery. Peers are reached
      # only over Tailscale (fixed addresses), so the battery-hungry parts
      # are off: no LAN broadcasts, global discovery, relays or NAT punching.
      # The FSEvents watcher catches edits immediately; the full rescan is
      # just a safety net. Same folder id as on ares (the one shared with
      # apollo and the phone); apollo is the always-on peer.
      services.syncthing = {
        enable = true;
        cert = "/Users/jpolo/.local/share/syncthing-identity/cert.pem";
        key = "/Users/jpolo/.local/share/syncthing-identity/key.pem";
        overrideDevices = true;
        overrideFolders = true;
        settings = {
          devices = {
            ares = {
              id = "RBNDC2F-IPCB4E5-5CJPGRS-SKKLW7D-5F3INQC-VDWJERB-U7VKA4A-7IVWCA7";
              addresses = ["tcp://100.78.133.28:22000"]; # Tailscale
            };
            apollo = {
              id = "S6HEFTY-WFISY54-R4DWJH7-CB4RSEY-XPX447X-5W3VKPJ-5RF5XCH-J54N2AU";
              addresses = ["tcp://100.114.69.83:22000"]; # Tailscale
            };
          };
          folders."givhq-ogfmc" = {
            path = "~/Vault";
            label = "obsidian";
            devices = ["ares" "apollo"];
            fsWatcherEnabled = true;
            fsWatcherDelayS = 10;
            rescanIntervalS = 21600; # 6 h
          };
          options = {
            localAnnounceEnabled = false;
            globalAnnounceEnabled = false;
            relaysEnabled = false;
            natEnabled = false;
            urAccepted = -1; # no usage reporting
            crashReportingEnabled = false;
            setLowPriority = true;
            maxFolderConcurrency = 1;
            reconnectionIntervalS = 300; # peers asleep/away: retry every 5 min
            progressUpdateIntervalS = -1;
          };
        };
      };

      # Public halves next to the private keys (ssh-add, ssh -i, git signing)
      home.file = {
        ".ssh/id_ed25519.pub".text = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHvS30dU0wZ1lVSmUJquVK58gqrnGQ96H7Cek8XNh/8m\n";
        ".ssh/id_um.pub".text = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIP/GdKTGAdPwgCLUSBYQedEjb1a1Xgl3VlUKJdW6o5ax\n";
        ".ssh/cispa.pub".text = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII5hcW6ktLQVTJZZLgBTTUoBroSxxow16BP9J0m3ZleL\n";
      };

      # Only Vault/phd syncs to athena. It stays the same Syncthing folder as
      # on ares/apollo (a separate folder nested inside it would fight it);
      # athena just ignores everything else. Ignores are local, so the other
      # peers keep the whole vault. A directory match covers its contents,
      # and the first matching line wins.
      home.file."Vault/.stignore".text = ''
        (?d).DS_Store
        !/phd
        *
      '';

      # Homerow has three modes: click (labels only), search (labels + type
      # the element's text) and scroll. Caps+F = click hints (Tridactyl's f),
      # Caps+/ = search, Caps+G = scroll. kanata turns those into Hyper+F/
      # Hyper+S/Hyper+G (Ctrl+Opt+Shift+Cmd; Hyper+/ never reaches Homerow),
      # which nothing else binds; its own Caps->Hyper option stays off
      # (kanata owns Caps). Click mode's
      # default, Cmd+Shift+Space, is AeroSpace's float toggle.
      # Since Homerow 3 the shortcuts live in KeyboardShortcuts_<mode>
      # (macOS virtual key code; modifiers 6912 = Cmd+Shift+Opt+Ctrl).
      targets.darwin.defaults."com.superultra.Homerow" = let
        hyper = keyCode: builtins.toJSON {
          carbonKeyCode = keyCode;
          carbonModifiers = 6912;
          mouseButtonNumbers = [];
          modifierKeyCodes = [];
        };
      in {
        launch-at-login = true;
        show-menubar-icon = true;
        enable-hyper-key = false;
        KeyboardShortcuts_clickMode = hyper 3; # F
        KeyboardShortcuts_searchMode = hyper 1; # S (kanata: Caps+/)
        KeyboardShortcuts_scrollMode = hyper 5; # G
        is-scroll-shortcuts-enabled = true;
        scroll-keys = "hjkl";
        is-auto-click-enabled = true;
      };

      # Zathura for long documents (yazi: O on a PDF); same settings as ares'
      # research profile, SyncTeX to nvim/vimtex included. ~100 MiB (MuPDF).
      programs.zathura = {
        enable = true;
        options = {
          selection-clipboard = "clipboard";
          synctex = true;
          synctex-editor-command = "nvim --headless -c \"VimtexInverseSearch %{line} '%{input}'\"";
        };
      };

      # pdfpc, the talk presenter used on ares: presenter view (notes, timer,
      # next slide) on the main display, slides on the other. `pdfpc-here` =
      # both windowed, for rehearsing on one screen. `pdfpc -s` swaps the
      # screens if they come up the wrong way round.
      # Same stylesheet as ares: big timer and notes
      xdg.configFile."pdfpc/pdfpc.css".text = ''
        /* pdfpc custom CSS (shared with ares) */
        #timer, .timer, .bottomText {
            font-size: 60px;
            font-weight: bold;
        }
        .note, .notes, textview {
            font-size: 45px;
        }
      '';

      # Skim -> nvim inverse search (Cmd+Shift+click in the PDF)
      targets.darwin.defaults."net.sourceforge.skim-app.skim" = {
        SKTeXEditorPreset = "Custom";
        SKTeXEditorCommand = "/etc/profiles/per-user/jpolo/bin/nvim";
        SKTeXEditorArguments = ''--headless -c "VimtexInverseSearch %line '%file'"'';
        SKAutoReloadFileUpdate = true;
      };

      home.file."Pictures/Screenshots/.keep".text = "";

      # Focus follows the mouse (AeroSpace has only mouse-follows-focus).
      # AutoRaise focuses and raises the window under the pointer; with tiles
      # nothing overlaps, so raising is harmless. Holding Ctrl pauses it;
      # small jitters (mouseDelta) and Space switches are ignored. Needs
      # Accessibility for its binary (again after an update, like kanata).
      launchd.agents.autoraise = {
        enable = true;
        config = {
          ProgramArguments = [
            "${pkgs.autoraise}/bin/autoraise"
            "-delay" "1"
            "-pollMillis" "50"
            "-mouseDelta" "0.1"
            "-ignoreSpaceChanged" "true"
            "-disableKey" "control"
          ];
          RunAtLoad = true;
          KeepAlive = true;
          ProcessType = "Interactive";
        };
      };

      # The HP 27fw at home (HDMI), through BetterDisplay's free CLI, every
      # minute (does nothing when BetterDisplay isn't running or the HP isn't
      # plugged in):
      #   - main display while connected (menu bar, Dock, new windows)
      #   - 8-bit RGB full range: macOS picks YCbCr 4:4:4 limited, which
      #     looks washed out and flickers with horizontal lines. Set the
      #     monitor's own video level to full (0-255) to match.
      launchd.agents.hp-rgb-full = {
        enable = true;
        config = {
          ProgramArguments = [
            "${pkgs.writeShellScript "hp-display" ''
              bd=/Applications/BetterDisplay.app/Contents/MacOS/BetterDisplay
              hp=(-nameLike="HP 27fw")
              /usr/bin/pgrep -qx BetterDisplay || exit 0
              main=$("$bd" get "''${hp[@]}" -main 2>/dev/null)
              [ "$main" = off ] && "$bd" set "''${hp[@]}" -main=on
              mode=$("$bd" get "''${hp[@]}" -connectionMode 2>/dev/null)
              case "$mode" in
              *YCbCr* | *Limited*)
                "$bd" set "''${hp[@]}" -connectionMode=bpc:8+range:full+encoding:rgb
                ;;
              esac
            ''}"
          ];
          RunAtLoad = true;
          StartInterval = 60;
        };
      };

      # Projects live in ~/Projects on both machines (tmux sesh, `p`, psync).
      # A plain directory, not a .keep symlink into the store, so nothing
      # host-specific ends up in a synced tree.
      home.activation.projectsDir = lib.hm.dag.entryAfter ["writeBoundary"] ''
        run mkdir -p "$HOME/Projects"
      '';
    };
  }
