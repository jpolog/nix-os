{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
# macOS base for every Darwin host (currently only athena). Host-specific
# choices (casks, hostname) live in hosts/<name>/configuration.nix.
let
  user = config.system.primaryUser;
  home = config.users.users.${user}.home;
in {
  imports = [
    ./kanata.nix
    ./aerospace.nix
    ./window-manager.nix
    ./office.nix
    ./vpn.nix
    ./server-mode.nix
    ./containers.nix
  ];

  # ==========================================================================
  # Nix
  # ==========================================================================
  # Installed with the upstream nixos.org installer, so nix-darwin owns the
  # daemon and nix.conf (needed for nix.gc, nix.optimise, linux-builder and
  # buildMachines, none of which work with nix.enable = false).
  nix = {
    settings = {
      experimental-features = ["nix-command" "flakes"];
      trusted-users = ["root" "@admin"];
      substituters = [
        "https://cache.nixos.org"
        "https://nix-community.cachix.org"
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      ];
      # auto-optimise-store corrupts the store on APFS; nix.optimise below
      # deduplicates on a schedule instead.
      auto-optimise-store = false;
    };

    gc = {
      automatic = true;
      interval = {
        Weekday = 0;
        Hour = 3;
        Minute = 0;
      };
      options = "--delete-older-than 14d";
    };
    optimise.automatic = true;
  };

  nixpkgs.config.allowUnfree = true;

  # ==========================================================================
  # Homebrew: native GUI apps only, fully declarative
  # ==========================================================================
  nix-homebrew = {
    enable = true;
    inherit user;
    # Taps are pinned flake inputs, so cask versions only move with
    # `nix flake update` (see flake.nix).
    taps = {
      "homebrew/homebrew-core" = inputs.homebrew-core;
      "homebrew/homebrew-cask" = inputs.homebrew-cask;
    };
    mutableTaps = false;
    autoMigrate = true;
  };

  homebrew = {
    enable = true;
    taps = builtins.attrNames config.nix-homebrew.taps;
    onActivation = {
      # Anything not declared here is uninstalled, preferences and caches
      # included: the Mac never accumulates leftovers.
      cleanup = "zap";
      autoUpdate = false; # taps are pinned by flake.lock
      upgrade = true; # ...up to the pinned versions
    };
    global.autoUpdate = false;
  };

  # ==========================================================================
  # Shell, fonts, security
  # ==========================================================================
  programs.zsh.enable = true; # puts the Nix environment in /etc/zshrc

  fonts.packages = [pkgs.nerd-fonts.jetbrains-mono];

  security.pam.services.sudo_local = {
    touchIdAuth = true;
    reattach = true; # Touch ID also inside tmux
  };

  networking.applicationFirewall = {
    enable = true;
    enableStealthMode = true; # don't answer pings/probes on public networks
    allowSigned = true;
    allowSignedApp = true;
  };

  # ==========================================================================
  # macOS defaults
  # ==========================================================================
  system.defaults = {
    NSGlobalDomain = {
      AppleInterfaceStyle = "Dark";
      AppleShowAllExtensions = true;
      AppleShowAllFiles = true;

      # Keyboard: hold-to-repeat for vim, repeat timing like Hyprland on ares
      # (repeat_delay 600 ms, repeat_rate 40/s); units are 15 ms.
      ApplePressAndHoldEnabled = false;
      InitialKeyRepeat = 40;
      KeyRepeat = 2;

      # No "smart" rewriting of code, LaTeX or pasted commands
      NSAutomaticCapitalizationEnabled = false;
      NSAutomaticDashSubstitutionEnabled = false;
      NSAutomaticPeriodSubstitutionEnabled = false;
      NSAutomaticQuoteSubstitutionEnabled = false;
      NSAutomaticSpellingCorrectionEnabled = false;

      # Trackpad scroll like ares (natural_scroll = false)
      "com.apple.swipescrolldirection" = false;

      # Ctrl+Cmd+drag moves a window from anywhere (Hyprland Super+drag)
      NSWindowShouldDragOnGesture = true;

      NSDocumentSaveNewDocumentsToCloud = false; # save locally by default
      NSNavPanelExpandedStateForSaveMode = true;
      NSNavPanelExpandedStateForSaveMode2 = true;
    };

    dock = {
      autohide = true;
      autohide-delay = 0.0;
      autohide-time-modifier = 0.15;
      show-recents = false;
      mru-spaces = false; # never reorder workspaces behind your back
      expose-group-apps = true; # readable Mission Control with a tiling WM
      tilesize = 48;
    };

    finder = {
      AppleShowAllExtensions = true;
      AppleShowAllFiles = true;
      ShowPathbar = true;
      ShowStatusBar = true;
      FXPreferredViewStyle = "Nlsv"; # list view
      _FXSortFoldersFirst = true;
      FXDefaultSearchScope = "SCcf"; # search the current folder
      FXEnableExtensionChangeWarning = false;
      NewWindowTarget = "Home";
    };

    desktopservices = {
      DSDontWriteNetworkStores = true;
      DSDontWriteUSBStores = true;
    };

    screencapture = {
      location = "${home}/Pictures/Screenshots";
      type = "png";
      disable-shadow = true;
    };

    screensaver = {
      askForPassword = true;
      askForPasswordDelay = 0;
    };

    trackpad.Clicking = true; # tap to click
    loginwindow.GuestEnabled = false;

    CustomUserPreferences = {
      "com.apple.HIToolbox" = {
        # Globe key switches input source; Ctrl+Space stays free for
        # LazyVim and the kanata control layer.
        AppleFnUsageType = 1;
        AppleEnabledInputSources = [
          {
            InputSourceKind = "Keyboard Layout";
            "KeyboardLayout ID" = 0;
            "KeyboardLayout Name" = "U.S.";
          }
          {
            InputSourceKind = "Keyboard Layout";
            "KeyboardLayout ID" = 87;
            "KeyboardLayout Name" = "Spanish - ISO";
          }
        ];
      };
      # 60 = Ctrl+Space "previous input source": off, Ctrl+Space is LazyVim's.
      # 61 = "next input source", moved to Hyper+Space: kanata sends it for
      # Caps+Space and for Shift+Cmd alone (external keyboards have no
      # Globe key). parameters = [character, key code (49 = space),
      # modifier mask: Shift+Ctrl+Option+Cmd = 1966080]
      # This dict replaces the whole list, and once macOS reloads it a hotkey
      # missing here is gone, so the defaults that matter are spelled out:
      # 64 = Cmd+Space Spotlight (mask 1048576 = Cmd).
      "com.apple.symbolichotkeys".AppleSymbolicHotKeys = {
        "64" = {
          enabled = true;
          value = {
            parameters = [32 49 1048576];
            type = "standard";
          };
        };
        "60".enabled = false;
        "61" = {
          enabled = true;
          value = {
            parameters = [32 49 1966080];
            type = "standard";
          };
        };
      };
      # With a tiling WM Cmd+L is "focus right" and Cmd+=/-/0 resize the
      # window or pick workspace 10, so these menu items move to Ctrl, the
      # same keys as on ares: Ctrl+L = "Open Location…" (Safari address
      # bar), Ctrl+=/-/0 = zoom in/out/actual size. macOS matches the
      # menu title as shown, so each one is listed in Spanish and English.
      NSGlobalDomain = lib.mkIf (config.athena.windowManager != "none") {
        NSUserKeyEquivalents = {
          "Open Location…" = "^l";
          "Abrir ubicación…" = "^l";
          "Zoom In" = "^=";
          "Ampliar" = "^=";
          "Zoom Out" = "^-";
          "Reducir" = "^-";
          "Actual Size" = "^0";
          "Tamaño real" = "^0";
        };
      };

      "com.apple.AdLib".allowApplePersonalizedAdvertising = false;
      "com.apple.TimeMachine".DoNotOfferNewDisksForBackup = true;
    };
  };

  # Time Machine: skip what can be rebuilt or re-downloaded
  system.activationScripts.postActivation.text = ''
    tmutil addexclusion -p /nix 2>/dev/null || true
    for d in "${home}/.cache" "${home}/.local/share/nvim/lazy" "${home}/.local/share/containers"; do
      [ -e "$d" ] && tmutil addexclusion "$d" 2>/dev/null || true
    done
  '';
}
