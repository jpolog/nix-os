{
  config,
  lib,
  ...
}:
# AeroSpace: the fallback window manager (i3-style tiling). Enabled with
# `athena.windowManager = "aerospace";` (modules/darwin/window-manager.nix),
# which also owns the app-launch keys shared with Paneru.
#
# Layout: tiles. Every new window splits the workspace automatically
# (terminal | app side by side) and the rest re-fit when one closes.
# Cmd+Ctrl+R toggles accordion (focused window large, neighbours peeking).
let
  user = config.system.primaryUser;
  path = lib.concatStringsSep ":" [
    "/etc/profiles/per-user/${user}/bin"
    "/run/current-system/sw/bin"
    "/usr/bin"
    "/bin"
    "/usr/sbin"
    "/sbin"
  ];

  # Paneru chord ("cmd + ctrl - return") -> AeroSpace key ("cmd-ctrl-enter")
  toAerospaceKey = chord:
    lib.replaceStrings [" + " " - " "return"] ["-" "-" "enter"] chord;
  appBindings =
    lib.mapAttrs' (chord: cmd: lib.nameValuePair (toAerospaceKey chord) "exec-and-forget ${cmd}")
    config.athena.wmApps;

  workspaces = ["1" "2" "3" "4" "5" "6" "7" "8" "9" "0"];

in {
  options.athena.aerospace.enable = lib.mkEnableOption "AeroSpace (set via athena.windowManager)";

  config = lib.mkIf config.athena.aerospace.enable {
    system.defaults.spaces.spans-displays = true; # AeroSpace recommendation

    # Border around the focused window (AeroSpace draws none): soft white
    # (70 % opaque, colours are 0xAARRGGBB), neutral on the dark system
    # theme. JankyBorders can't follow the system accent colour; that one
    # (default blue) would be 0xff007aff.
    services.jankyborders = {
      enable = true;
      active_color = "0xb3ffffff";
      inactive_color = "0x00000000";
      width = 4.0;
      style = "round";
      hidpi = true;
    };

    services.aerospace = {
      enable = true;
      settings = {
        # exec-and-forget runs /bin/bash without the Nix PATH
        exec = {
          inherit-env-vars = true;
          env-vars.PATH = path;
        };

        # nix-darwin restarts AeroSpace whenever its config changes (every
        # switch that touches it), and the rebuilt tree comes up as
        # accordion: put every accordion container back to tiles at start.
        after-startup-command = [
          ''exec-and-forget sleep 1; for id in $(aerospace list-windows --all --format '%{window-id} %{window-layout}' | awk '$2 ~ /accordion/ {print $1}'); do aerospace layout --window-id "$id" tiles; done''
        ];

        automatically-unhide-macos-hidden-apps = true;
        default-root-container-layout = "tiles";
        default-root-container-orientation = "auto";
        accordion-padding = 40;
        enable-normalization-flatten-containers = true;
        enable-normalization-opposite-orientation-for-nested-containers = true;
        on-focused-monitor-changed = ["move-mouse monitor-lazy-center"];

        gaps = {
          inner = {
            horizontal = 8;
            vertical = 8;
          };
          outer = {
            left = 8;
            right = 8;
            top = 8;
            bottom = 8;
          };
        };

        mode.main.binding =
          appBindings
          // {
            # --- Windows ---
            cmd-shift-space = "layout floating tiling"; # Super+T float toggle
            # Super+F; on athena kanata's l+f sends it (Cmd+F stays Find)
            cmd-ctrl-f = "fullscreen";
            cmd-ctrl-r = "layout tiles accordion"; # tiling <-> scrolling-like
            cmd-ctrl-shift-r = "layout horizontal vertical";
            # Super+=/-. Takes Cmd+=/- (zoom in browsers, text size in Ghostty)
            cmd-equal = "resize smart +50";
            cmd-minus = "resize smart -50";
            cmd-ctrl-0 = "balance-sizes";

            # Focus / move, vim keys (Super+H/J/K/L, Super+Shift+H/J/K/L)
            cmd-h = "focus left";
            cmd-j = "focus down";
            cmd-k = "focus up";
            cmd-l = "focus right";
            # Super+,/. (move -col/+col): previous/next window in order. Takes
            # Cmd+, (app settings, still in the app menu) and Cmd+. (= Esc).
            cmd-comma = "focus --boundaries-action wrap-around-the-workspace dfs-prev";
            cmd-period = "focus --boundaries-action wrap-around-the-workspace dfs-next";
            cmd-shift-h = "move left";
            cmd-shift-j = "move down";
            cmd-shift-k = "move up";
            cmd-shift-l = "move right";

            # Monitors (Super+Ctrl+H/L workspace, Super+Alt+H/L window)
            cmd-ctrl-h = "move-workspace-to-monitor --wrap-around prev";
            cmd-ctrl-l = "move-workspace-to-monitor --wrap-around next";
            cmd-alt-h = "move-node-to-monitor --wrap-around --focus-follows-window prev";
            cmd-alt-l = "move-node-to-monitor --wrap-around --focus-follows-window next";

            # Scratchpad (Super+S / Super+Shift+S special:magic)
            cmd-ctrl-s = "workspace S";
            cmd-ctrl-shift-s = "move-node-to-workspace S";

            cmd-ctrl-tab = "workspace-back-and-forth";
          }
          # Workspaces 1-10 (Super+N / Super+Shift+N, 0 = 10)
          // lib.listToAttrs (lib.concatMap (n: [
              (lib.nameValuePair "cmd-${n}" "workspace ${n}")
              (lib.nameValuePair "cmd-shift-${n}" "move-node-to-workspace --focus-follows-window ${n}")
            ])
            workspaces);

        # Windows that should never tile
        on-window-detected = [
          {
            "if".window-title-regex-substring = "floating-term";
            run = ["layout floating"];
          }
          {
            # pdfpc puts its presenter and slides full screen on each display
            "if".window-title-regex-substring = "^pdfpc - ";
            run = ["layout floating"];
          }
          {
            "if".app-id = "com.apple.systempreferences";
            run = ["layout floating"];
          }
          {
            "if".app-id = "com.apple.finder";
            run = ["layout floating"];
          }
          {
            "if".app-id = "com.apple.calculator";
            run = ["layout floating"];
          }
          {
            "if".app-id = "com.bitwarden.desktop";
            run = ["layout floating"];
          }
          {
            "if".app-id = "tv.plex.plexamp";
            run = ["layout floating"];
          }
        ];
      };
    };
  };
}
