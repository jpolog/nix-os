{
  config,
  lib,
  ...
}:
# athena: MacBook Pro (Apple Silicon), work + PhD.
# nix-darwin + Home Manager. Shared macOS settings: modules/darwin.
# First-time install and one-time approvals: docs/Athena.md
{
  nixpkgs.hostPlatform = "aarch64-darwin";
  system.stateVersion = 6; # DO NOT CHANGE

  networking = {
    hostName = "athena";
    computerName = "athena";
    localHostName = "athena";
  };

  system.primaryUser = "jpolo";
  users.users.jpolo = {
    name = "jpolo";
    home = "/Users/jpolo";
  };

  home-manager.users.jpolo = import ./home.nix;

  # ==========================================================================
  # Tiling WM (modules/darwin/window-manager.nix): Hyprland keys on Cmd.
  # "none" = macOS's own window management for now; "aerospace" to switch.
  athena.windowManager = "none";

  # Keyboard: the ares KMonad layout, via kanata
  # ==========================================================================
  services.kanata = {
    enable = true;
    configFile = ../../modules/darwin/kanata.kbd;
  };

  # ==========================================================================
  # Native GUI apps (Homebrew casks; anything not listed gets removed)
  # ==========================================================================
  homebrew.casks = [
    # Terminal
    "ghostty"

    # Work
    "microsoft-word"
    "microsoft-excel"
    "microsoft-powerpoint"
    "microsoft-outlook"
    "microsoft-teams"
    "onedrive"
    "zoom"

    # Spanish e-government signature (works with Safari; the installer
    # adds its local root CA to the Keychain and asks for the password)
    "autofirma"

    # Research / PhD
    "zotero"
    "obsidian"
    "skim" # PDF viewer with SyncTeX for vimtex

    # Personal / utilities
    "bitwarden" # also the SSH agent (see home.nix)
    "plexamp"
    "jordanbaird-ice" # tidy the menu bar around the notch
    "homerow" # Vimium-style hints + hjkl scrolling in every app (warpd on ares)
  ];

  # App Store apps (needs being signed in to the App Store; `mas` cannot
  # buy paid apps, so get those once by hand and they stay installed)
  homebrew.masApps = {
    # Vim keys in Safari (hints with f, j/k scroll, o for tabs/history):
    # the maintained Safari equivalent of Tridactyl
    Vimlike = 1584519802;
  };

  system.defaults.dock.persistent-apps = [
    "/Applications/Ghostty.app"
    "/Applications/Safari.app"
    "/Applications/Microsoft Outlook.app"
    "/Applications/Microsoft Teams.app"
    "/Applications/Obsidian.app"
    "/Applications/Zotero.app"
  ];

  # ==========================================================================
  # Building Linux things (off until needed)
  # ==========================================================================
  # Local Linux VM builder (a few GB). Lets athena build x86_64/aarch64-linux
  # derivations such as the dev-shell container images.
  nix.linux-builder = {
    enable = false;
    ephemeral = true;
    maxJobs = 4;
    config.virtualisation = {
      darwin-builder.diskSize = 30 * 1024;
      cores = 4;
    };
  };

  # Offload Linux builds to ares over SSH instead. Needs root's SSH key on
  # athena authorised for jpolo@ares; steps in docs/Athena.md.
  nix.distributedBuilds = false;
  nix.buildMachines = lib.mkIf config.nix.distributedBuilds [
    {
      hostName = "ares";
      sshUser = "jpolo";
      protocol = "ssh-ng";
      systems = ["x86_64-linux"];
      maxJobs = 8;
      supportedFeatures = ["nixos-test" "benchmark" "big-parallel" "kvm"];
    }
  ];
}
