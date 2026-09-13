{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.modules.system.serverMode;

  # Persistent, outside the Nix store and outside /etc, so it survives both a
  # reboot and a `nixos-rebuild`. The unit's ConditionPathExists is re-evaluated
  # on every start, which is what makes the mode come back after a restart.
  stateDir = "/var/lib/server-mode";
  flag = "${stateDir}/enabled";

  server-mode = pkgs.writeShellApplication {
    name = "server-mode";
    runtimeInputs = with pkgs; [ systemd coreutils ];
    text = ''
      flag="${flag}"
      dir="${stateDir}"

      # The state dir is group-writable by wheel so the toggle needs no password;
      # sudo is only a fallback for a host where that is not the case.
      set_flag() {
        if [ -w "$dir" ]; then
          : > "$flag"
        else
          sudo install -Dm644 /dev/null "$flag"
        fi
      }

      clear_flag() {
        if [ -w "$dir" ]; then
          rm -f "$flag"
        else
          sudo rm -f "$flag"
        fi
      }

      is_on() { [ -e "$flag" ]; }

      # hyprctl is a soft dependency: this module is not Hyprland-specific, and on
      # a host without a running compositor the screen is simply left alone.
      dpms() {
        local want="$1" rt d
        command -v hyprctl >/dev/null 2>&1 || return 0

        # Run over SSH there is no HYPRLAND_INSTANCE_SIGNATURE, so find the live
        # session by looking for an instance directory with a socket in it.
        if [ -z "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
          rt="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
          for d in "$rt"/hypr/*/; do
            [ -S "$d/.socket.sock" ] || continue
            HYPRLAND_INSTANCE_SIGNATURE="$(basename "$d")"
            export HYPRLAND_INSTANCE_SIGNATURE
          done
        fi
        [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || return 0

        # Hyprland 0.56 reads a Lua config, which makes `hyprctl dispatch dpms off`
        # a syntax error; the dispatcher has to be reached through hl.dispatch.
        hyprctl eval "hl.dispatch(hl.dsp.dpms('$want'))" >/dev/null 2>&1 || true
      }

      case "''${1:-status}" in
        on)
          set_flag
          systemctl start server-mode.service
          echo "server mode: ON  (timer-based sleep off, survives reboot)"
          if [ "''${2:-}" = "--no-blank" ]; then
            echo "screen left on; it still blanks on the normal idle timer"
          else
            dpms off
            echo "screen off; moving the mouse or a keypress brings it back"
          fi
          ;;
        off)
          systemctl stop server-mode.service || true
          clear_flag
          dpms on
          echo "server mode: OFF (normal laptop idle behaviour restored)"
          ;;
        blank)
          dpms off
          ;;
        toggle)
          if is_on; then exec "$0" off; else exec "$0" on "''${2:-}"; fi
          ;;
        status)
          if is_on; then echo "server mode: ON"; else echo "server mode: OFF"; fi
          echo
          systemctl --no-pager --lines=0 status server-mode.service || true
          echo
          echo "active inhibitors:"
          systemd-inhibit --list --no-legend --no-pager || true
          ;;
        *)
          echo "usage: server-mode {on [--no-blank]|off|toggle|blank|status}" >&2
          exit 2
          ;;
      esac
    '';
  };
in
{
  options.modules.system.serverMode = {
    enable = mkEnableOption ''
      an opt-in "server mode" that stops timer-based suspend so the host stays
      reachable over SSH, while leaving screen blanking and session locking alone.
      Enabling this option only installs the machinery - the mode itself is off
      until `server-mode on` is run, and that choice persists across reboots
    '';

    blockAllSleep = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Also take a block inhibitor on `sleep` itself, so that *nothing* can put
        the machine to sleep while server mode is on - not `systemctl suspend`,
        and not UPower's critical-battery hibernate either.

        Off by default deliberately. Server mode already removes every automatic,
        timer-driven path to sleep (logind's idle action, the lid switch, and
        hypridle's 30-minute timer). Blocking `sleep` outright additionally
        defeats the low-battery hibernate, so an unplugged laptop left in server
        mode would run its battery flat and lose whatever was in RAM. Turn this on
        only for a host that stays on mains power.
      '';
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [ server-mode ];

    # 0775 root:wheel so an admin user can flip the flag without a password.
    systemd.tmpfiles.rules = [ "d ${stateDir} 0775 root wheel -" ];

    # A block inhibitor is the supported way to stop logind acting on its own;
    # masking sleep.target would be undone by the next rebuild. `idle` covers
    # logind's own idle action and `handle-lid-switch` the lid, which together
    # with the hypridle guard (home/hyprland/hypridle.nix, which reads the same
    # flag) removes every timer-driven route to sleep. `sleep` itself is only
    # added under blockAllSleep - see the option description for why.
    systemd.services.server-mode = {
      description = "Server mode: block idle suspend so this host stays reachable";
      documentation = [ "man:systemd-inhibit(1)" ];
      wantedBy = [ "multi-user.target" ];
      unitConfig.ConditionPathExists = flag;
      serviceConfig = {
        Type = "simple";
        ExecStart = concatStringsSep " " [
          "${pkgs.systemd}/bin/systemd-inhibit"
          "--what=${if cfg.blockAllSleep then "sleep:idle:handle-lid-switch" else "idle:handle-lid-switch"}"
          "--who=server-mode"
          "--why='Server mode is on; host must stay reachable over SSH'"
          "--mode=block"
          "${pkgs.coreutils}/bin/sleep infinity"
        ];
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };

    # Let wheel start/stop just this unit without authenticating, so `server-mode`
    # is usable from a keybind or over SSH without a password prompt.
    security.polkit.enable = mkDefault true;
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id == "org.freedesktop.systemd1.manage-units" &&
            action.lookup("unit") == "server-mode.service" &&
            subject.isInGroup("wheel")) {
          return polkit.Result.YES;
        }
      });
    '';
  };
}
