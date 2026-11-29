{
  config,
  lib,
  pkgs,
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
  # VPNs (modules/darwin/vpn.nix): UMU as a native IKEv2 profile, Citadel
  # via `citadel-vpn` (openconnect; Cisco's own client is not on Homebrew)
  athena.vpn.umu.username = "javier.polog@um.es"; # same account as ares

    # Tiling WM (modules/darwin/window-manager.nix): Hyprland keys on Cmd.
  # "none" = macOS's own window management only.
  athena.windowManager = "aerospace";

  # `server-mode on|off|status`: stay awake (lid closed too) for overnight
  # agents watched over SSH; see modules/darwin/server-mode.nix
  athena.serverMode.enable = true;

  # Keyboard: the ares KMonad layout, via kanata
  # ==========================================================================
  services.kanata = {
    enable = true;
    configFile = pkgs.writeText "kanata.kbd" (import ../../modules/keyboard/kanata-layout.nix {
      swapAltWin = false; # Cmd already sits next to the space bar
      lFullscreen = true; # l+f = AeroSpace fullscreen, Cmd+F stays Find
      # Next input source (US <-> Spanish) is Hyper+Space (modules/darwin):
      # Caps+Space, or Shift+Cmd alone as on ares. No Globe key needed.
      capsSpace = "C-A-M-S-spc";
      shiftCmdLang = true;
      macMediaKeys = true; # top row = brightness/volume/media again; fn = F1-F12
      defcfg = "";
    });
  };

  # ==========================================================================
  # Native GUI apps (Homebrew casks; anything not listed gets removed)
  # ==========================================================================
  # `tailscale` on PATH (file cp, ping, status...): the CLI ships inside the
  # app bundle; calling it keeps one Tailscale version instead of pairing
  # the app with nixpkgs' CLI
  environment.systemPackages = [
    (pkgs.writeShellScriptBin "tailscale" ''
      exec /Applications/Tailscale.app/Contents/MacOS/Tailscale "$@"
    '')
    # `radio`: internet radio in the terminal (mpv, no window, no web page).
    #   radio            pick a saved station with fzf
    #   radio NAME|URL   play a saved station or any stream
    #   radio -l         list the saved stations
    # mpv keeps the last ~90 min (128 kbps AAC ~ 60 MB/h), so a live stream
    # can be paused and rewound; it shows in Now Playing and takes the media
    # keys. Keys: Space pause, Left/Right 5 s, Down/Up 1 min, q quit.
    # Stations: name<TAB>URL below (radio-browser.info has the URLs).
    (pkgs.writeShellApplication {
      name = "radio";
      runtimeInputs = [pkgs.mpv pkgs.fzf pkgs.gawk];
      text = ''
        stations=$(cat <<'EOF'
        Onda Cero	https://mdstrm.com/audio/5fada54116646e098d97e6a5/icecast.audio
        EOF
        )
        stations=$(printf '%b\n' "$stations" | sed 's/^ *//')
        play() { # name url
          exec mpv --no-video --macos-app-activation-policy=accessory \
            --cache=yes --demuxer-max-back-bytes=90MiB --demuxer-max-bytes=16MiB \
            --force-seekable=yes --msg-level=ffmpeg=error \
            --title="$1" --force-media-title="$1" "$2"
        }
        case "''${1:-}" in
          -l | --list) printf '%s\n' "$stations" | cut -f1 ;;
          http://* | https://*) play "$1" "$1" ;;
          "")
            name=$(printf '%s\n' "$stations" | cut -f1 | fzf --reverse --height 40% --prompt 'radio> ') || exit 0
            play "$name" "$(printf '%s\n' "$stations" | awk -F'\t' -v n="$name" '$1 == n {print $2}')" ;;
          *)
            url=$(printf '%s\n' "$stations" | awk -F'\t' -v n="$*" 'tolower($1) == tolower(n) {print $2}')
            [ -n "$url" ] || { echo "radio: no hay ninguna emisora \"$*\" (radio -l)" >&2; exit 1; }
            play "$*" "$url" ;;
        esac
      '';
    })
    (pkgs.writeShellScriptBin "ondacero" ''exec radio "Onda Cero"'')
  ];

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
    "plexamp" # music from apollo
    "plex" # films and series from apollo (client, not the server)
    "tailscale-app" # joins the tailnet as "athena" (computerName above)
    "jordanbaird-ice" # tidy the menu bar around the notch
    "homerow" # Vimium-style hints + hjkl scrolling in every app (warpd on ares)
    # External displays: force RGB full range over HDMI (the HP 27fw at
    # home flickers with macOS' default), DDC brightness/volume, HiDPI
    "betterdisplay"
  ];

  # App Store apps: `mas` only installs apps the Apple ID has already
  # "obtained" once in the App Store app (free ones too), so get them by
  # hand first, then list them here as Name = <id>.
  homebrew.masApps = {};

  # Account picture (login window, menu bar, Settings): the same photo as
  # ares (home/users/assets). macOS keeps it in the user record as
  # JPEGPhoto; dsimport is the supported way to write it. Only re-imported
  # when the photo changes.
  system.activationScripts.postActivation.text = lib.mkAfter (let
    photo = ../../home/users/assets/jpolo_profile.jpg;
    user = config.system.primaryUser;
  in ''
    marker=/var/db/.account-picture-${user}
    if [ "$(cat "$marker" 2>/dev/null)" != "${photo}" ]; then
      echo >&2 "setting the account picture for ${user}..."
      tmp=$(mktemp -d)
      # Square crop, 512 px: what the login window expects
      /usr/bin/sips --cropToHeightWidth 3024 3024 "${photo}" --out "$tmp/crop.jpg" >/dev/null
      /usr/bin/sips -Z 512 -s format jpeg "$tmp/crop.jpg" --out "$tmp/pic.jpg" >/dev/null
      printf '%s\n%s\n' \
        '0x0A 0x5C 0x3A 0x2C dsRecTypeStandard:Users 2 dsAttrTypeStandard:RecordName externalbinary:dsAttrTypeStandard:JPEGPhoto' \
        "${user}:$tmp/pic.jpg" > "$tmp/import"
      /usr/bin/dscl . -delete /Users/${user} JPEGPhoto 2>/dev/null || true
      /usr/bin/dscl . -delete /Users/${user} Picture 2>/dev/null || true
      if /usr/bin/dsimport "$tmp/import" /Local/Default M; then
        echo "${photo}" > "$marker"
      fi
      rm -rf "$tmp"
    fi

    # AutoFirma's cask only stages its .pkg; run the installer once
    if [ ! -d /Applications/AutoFirma.app ]; then
      for pkg in /opt/homebrew/Caskroom/autofirma/*/AutoFirma*.pkg; do
        [ -f "$pkg" ] && /usr/sbin/installer -pkg "$pkg" -target / && break
      done
    fi
  '');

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
