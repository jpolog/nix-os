# 1. Update arguments to accept osConfig (with a default of null for safety)
{
  pkgs,
  lib,
  osConfig ? null,
  ...
}:

let
  mkUser = (import ./lib.nix { inherit lib; }).mkUser;
in
mkUser {
  username = "jpolo";
  fullName = "Javier Polo Gambin";
  email = "javier.polog@outlook.com";

  profiles = {
    desktop = {
      enable = true;
    };

    cli.enable = true;
    development = {
      enable = true;
      editors.vscode.enable = false;
      ai.tools.claude-code.enable = true;
      ai.tools.codex.enable = true;
    };
    creative = {
      enable = true;
      video.enable = false;
    };

    power-user = {
      enable = true;
      productivity.enable = true;
      cli-utils.enable = true;
      torrenting.enable = true;
      upscayl.enable = true;
    };

    work = {
      enable = true;
      communication = {
        slack = true;
        teams = true;
        zoom = true;
      };
      vpn.enable = true;
    };

    research = {
      enable = true;
      latex.enable = true;
      tools.enable = true;
      diagrams.enable = true;
    };

    gaming = {
      enable = true;
      steam.enable = false; # provided by system programs.steam (ares)
      wine.enable = true; # wine + winetricks for non-steam Windows games
      utils.enable = true; # mangohud, gamescope, gamemode client
      lutris.enable = false;
      heroic.enable = false;
      emulation.enable = false;
    };

    personal = {
      enable = true;
      media = {
        enable = true;
        spotify = false;
        plexamp = true;
        plex = true;
        vlc = false;
        mpv = true;
      };
      office = {
        enable = true;
        onlyoffice = false;
        libreoffice = true;
        okular = true;
        koreader = true;
      };
      education = {
        enable = true;
        anki = true;
      };
      productivity = {
        enable = true;
        bitwarden = true;
        syncthing = true;
      };
      tools = {
        enable = true;
        image-editing = true;
        screenshot = true;
        video-tools = false;
      };
      communication = {
        enable = true;
        discord = true; # Enabled Discord as requested
      };
    };
  };

    extraConfig = { config, ... }: {

    imports = [

      ../shell

      ../services

    ];

    # Explicitly enable desktop profile and set environment

    programs.ai-tools.headroom.enable = true;

    # darktable 5.6.2 + dtw client for the apollo darktable-web server (token: `dtw login`)
    programs.darktable-web.enable = true;

    home.profiles.desktop.enable = true;

    home.profiles.desktop.environment = "hyprland";

    # warpd (modal mouse) disabled 02-11: not used; a stuck `--hint` instance
    # spun at ~99% CPU for hours. Re-enable by flipping this to true.
    programs.warpd.enable = false;

    home.profiles.desktop.browsers = {
      firefox = true;
      chromium = false;
    };

    home.firefox.vimNavigation.enable = true;

    home.file = {
      "Documents/important/.keep".text = "";
      "Documents/books/.keep".text = "";
      "Documents/scans/.keep".text = "";
      "Documents/work/.keep".text = "";
      # Profile photo — used by apps that read ~/.face (e.g. AccountsService fallback)
      ".face".source = ./assets/jpolo_profile.jpg;
      ".face.icon".source = ./assets/jpolo_profile.jpg;
    };

    programs.web-apps.apps.outlook = true;

    # Gemini as an application window rather than a tab (Super+G).
    programs.web-apps.appWindows.gemini = {
      name = "Gemini";
      genericName = "AI Assistant";
      url = "https://gemini.google.com/app";
      categories = [ "Network" "Utility" ];
    };

    programs.firefox = {
      configPath = "${config.xdg.configHome}/mozilla/firefox";
    };

    programs.ssh = {
      enable = true;
      enableDefaultConfig = false;
      settings = {
        "dgx-spark" = {
          hostname = "155.54.180.23";
          port = 25004;
          user = "javierpg";
          identityFile = "~/.ssh/id_um";
          identitiesOnly = true;
          forwardX11 = true;
          forwardAgent = true;
        };
        "um-machine" = {
          hostname = "155.54.180.23";
          port = 25002;
          user = "javierpg";
          identityFile = "~/.ssh/id_um";
          identitiesOnly = true;
        };
        "apollo" = {
          user = "jpolo";
        };
        "jureca" = {
          hostname = "jureca.fz-juelich.de";
          user = "pologambn1";
          identityFile = "~/.ssh/cispa";
        };
        "aws-public" = {
          hostname = "13.222.23.109";
          user = "ec2-user";
          identityFile = "~/.ssh/WebserverKey-PUBLIC-Prac2.pem";
        };
      };
    };
  };
}
