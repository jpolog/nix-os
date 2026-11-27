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

        # Containers (podman runs its Linux VM; see docs/Athena.md)
        podman
        docker-compose
        lazydocker
        dive

        # Research: LaTeX compiled locally (medium scheme + thesis staples)
        (texliveMedium.withPackages (ps: [ps.latexmk ps.biblatex ps.biber]))
        pandoc
      ];

      # SSH: keys in Bitwarden's agent (enable it once in Bitwarden >
      # Settings > SSH agent); passphrases of on-disk keys in the Keychain.
      programs.ssh.settings."*" = {
        identityAgent = "~/.bitwarden-ssh-agent.sock";
      };
      programs.ssh.extraConfig = ''
        IgnoreUnknown UseKeychain
        UseKeychain yes
      '';

      # Obsidian vault, synced with ares (pair the devices once in the web UI)
      services.syncthing = {
        enable = true;
        overrideDevices = false;
        overrideFolders = false;
        settings.folders."knowledge-base-vault" = {
          path = "~/Vault";
          label = "Knowledge Base";
          id = "knowledge-base-vault";
        };
      };

      # Skim -> nvim inverse search (Cmd+Shift+click in the PDF)
      targets.darwin.defaults."net.sourceforge.skim-app.skim" = {
        SKTeXEditorPreset = "Custom";
        SKTeXEditorCommand = "/etc/profiles/per-user/jpolo/bin/nvim";
        SKTeXEditorArguments = ''--headless -c "VimtexInverseSearch %line '%file'"'';
        SKAutoReloadFileUpdate = true;
      };

      home.file."Pictures/Screenshots/.keep".text = "";
    };
  }
