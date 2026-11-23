{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.services.media-automations;
in
{
  options.services.media-automations = {
    enable = mkEnableOption "media automation services";
    autoPause.enable = mkEnableOption "auto-pause on audio sink removal" // { default = true; };
  };

  config = mkIf (cfg.enable && cfg.autoPause.enable) {
    systemd.user.services.auto-pause = {
      Unit = {
        Description = "Auto-pause media on audio sink removal";
        After = [ "graphical-session.target" "pipewire.service" ];
        PartOf = [ "graphical-session.target" ];
      };

      Service = {
        # running the logic directly to ensure dependencies are met
        ExecStart = pkgs.writeShellScript "auto-pause-service" ''
          export PATH="${lib.makeBinPath [ pkgs.pulseaudio pkgs.gnugrep pkgs.gawk pkgs.playerctl ]}:$PATH"
          echo "Starting auto-pause monitor..."

          # Index of the sink audio is going to right now.
          current() {
            local def
            def=$(pactl get-default-sink 2>/dev/null) || return 0
            pactl list short sinks | awk -v d="$def" '$2 == d { print $1; exit }'
          }
          cur=$(current)

          # Pause only when the sink in use disappears (headphones switched off,
          # monitor unplugged). The pattern must be exactly "on sink #": a bare
          # "on sink" also matches "on sink-input", i.e. every stream that ends -
          # each notification sound would then pause the music.
          pactl subscribe | grep --line-buffered -E "Event '(remove|new)' on sink #|Event 'change' on server" \
            | while read -r line; do
                if [[ "$line" == "Event 'remove' on sink #$cur" && -n "$cur" ]]; then
                  echo "Active audio sink #$cur removed. Pausing all media players..."
                  playerctl -a pause || true
                fi
                cur=$(current)
              done
        '';
        Restart = "always";
        RestartSec = "5s";
      };

      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}
