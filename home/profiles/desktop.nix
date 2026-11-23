{
  config,
  lib,
  pkgs,
  ...
}:

with lib;

{
  imports = [
    ../hyprland
    ../kde
    ../programs/walker.nix
    ../programs/swayosd.nix
    ../programs/xcompose.nix
    ../programs/warpd.nix
  ];

  options.home.profiles.desktop = {
    enable = mkEnableOption "desktop applications profile";

    environment = mkOption {
      type = types.enum [
        "hyprland"
        "kde"
      ];
      default = "hyprland";
      description = "Desktop environment to configure for the user";
    };

    configType = mkOption {
      type = types.enum [ "hyprlang" "lua" ];
      default = "lua";
      description = "Configuration language to use for Hyprland";
    };

    browsers = {
      firefox   = mkEnableOption "Firefox";
      chromium  = mkEnableOption "Chromium (open-source)";
      chrome    = mkEnableOption "Google Chrome (proprietary, Widevine/DRM)";
    };

    # Power-user tools: terminal emulators + CLI-adjacent GUI tools.
    # Disable for regular users to keep the app menu clean.
    powerUserTools = {
      enable = mkEnableOption "terminal emulators and power-user GUI tools (kitty, alacritty, yazi, neovim)" // { default = true; };
    };
  };

  config = mkIf config.home.profiles.desktop.enable (mkMerge [
    {
      # Follow HDMI/DisplayPort hotplug with the default audio sink, so plugging
      # in any monitor with speakers just works (see home/services/hdmi-audio.nix).
      services.hdmi-audio.enable = true;

      # Connecting a Bluetooth headset moves output *and* microphone onto it;
      # picking another device afterwards sticks until the next connect
      # (see home/services/bluetooth-audio.nix).
      services.bluetooth-audio.enable = true;

      # Applications provided by the Desktop Profile
      home.packages =
        with pkgs;
        # Browsers (firefox and chromium are managed via programs.firefox and programs.chromium)
        (optionals config.home.profiles.desktop.browsers.chrome [ google-chrome ])
        # Power-user terminal + file-manager tools (disabled for regular users)
        ++ (optionals config.home.profiles.desktop.powerUserTools.enable [
          kitty
          alacritty
          yazi
        ])
        ++ [
          # Identity
          bitwarden-desktop

          # Theming & Utils
          qt6Packages.qt6ct
          gtk3 # Provides gtk-launch

          # Android Quick Share (Google Nearby Share protocol, tray icon, works on KDE & Hyprland)
          rquickshare
        ]
        ++ (optionals (config.home.profiles.desktop.environment == "hyprland") [
          # Hyprland specific desktop tools
          kdePackages.dolphin
          kdePackages.breeze
          kdePackages.okular
          zathura
          imv
          wl-clipboard
          cliphist
          hyprpicker
          grim
          slurp
          grimblast
          swappy
          pwvucontrol
          swayosd
          qalculate-gtk
          walker

          #youtube ad-free
          freetube
        ]);
    }
    (mkIf config.home.profiles.desktop.browsers.firefox {
      programs.firefox = {
        enable = true;
        profiles.default = {
          id = 0;
          name = "default";
          isDefault = true;

          settings = {
            "browser.startup.homepage" = "about:home";
            "browser.search.defaultenginename" = "DuckDuckGo";
            "privacy.trackingprotection.enabled" = true;
            "dom.security.https_only_mode" = true;
          };
        };
      };
    })
    (mkIf config.home.profiles.desktop.browsers.chromium {
      programs.chromium = {
        enable = true;
      };
    })
    {
      # Power-User Directory Structure
      home.file = {
        # Projects hierarchy
        "Projects/Work/.keep".text = "";
        "Projects/Personal/.keep".text = "";
        "Projects/Master/.keep".text = "";
        # Projects/NixOS/.keep".text = "";
        "Projects/Playground/.keep".text = "";

        # Knowledge Base (Obsidian Vault)
        "Vault/.keep" = mkIf (
          config.home.profiles.power-user.enable && config.home.profiles.power-user.productivity.enable
        ) { text = ""; };

        # Media & Organization
        "Pictures/Wallpapers/.keep".text = "";
        "Pictures/Screenshots/.keep".text = "";
        "Downloads/Torrents/.keep".text = "";
      };

      # Desktop-specific session variables
      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "text/plain" = [ "nvim.desktop" ];
          "text/markdown" = [ "nvim.desktop" ];
          "text/html" = [ "firefox.desktop" ];
          "text/xml" = [ "nvim.desktop" ];
          "application/xml" = [ "nvim.desktop" ];
          "application/pdf" = [ "org.kde.okular.desktop" ];
          "application/x-shellscript" = [ "nvim.desktop" ];
          "application/json" = [ "nvim.desktop" ];
          "application/yaml" = [ "nvim.desktop" ];
          "application/toml" = [ "nvim.desktop" ];
          "text/x-python" = [ "nvim.desktop" ];
          "text/x-csrc" = [ "nvim.desktop" ];
          "text/x-c++src" = [ "nvim.desktop" ];
          "text/x-rust" = [ "nvim.desktop" ];
          "text/x-go" = [ "nvim.desktop" ];
          "text/x-javascript" = [ "nvim.desktop" ];
          "text/css" = [ "nvim.desktop" ];
          "image/png" = [ "imv.desktop" ];
          "image/jpeg" = [ "imv.desktop" ];
          "image/gif" = [ "imv.desktop" ];
          "image/webp" = [ "imv.desktop" ];
          "image/svg+xml" = [ "firefox.desktop" ];
          "video/mp4" = [ "mpv.desktop" ];
          "video/mkv" = [ "mpv.desktop" ];
          "video/webm" = [ "mpv.desktop" ];
          "audio/mpeg" = [ "mpv.desktop" ];
          "audio/flac" = [ "mpv.desktop" ];
          "audio/wav" = [ "mpv.desktop" ];
          "audio/ogg" = [ "mpv.desktop" ];
          "x-scheme-handler/http" = [ "firefox.desktop" ];
          "x-scheme-handler/https" = [ "firefox.desktop" ];
          "x-scheme-handler/mailto" = [ "firefox.desktop" ];
          "inode/directory" = [ "org.kde.dolphin.desktop" ];
          "application/zip" = [ "org.kde.ark.desktop" ];
          "application/x-tar" = [ "org.kde.ark.desktop" ];
          "application/x-7z-compressed" = [ "org.kde.ark.desktop" ];
          "application/x-rar" = [ "org.kde.ark.desktop" ];
        };
        associations.added = {
          "text/plain" = [ "nvim.desktop" ];
          "text/markdown" = [ "nvim.desktop" ];
          "text/html" = [ "firefox.desktop" ];
          "application/pdf" = [ "org.kde.okular.desktop" ];
          "image/png" = [ "imv.desktop" ];
          "image/jpeg" = [ "imv.desktop" ];
          "image/gif" = [ "imv.desktop" ];
          "video/mp4" = [ "mpv.desktop" ];
          "video/mkv" = [ "mpv.desktop" ];
          "inode/directory" = [ "org.kde.dolphin.desktop" ];
        };
      };

      # Configure Cursor Theme
      # Hyprland only: on KDE, Plasma manages cursor and Qt theming itself and
      # these would override the users' Plasma settings.
      home.pointerCursor = mkIf (config.home.profiles.desktop.environment == "hyprland") {
        enable = true;
        gtk.enable = true;
        x11.enable = true;
        package = pkgs.bibata-cursors;
        name = "Bibata-Modern-Classic";
        size = 20;
      };

      # Qt theming: qt6ct is the platform theme (hyprland.nix exports
      # QT_QPA_PLATFORMTHEME=qt6ct for the session), and its palette is the
      # colour scheme Noctalia's "qt" template renders. Noctalia's
      # "kcolorscheme" template additionally feeds ~/.config/kdeglobals, which
      # is what Dolphin's KDE-specific colour roles read.
      # See home/hyprland/noctalia.nix.
      qt = mkIf (config.home.profiles.desktop.environment == "hyprland") {
        enable = true;
        platformTheme.name = "qtct";
        style.name = "breeze";
      };

      # Configure Kitty (power users only; package + enable handled by programs/kitty.nix)
      programs.kitty = mkIf config.home.profiles.desktop.powerUserTools.enable {
        settings = {
          enable_audio_bell = false;
          confirm_os_window_close = 0;
        };
      };

      # Configure Neovim (power users only; neovim.nix also guards this)
      programs.neovim = mkIf config.home.profiles.desktop.powerUserTools.enable {
        enable = true;
        defaultEditor = true;
        viAlias = true;
        vimAlias = true;
      };

      # XDG Portal Configuration (resolve rework warning)
      xdg.portal = {
        enable = true;
        config.common.default = "*";
        extraPortals = [
          (
            if config.home.profiles.desktop.environment == "hyprland" then
              pkgs.xdg-desktop-portal-hyprland
            else
              pkgs.kdePackages.xdg-desktop-portal-kde
          )
          pkgs.xdg-desktop-portal-gtk
        ];
      };

      # Hyprland specific configurations
      # These modules (walker, swayosd, xcompose) are imported but we can
      # toggle their internal config or enable based on env if we want.
      # For now, we assume they are safe to have config files present even on KDE,
      # OR we can wrap them in their respective files.
    }
  ]);
}
