{ config, pkgs, inputs, lib, ... }:

with lib;

let
  # "A Moonlight client is attached" is inferred from the display layout that
  # Sunshine's global_prep_cmd establishes: it creates a headless output *and*
  # disables eDP-1, then undoes both on disconnect.
  #
  # Both conditions are required. A headless output on its own is not enough - one
  # can be left behind when the undo step does not run, and treating that as a
  # live session would silently disable locking, blanking and suspend for good.
  # Every physical output being off is not enough on its own either.
  #
  # Sunshine's virtual input devices reset the idle timer while a client is
  # actively typing or moving the mouse. Passively watching does not, which is
  # exactly when idle handling used to black out or lock a live stream.
  streamingCheck = ''
    streaming() {
      # `hyprctl monitors` lists only enabled outputs. Its JSON `disabled`
      # field is not usable: Hyprland 0.56 reports `true` for active outputs.
      ${pkgs.hyprland}/bin/hyprctl monitors -j 2>/dev/null \
        | ${pkgs.jq}/bin/jq -e '
            any(.[]; .name | startswith("HEADLESS"))
            and (any(.[]; .name | startswith("HEADLESS") | not) | not)' >/dev/null 2>&1
    }
  '';

  # Blanking the outputs kills the stream, since the headless output is blanked
  # along with the physical one.
  idleDpms = pkgs.writeShellScript "hypridle-dpms" ''
    ${streamingCheck}
    if [ "$1" = "off" ] && streaming; then
      echo "a Moonlight client is connected; leaving the outputs on"
      exit 0
    fi
    exec ${pkgs.hyprland}/bin/hyprctl eval "hl.dispatch(hl.dsp.dpms('$1'))"
  '';

  # hyprlock would cover the stream. A connected client has already paired with
  # Sunshine, so skipping the lock while one is attached is not a downgrade.
  idleLock = pkgs.writeShellScript "hypridle-lock" ''
    ${streamingCheck}
    if streaming; then
      echo "a Moonlight client is connected; not locking"
      exit 0
    fi
    exec ${pkgs.systemd}/bin/loginctl lock-session
  '';

  # Two reasons to skip idle suspend: server mode (modules/system/server-mode.nix)
  # keeps the host reachable over SSH, and suspending mid-stream would drop the
  # client. The flag is read at fire time rather than baked into the config, so
  # toggling server mode takes effect without restarting hypridle.
  idleSuspend = pkgs.writeShellScript "hypridle-suspend" ''
    ${streamingCheck}
    if [ -e /var/lib/server-mode/enabled ]; then
      echo "server mode is on; skipping idle suspend"
      exit 0
    fi
    if streaming; then
      echo "a Moonlight client is connected; skipping idle suspend"
      exit 0
    fi
    exec ${pkgs.systemd}/bin/systemctl suspend
  '';
in
{
  config = mkIf (config.home.profiles.desktop.enable && config.home.profiles.desktop.environment == "hyprland") {
    services.hypridle = {
      enable = true;
      package = pkgs.hypridle;

      settings = {
        general = {
          "lock_cmd" = "pidof hyprlock || hyprlock";
          "before_sleep_cmd" = "loginctl lock-session";
          "after_sleep_cmd" = "hyprctl eval \"hl.dispatch(hl.dsp.dpms('on'))\"";
          "ignore_dbus_inhibit" = false;
        };

        listener = [
          {
            timeout = 300;  # 5 minutes - dims the laptop backlight only, which
                            # has no bearing on what a remote client sees.
            "on-timeout" = "brightnessctl -s set 10";
            "on-resume" = "brightnessctl -r";
          }
          {
            timeout = 600;  # 10 minutes
            "on-timeout" = "${idleLock}";
          }
          {
            timeout = 660;  # 11 minutes
            "on-timeout" = "${idleDpms} off";
            "on-resume" = "${idleDpms} on";
          }
          {
            timeout = 1800;  # 30 minutes
            "on-timeout" = "${idleSuspend}";
          }
        ];
      };
    };
  };
}
