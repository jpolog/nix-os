{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

with lib;

let
  # Option to enable vim navigation per user
  enableVimNavigation = config.home.firefox.vimNavigation.enable;

  # True when programs.firefox.configPath points somewhere other than the
  # default ~/.mozilla/firefox, so Firefox needs a redirecting profiles.ini.
  firefoxProfileRelocated = !(elem config.programs.firefox.configPath [
    ".mozilla/firefox"
    "${config.home.homeDirectory}/.mozilla/firefox"
  ]);

  # Extensions for the app-window profile: a deliberate subset of the everyday
  # set. Refined GitHub, SponsorBlock and Zotero Connector target sites you would
  # never open as an app window, and Tree Style Tab manages a tab strip that this
  # profile hides.
  #
  # Keeping the list short is also practical: every extension opens an onboarding
  # tab the first time a profile starts, and with no tab strip those pages take
  # over the window instead of the site you asked for.
  #
  # Tridactyl is included on purpose despite that. It does grab keys, but its
  # insert mode hands them back inside text fields, so a chat prompt still works -
  # and `b` / `:tabnext` are the only way to reach a tab once something else has
  # claimed the window.
  appExtensions =
    with inputs.firefox-addons.packages.${pkgs.stdenv.hostPlatform.system};
    [
      ublock-origin
      bitwarden
      privacy-badger
      darkreader
    ]
    ++ optionals enableVimNavigation [ tridactyl ];

  # The everyday profile keeps the full set.
  sharedExtensions =
    with inputs.firefox-addons.packages.${pkgs.stdenv.hostPlatform.system};
    [
      # Privacy & Security
      ublock-origin
      bitwarden
      privacy-badger

      # Productivity
      # tree-style-tab deliberately not installed: it moves tabs into a sidebar,
      # and the native strip along the top is wanted instead.
      multi-account-containers

      # Quality of Life
      darkreader
      refined-github
      sponsorblock
    ]
    ++ optionals enableVimNavigation [
      # Vim Navigation (optional, off by default)
      tridactyl
    ]
    ++ optionals (config.home.profiles.research.enable && config.home.profiles.research.tools.enable) [
      zotero-connector
    ];
in
{
  options.home.firefox.vimNavigation = {
    enable = mkEnableOption "Tridactyl vim navigation for Firefox";
  };

  config = mkIf config.home.profiles.desktop.enable {
    programs.firefox = {
      enable = true;

      nativeMessagingHosts = optionals enableVimNavigation [ pkgs.tridactyl-native ];

      profiles.default = {
        id = 0;
        name = "default";
        isDefault = true;

        # Force extensions to stay enabled
        settings = {
          # Prevent Firefox from disabling extensions
          "extensions.autoDisableScopes" = 0;
          "extensions.update.autoUpdateDefault" = false;
          "extensions.update.enabled" = false;

          # Privacy & Security
          "privacy.donottrackheader.enabled" = true;
          "privacy.trackingprotection.enabled" = true;
          "browser.disableResetPrompt" = true;
          "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;

          # Performance
          "gfx.webrender.all" = true;
          "media.ffmpeg.vaapi.enabled" = true;

          # Vim mode (Tridactyl) compatibility
          "browser.tabs.closeWindowWithLastTab" = false;
        };

        # Power user extensions
        extensions.packages = sharedExtensions;

        # Force containers and search settings
        containersForce = true;
        search.force = true;
      };

      # Profile backing `programs.web-apps.appWindows`. Firefox locks a profile to
      # one running instance, so an app window cannot share the everyday profile -
      # it needs one of its own. Sign-ins here are separate (a one-time cost per
      # site), but the extension set is identical.
      #
      # Deliberately absent from the profiles.ini below, which stays a single-entry
      # file. Firefox 67+ wants to write an [Install<hash>] section into
      # profiles.ini to pin which profile an installation opens; that file is a
      # read-only store symlink here, so with two entries listed Firefox cannot
      # record the choice and profile selection stops being deterministic. The app
      # launcher passes `--profile <absolute path>` instead, which needs no
      # profiles.ini entry at all and leaves everyday Firefox exactly as it was.
      profiles.webapps = {
        id = 1;
        name = "webapps";
        isDefault = false;

        extensions.packages = appExtensions;

        settings = {
          "extensions.autoDisableScopes" = 0;
          "extensions.update.autoUpdateDefault" = false;
          "extensions.update.enabled" = false;

          # An app window has no tabs, so a link that wants a new tab should get a
          # new window instead of silently disappearing behind the current page.
          "browser.link.open_newwindow" = 2;
          "browser.tabs.closeWindowWithLastTab" = true;

          # No session restore prompts - an app window should just come up.
          "browser.sessionstore.resume_from_crash" = false;
          "browser.startup.homepage_override.mstone" = "ignore";
          "browser.aboutwelcome.enabled" = false;

          "gfx.webrender.all" = true;
          "media.ffmpeg.vaapi.enabled" = true;
        };

        # Drops the tab strip so the window reads as an application rather than a
        # browser. The nav bar stays: it is where extension buttons live, and
        # losing it would mean losing the Bitwarden popup. To go fully chrome-less,
        # uncomment the #nav-bar rule below.
        userChrome = ''
          #TabsToolbar { visibility: collapse !important; }
          /* #nav-bar { visibility: collapse !important; } */

          /* Slim the remaining toolbar down so it reads as a title bar. */
          #nav-bar {
            min-height: 30px !important;
            max-height: 30px !important;
          }
        '';
      };
    };

    xdg.configFile."tridactyl/tridactylrc" = mkIf enableVimNavigation {
      text = ''
        " Configure Neovim as editor
        " Using debug wrapper to troubleshoot
        set editorcmd "${config.home.homeDirectory}/.config/tridactyl/debug_editor.sh"

        " Use <C-i> to edit text fields
        bind --mode=insert <C-i> editor
      '';
    };

    # Debug script to capture why kitty/nvim might be failing
    xdg.configFile."tridactyl/debug_editor.sh" = mkIf enableVimNavigation {
      executable = true;
      text = ''
        #!/bin/sh
        LOGfile="/tmp/tridactyl_debug.log"
        exec >> "$LOGfile" 2>&1
        echo "=== Tridactyl Editor Debug Start $(date) ==="
        echo "Args: $@"
        
        FILE_PATH="$1"
        
        echo "Bypassing editor, writing directly to file..."
        echo "TEST_CONTENT_FROM_DEBUG_SCRIPT" > "$FILE_PATH"
        
        echo "--- File Content ---"
        cat "$FILE_PATH"
        echo "--------------------"
        
        echo "=== End ==="
      '';
    };

    # AutoFirma (Spanish gov e-signature), native build from autofirma-nix.
    # Replaces the Flathub build, which crashes with SAF_08 / ClassCastException
    # on modern Firefox profiles: key4.db holds a symmetric `as-logins-key`
    # (saved-password encryption) that upstream AutoFirma ≤1.9.x mistakes for a
    # certificate entry. autofirma-nix carries the upstream fix
    # (ctt-gob-es/clienteafirma#561, autofirma-nix#1237).
    # The integration sets the afirma:// protocol handler in this profile and
    # installs AutoFirma's local root CA for the browser↔app websocket.
    programs.autofirma = {
      enable = true;
      firefoxIntegration.profiles.default.enable = true;
    };

    # Firefox reads ~/.mozilla/firefox/profiles.ini by default, not the HM configPath.
    # We create an HM-managed profiles.ini there that redirects (via absolute path)
    # to the HM profile at configPath/default, so extensions and settings take effect.
    # Only needed when configPath is moved elsewhere (e.g. jpolo's XDG path); with
    # the default ".mozilla/firefox" HM already writes a correct profiles.ini there,
    # and adding ours would append a second [Profile0] pointing at a bogus path.
    home.activation.fixFirefoxProfilesIni = mkIf firefoxProfileRelocated (lib.hm.dag.entryBefore ["checkLinkTargets"] ''
      if [ -f "$HOME/.mozilla/firefox/profiles.ini" ] && [ ! -L "$HOME/.mozilla/firefox/profiles.ini" ]; then
        mv "$HOME/.mozilla/firefox/profiles.ini" "$HOME/.mozilla/firefox/profiles.ini.pre-hm"
      fi
    '');

    home.file.".mozilla/firefox/profiles.ini" = mkIf firefoxProfileRelocated {
      text = ''
        [General]
        StartWithLastProfile=1
        Version=2

        [Profile0]
        Default=1
        IsRelative=0
        Name=default
        Path=${config.programs.firefox.configPath}/default
      '';
    };

    # Activation script to ensure the native messaging hosts directory can be linked by Home Manager
    home.activation.fixTridactylNative = lib.hm.dag.entryBefore ["checkLinkTargets"] ''
      if [ -d "$HOME/.mozilla/native-messaging-hosts" ] && [ ! -L "$HOME/.mozilla/native-messaging-hosts" ]; then
        verboseEcho "Removing existing native-messaging-hosts directory to allow Home Manager to link it..."
        rm -rf "$HOME/.mozilla/native-messaging-hosts"
      fi
    '';
  };
}
