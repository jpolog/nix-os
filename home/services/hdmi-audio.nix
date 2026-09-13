{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.services.hdmi-audio;

  # The policy is driven off `pactl --format=json list sinks`, which reports, per
  # sink, the port `type` ("HDMI" also covers DisplayPort and USB-C DP-alt) and the
  # port `availability` that ALSA derives from the connector's ELD. Nothing here
  # names a card, a PCM index or a monitor model, so it follows whichever display
  # is actually plugged in.
  hdmi-audio = pkgs.writeShellApplication {
    name = "hdmi-audio";
    runtimeInputs = with pkgs; [ pulseaudio pipewire jq libnotify coreutils gnugrep ];
    text = ''
      state_dir="''${XDG_RUNTIME_DIR:-/tmp}/hdmi-audio"
      mkdir -p "$state_dir"
      pin_file="$state_dir/opted-out"   # user asked to stay off HDMI for now
      last_file="$state_dir/last-hdmi"  # last HDMI sink seen, for edge detection
      prev_file="$state_dir/prev-sink"  # what was default before we moved to HDMI

      notify() {
        ${optionalString cfg.notify ''
          notify-send -t 2500 -h string:x-canonical-private-synchronous:hdmi-audio \
            "Audio output" "$1" || true
        ''}
        echo "hdmi-audio: $1"
      }

      # Returns non-zero rather than half a document if pactl hiccups, so a
      # transient failure can never be mistaken for "no display connected".
      sinks_json() {
        local out
        out=$(pactl --format=json list sinks 2>/dev/null) || return 1
        printf '%s' "$out" | jq -e 'type == "array" and length > 0' >/dev/null 2>&1 || return 1
        printf '%s' "$out"
      }

      # Highest-priority sink whose port is a *connected* HDMI/DisplayPort output.
      hdmi_sink() {
        sinks_json | jq -r '
          [ .[] as $s
            | $s.ports[]?
            | select(.availability == "available")
            | select(.type == "HDMI" or ((.name // "") | test("hdmi|displayport|\\bdp\\b"; "i")))
            | { name: $s.name, prio: (.priority // 0) }
          ] | sort_by(-.prio) | .[0].name // empty'
      }

      # Best non-HDMI sink to return to once every display is unplugged.
      fallback_sink() {
        sinks_json | jq -r '
          [ .[]
            | select(.properties["device.api"] != null)
            | select(all(.ports[]?; .type != "HDMI"))
            | select(all(.ports[]?; .availability != "not available"))
            | { name, prio: ((.properties["priority.session"] // "0") | tonumber) }
          ] | sort_by(-.prio) | .[0].name // empty'
      }

      # Friendly label for a sink: the monitor's product name from the PipeWire
      # route backing it, else the sink description. The route is matched exactly,
      # by device object id plus `card.profile.device`, so a card with four HDMI
      # outputs cannot report the wrong monitor. `node.nick` is deliberately not
      # used: it is only set when the node is created, so it goes stale the moment
      # you swap monitors.
      sink_label() {
        local sink="$1" devid cpd desc name
        read -r devid cpd desc < <(sinks_json | jq -r --arg s "$sink" '
          .[] | select(.name == $s)
          | "\(.properties["device.id"] // "-") \(.properties["card.profile.device"] // "-") \(.description)"')

        if [ "$devid" != "-" ] && [ "$cpd" != "-" ]; then
          name=$(pw-dump 2>/dev/null | jq -r --arg d "$devid" --arg c "$cpd" '
            [ .[] | select(.id == ($d | tonumber))
              | .info.params.Route[]?
              | select(.direction == "Output" and .device == ($c | tonumber))
              | (.info // []) as $i
              | ($i | index("device.product.name")) as $k
              | select($k != null) | $i[$k + 1]
            ] | .[0] // empty' 2>/dev/null) || name=""
          if [ -n "$name" ]; then printf '%s' "$name"; return; fi
        fi
        printf '%s' "$desc"
      }

      # False only for an HDMI/DisplayPort sink whose display has gone away, or for
      # a sink that no longer exists. Anything the user is legitimately listening
      # to - speakers, headset, Bluetooth - is usable and must not be taken away.
      sink_is_usable() {
        local s="$1"
        sinks_json | jq -e --arg s "$s" '
          [ .[] | select(.name == $s) ] as $m
          | ($m | length > 0)
            and (($m[0].ports | length) == 0
                 or any($m[0].ports[]; .availability != "not available"))' >/dev/null 2>&1
      }

      activate() {
        local sink="$1"
        [ -n "$sink" ] || return 0
        if [ "$sink" = "$(pactl get-default-sink)" ]; then return 0; fi
        pactl set-default-sink "$sink"
        ${optionalString cfg.moveStreams ''
          # Streams already routed elsewhere do not follow the default sink on
          # their own, so drag them across. The short listing is used rather than
          # the JSON one because pactl's JSON writer mangles non-ASCII stream
          # titles. PipeWire itself declines the move for streams that set
          # `node.dont-reconnect`, which is an app asking not to be moved.
          while read -r id _; do
            [ -n "$id" ] || continue
            pactl move-sink-input "$id" "$sink" 2>/dev/null || true
          done < <(pactl list short sink-inputs)
        ''}
        notify "$(sink_label "$sink")"
      }

      # Acts only on plug/unplug *transitions*, never on every event - otherwise it
      # would fight the user whenever they pick a different output by hand.
      apply() {
        local want last
        sinks_json >/dev/null || return 0
        want=$(hdmi_sink) || return 0
        last=$(cat "$last_file" 2>/dev/null || true)
        if [ "$want" = "$last" ]; then return 0; fi
        printf '%s' "$want" > "$last_file"

        local cur prev
        cur=$(pactl get-default-sink)

        if [ -n "$want" ]; then
          # A display with audio appeared.
          if [ -e "$pin_file" ]; then return 0; fi
          if [ "$cur" != "$want" ]; then printf '%s' "$cur" > "$prev_file"; fi
          activate "$want"
        else
          # Every display is gone. Only move if the output in use went with it -
          # if the user had picked something else, that choice stands.
          rm -f "$pin_file"
          if sink_is_usable "$cur"; then return 0; fi
          prev=$(cat "$prev_file" 2>/dev/null || true)
          if [ -n "$prev" ] && sink_is_usable "$prev"; then
            activate "$prev"
          else
            activate "$(fallback_sink)"
          fi
        fi
      }

      case "''${1:-status}" in
        switch)
          rm -f "$pin_file"
          sink=$(hdmi_sink)
          if [ -z "$sink" ]; then notify "No connected display exposes an audio output"; exit 1; fi
          activate "$sink"
          ;;
        revert)
          touch "$pin_file"
          activate "$(fallback_sink)"
          ;;
        toggle)
          sink=$(hdmi_sink)
          if [ -n "$sink" ] && [ "$sink" != "$(pactl get-default-sink)" ]; then
            rm -f "$pin_file"
            activate "$sink"
          else
            touch "$pin_file"
            activate "$(fallback_sink)"
          fi
          ;;
        status)
          sink=$(hdmi_sink)
          echo "default : $(pactl get-default-sink)"
          echo "hdmi    : ''${sink:-<no display connected>}"
          echo "fallback: $(fallback_sink)"
          if [ -e "$pin_file" ]; then
            echo "note    : auto-switching opted out until the next unplug"
          fi
          ;;
        watch)
          apply
          # Port availability changes surface as `change` events on the *card*;
          # new/remove covers docks and USB audio devices coming and going.
          pactl subscribe \
            | grep --line-buffered -E "Event '(new|change|remove)' on card" \
            | while read -r _; do
                sleep 0.5   # debounce the burst a single hotplug produces
                apply
              done
          ;;
        *)
          echo "usage: hdmi-audio {switch|revert|toggle|status|watch}" >&2
          exit 2
          ;;
      esac
    '';
  };
in
{
  options.services.hdmi-audio = {
    enable = mkEnableOption "automatic audio switching to any connected HDMI/DisplayPort output";

    notify = mkOption {
      type = types.bool;
      default = true;
      description = "Show a desktop notification naming the output that was selected.";
    };

    moveStreams = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Move already-playing streams onto the new sink. Without this, a browser or
        player started before the display was plugged in keeps playing out of the
        old output.
      '';
    };
  };

  config = mkIf cfg.enable {
    home.packages = [ hdmi-audio ];

    systemd.user.services.hdmi-audio = {
      Unit = {
        Description = "Follow HDMI/DisplayPort hotplug with the default audio sink";
        After = [ "graphical-session.target" "pipewire.service" "wireplumber.service" ];
        PartOf = [ "graphical-session.target" ];
      };

      Service = {
        ExecStart = "${hdmi-audio}/bin/hdmi-audio watch";
        Restart = "always";
        RestartSec = "5s";
      };

      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}
