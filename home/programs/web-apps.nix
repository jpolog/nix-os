{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.programs.web-apps;
  browserPkg =
    if config.home.profiles.desktop.browsers.chrome then pkgs.google-chrome
    else if config.home.profiles.desktop.browsers.chromium then pkgs.chromium
    else if config.programs.firefox.enable then config.programs.firefox.package
    else pkgs.firefox;
  browserExec =
    if config.home.profiles.desktop.browsers.chrome then "${browserPkg}/bin/google-chrome-stable --app="
    else if config.home.profiles.desktop.browsers.chromium then "${browserPkg}/bin/chromium --app="
    else "${browserPkg}/bin/firefox --new-window";

  # --- Chrome-less "app windows" -------------------------------------------
  #
  # A plain `firefox --new-window` opens inside the everyday browser, tab strip
  # and all. These entries instead launch the dedicated `webapps` profile (see
  # home/programs/firefox.nix) whose userChrome drops the tab strip, so the site
  # gets a window that reads as an application while still running the full
  # extension set.
  #
  # MOZ_APP_REMOTINGNAME is what makes this addressable from the compositor: it
  # sets the Wayland app_id, so these windows come up as `firefox-webapp` rather
  # than `firefox` and can be matched by window rules and focus scripts. Firefox
  # ignores `--class` on Wayland, and it locks a profile to a single instance, so
  # every app window shares this one profile and this one app_id.
  appWindowClass = "firefox-webapp";

  # `--profile <path>` rather than `-P webapps`: it addresses the profile
  # directly, so the app profile never has to appear in profiles.ini and cannot
  # affect which profile a plain `firefox` launch opens.
  appWindowProfile = "${config.programs.firefox.configPath}/webapps";

  mkAppWindowLauncher = key: app:
    pkgs.writeShellScriptBin key ''
      export MOZ_APP_REMOTINGNAME=${appWindowClass}
      exec ${browserPkg}/bin/firefox \
        --profile ${escapeShellArg appWindowProfile} \
        --new-window ${escapeShellArg app.url} "$@"
    '';

  createWebApp = { name, genericName, url, icon, categories ? [ "Network" "WebBrowser" ] }: {
    name = name;
    genericName = genericName;
    exec = "${browserExec} ${url}";
    terminal = false;
    icon = icon;
    type = "Application";
    categories = categories;
    mimeType = [ "text/html" "text/xml" "application/xhtml+xml" ];
  };
in
{
  options.programs.web-apps = {
    enable = mkEnableOption "web applications generator";

    appWindows = mkOption {
      default = { };
      description = ''
        Sites to launch as chrome-less application windows instead of tabs in the
        everyday browser. Each attribute produces a command named after its key
        and a matching desktop entry. They all share the `webapps` Firefox
        profile, so they share its logins and its extensions, and they all carry
        the `${appWindowClass}` app_id.
      '';
      example = literalExpression ''
        {
          gemini = {
            name = "Gemini";
            url = "https://gemini.google.com/app";
          };
        }
      '';
      type = types.attrsOf (types.submodule ({ name, ... }: {
        options = {
          name = mkOption {
            type = types.str;
            default = name;
            description = "Display name shown in the launcher.";
          };
          genericName = mkOption {
            type = types.str;
            default = "Web Application";
            description = "Generic name for the desktop entry.";
          };
          url = mkOption {
            type = types.str;
            description = "URL the app window opens.";
          };
          icon = mkOption {
            type = types.str;
            default = "applications-internet";
            description = "Icon name or absolute path for the desktop entry.";
          };
          categories = mkOption {
            type = types.listOf types.str;
            default = [ "Network" ];
            description = "Desktop entry categories.";
          };
        };
      }));
    };

    apps = {
      # Communication & Mail
      gmail = mkEnableOption "Gmail";
      gcal = mkEnableOption "Google Calendar";
      outlook = mkEnableOption "Outlook Web";
      whatsapp = mkEnableOption "WhatsApp";
      telegram = mkEnableOption "Telegram Web";

      # Development & Documentation
      github = mkEnableOption "GitHub";
      gitlab = mkEnableOption "GitLab";
      overleaf = mkEnableOption "Overleaf";
      chatgpt = mkEnableOption "ChatGPT";
      claude = mkEnableOption "Claude AI";
      perplexity = mkEnableOption "Perplexity AI";

      # Creative & Design
      figma = mkEnableOption "Figma";
      canva = mkEnableOption "Canva";
      excalidraw = mkEnableOption "Excalidraw";

      # Office & Productivity
      notion = mkEnableOption "Notion";
      gdocs = mkEnableOption "Google Docs";
      gdrive = mkEnableOption "Google Drive";
      office365 = mkEnableOption "Microsoft 365";

      # Entertainment
      netflix = mkEnableOption "Netflix";
      youtube = mkEnableOption "YouTube";
      spotify = mkEnableOption "Spotify Web";
    };
  };

  config = mkIf cfg.enable {
    # Ensure the selected browser is available as the runner (avoid duplicate if managed by programs)
    home.packages =
      (optional (!config.programs.firefox.enable && !config.programs.chromium.enable) browserPkg)
      ++ mapAttrsToList mkAppWindowLauncher cfg.appWindows;

    xdg.desktopEntries = mapAttrs
      (key: app: {
        inherit (app) genericName icon categories;
        name = app.name;
        exec = "${key} %U";
        terminal = false;
        type = "Application";
        mimeType = [ "text/html" "text/xml" "application/xhtml+xml" ];
      })
      cfg.appWindows
    // {

      # === Communication ===
      gmail = mkIf cfg.apps.gmail (createWebApp {
        name = "Gmail";
        genericName = "Email Client";
        url = "https://mail.google.com";
        icon = "google-gmail";
        categories = [ "Office" "Network" "Email" ];
      });

      gcal = mkIf cfg.apps.gcal (createWebApp {
        name = "Google Calendar";
        genericName = "Calendar";
        url = "https://calendar.google.com";
        icon = "google-agenda";
        categories = [ "Office" "Calendar" ];
      });

      outlook = mkIf cfg.apps.outlook (createWebApp {
        name = "Outlook";
        genericName = "Email Client";
        url = "https://outlook.office.com/mail/";
        icon = "microsoft-outlook"; # Requires icon theme support
        categories = [ "Office" "Network" "Email" ];
      });

      whatsapp = mkIf cfg.apps.whatsapp (createWebApp {
        name = "WhatsApp";
        genericName = "Messaging Client";
        url = "https://web.whatsapp.com";
        icon = "whatsapp";
        categories = [ "Network" "InstantMessaging" ];
      });

      telegram = mkIf cfg.apps.telegram (createWebApp {
        name = "Telegram";
        genericName = "Messaging Client";
        url = "https://web.telegram.org";
        icon = "telegram";
        categories = [ "Network" "InstantMessaging" ];
      });

      # === Development ===
      github = mkIf cfg.apps.github (createWebApp {
        name = "GitHub";
        genericName = "Code Hosting";
        url = "https://github.com";
        icon = "github";
        categories = [ "Development" ];
      });

      gitlab = mkIf cfg.apps.gitlab (createWebApp {
        name = "GitLab";
        genericName = "DevOps Platform";
        url = "https://gitlab.com";
        icon = "gitlab";
        categories = [ "Development" ];
      });

      overleaf = mkIf cfg.apps.overleaf (createWebApp {
        name = "Overleaf";
        genericName = "LaTeX Editor";
        url = "https://www.overleaf.com/project";
        icon = "texstudio"; # Closest generic icon usually available
        categories = [ "Office" "Publishing" "Education" ];
      });

      chatgpt = mkIf cfg.apps.chatgpt (createWebApp {
        name = "ChatGPT";
        genericName = "AI Assistant";
        url = "https://chat.openai.com";
        icon = "openai";
        categories = [ "Utility" "ArtificialIntelligence" ];
      });

      claude = mkIf cfg.apps.claude (createWebApp {
        name = "Claude";
        genericName = "AI Assistant";
        url = "https://claude.ai";
        icon = "anthropic-claude"; # May need custom icon
        categories = [ "Utility" "ArtificialIntelligence" ];
      });

      perplexity = mkIf cfg.apps.perplexity (createWebApp {
        name = "Perplexity";
        genericName = "AI Search Engine";
        url = "https://www.perplexity.ai";
        icon = "perplexity"; # May need custom icon
        categories = [ "Utility" "ArtificialIntelligence" ];
      });

      # === Creative ===
      figma = mkIf cfg.apps.figma (createWebApp {
        name = "Figma";
        genericName = "Design Tool";
        url = "https://www.figma.com";
        icon = "figma";
        categories = [ "Graphics" "2DGraphics" "VectorGraphics" ];
      });

      canva = mkIf cfg.apps.canva (createWebApp {
        name = "Canva";
        genericName = "Design Tool";
        url = "https://www.canva.com";
        icon = "canva"; # Requires icon theme
        categories = [ "Graphics" "Publishing" ];
      });

      excalidraw = mkIf cfg.apps.excalidraw (createWebApp {
        name = "Excalidraw";
        genericName = "Whiteboard";
        url = "https://excalidraw.com";
        icon = "text-x-generic"; # Generic placeholder
        categories = [ "Graphics" ];
      });

      # === Productivity ===
      notion = mkIf cfg.apps.notion (createWebApp {
        name = "Notion";
        genericName = "Notes & Wiki";
        url = "https://www.notion.so";
        icon = "notion-app";
        categories = [ "Office" ];
      });

      gdocs = mkIf cfg.apps.gdocs (createWebApp {
        name = "Google Docs";
        genericName = "Word Processor";
        url = "https://docs.google.com";
        icon = "google-docs";
        categories = [ "Office" "WordProcessor" ];
      });

      gdrive = mkIf cfg.apps.gdrive (createWebApp {
        name = "Google Drive";
        genericName = "Cloud Storage";
        url = "https://drive.google.com";
        icon = "google-drive";
        categories = [ "Network" "FileTransfer" ];
      });

      office365 = mkIf cfg.apps.office365 (createWebApp {
        name = "Microsoft 365";
        genericName = "Office Suite";
        url = "https://www.office.com";
        icon = "microsoft-office";
        categories = [ "Office" ];
      });

      # === Entertainment ===
      youtube = mkIf cfg.apps.youtube (createWebApp {
        name = "YouTube";
        genericName = "Video Player";
        url = "https://www.youtube.com";
        icon = "youtube";
        categories = [ "AudioVideo" "Video" ];
      });

      netflix = mkIf cfg.apps.netflix (createWebApp {
        name = "Netflix";
        genericName = "Streaming Service";
        url = "https://www.netflix.com";
        icon = "netflix";
        categories = [ "AudioVideo" "Video" ];
      });

      spotify = mkIf cfg.apps.spotify (createWebApp {
        name = "Spotify";
        genericName = "Music Player";
        url = "https://open.spotify.com";
        icon = "spotify-client";
        categories = [ "AudioVideo" "Audio" ];
      });
    };
  };
}
