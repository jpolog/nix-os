{
  config,
  lib,
  pkgs,
  ...
}:
# Opt-in "server mode" for macOS, the counterpart of ares'
# modules/system/server-mode.nix: `server-mode on` keeps the Mac awake (idle
# timer and closed lid alike) so an agent can run overnight and be watched
# over SSH (run it inside tmux). Off by default; the choice survives reboots.
#
# macOS has no systemd-style inhibitors. `pmset disablesleep 1` blocks every
# route to sleep, lid included, and is stored in the power preferences, so
# it persists by itself. Unlike ares' default it also blocks the low-battery
# sleep: an unplugged Mac in server mode runs until the battery is flat, so
# keep it on mains power. The screen still sleeps on its own timer.
let
  cfg = config.athena.serverMode;
  pmset = "/usr/bin/pmset";

  server-mode = pkgs.writeShellApplication {
    name = "server-mode";
    text = ''
      is_on() { ${pmset} -g | grep -Eq '^[[:space:]]*SleepDisabled[[:space:]]+1'; }

      case "''${1:-status}" in
        on)
          sudo -n ${pmset} -a disablesleep 1
          echo "server mode: ON  (no sleep, lid closed included; survives reboot)"
          if [ "''${2:-}" = "--no-blank" ]; then
            echo "screen left on; it still sleeps on the normal timer"
          else
            ${pmset} displaysleepnow
          fi
          if ! ${pmset} -g batt | grep -q "AC Power"; then
            echo "warning: on battery; it will run until the battery is flat" >&2
          fi
          ;;
        off)
          sudo -n ${pmset} -a disablesleep 0
          echo "server mode: OFF (normal sleep restored)"
          ;;
        blank)
          ${pmset} displaysleepnow
          ;;
        toggle)
          if is_on; then exec "$0" off; else exec "$0" on "''${2:-}"; fi
          ;;
        status)
          if is_on; then echo "server mode: ON"; else echo "server mode: OFF"; fi
          echo
          ${pmset} -g batt | head -2
          echo
          echo "sleep assertions:"
          ${pmset} -g assertions | grep -E 'PreventUserIdleSystemSleep|PreventSystemSleep' || true
          ;;
        *)
          echo "usage: server-mode {on [--no-blank]|off|toggle|blank|status}" >&2
          exit 2
          ;;
      esac
    '';
  };
in {
  options.athena.serverMode.enable = lib.mkEnableOption ''
    the `server-mode` command (keep the Mac awake for SSH/overnight agents).
    Only installs it; the mode is off until `server-mode on`
  '';

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [server-mode];

    # Exactly these two commands without a password, so it works over SSH
    security.sudo.extraConfig = ''
      %admin ALL=(root) NOPASSWD: ${pmset} -a disablesleep 1, ${pmset} -a disablesleep 0
    '';
  };
}
