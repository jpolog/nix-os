{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.services.bluetooth-audio;

  # WirePlumber keeps the *last explicitly chosen* sink/source as default for as
  # long as it exists. The laptop speakers and mic always exist, so once they have
  # been picked (by hand, or by hdmi-audio falling back to them) a Bluetooth
  # headset that connects later never becomes the default. This watcher acts on
  # the one moment that matters - a Bluetooth card appearing - and otherwise stays
  # out of the way, so any manual choice made afterwards stands until the next
  # connect.
  #
  # The microphone is WirePlumber's `bluez_input.<dev>` loopback source, which
  # exists while the headset is in A2DP mode; recording from it makes WirePlumber
  # flip the headset into HFP/headset mode on its own (and back when recording
  # stops) - `bluetooth.autoswitch-to-headset-profile`, on by default.
  bluetooth-audio = pkgs.writeShellApplication {
    name = "bluetooth-audio";
    runtimeInputs = with pkgs; [ pulseaudio jq libnotify coreutils gnugrep gawk systemd ];
    text = ''
      state_dir="''${XDG_RUNTIME_DIR:-/tmp}/bluetooth-audio"
      mkdir -p "$state_dir"
      cards_file="$state_dir/cards"   # bluez cards seen last time, for edge detection

      notify() {
        ${optionalString cfg.notify ''
          notify-send -t 2500 -h string:x-canonical-private-synchronous:bluetooth-audio \
            "Audio" "$1" || true
        ''}
        echo "bluetooth-audio: $1"
      }

      # Fails rather than returning half a document, so a pactl hiccup is never
      # mistaken for "the headset went away".
      pjson() {
        local out
        out=$(pactl --format=json list "$1" 2>/dev/null) || return 1
        printf '%s' "$out" | jq -e 'type == "array"' >/dev/null 2>&1 || return 1
        printf '%s' "$out"
      }

      # Bluetooth cards as "<card name> <normalised address>", e.g.
      # "bluez_card.84_D3_52_E9_96_5D 84D352E9965D".
      bt_cards() {
        pjson cards | jq -r '
          .[] | select(.name | startswith("bluez_card."))
          | "\(.name) \(.properties["api.bluez5.address"] // .name
                        | ascii_upcase | gsub("[^0-9A-F]"; ""))"' | sort
      }

      # Node names embed the address as "84_D3_..." or "84:D3:...", so compare on
      # hex digits only.
      bt_sink() {
        pjson sinks | jq -r --arg a "$1" '
          [ .[] | select(.properties["device.api"] == "bluez5")
                | select((.properties["api.bluez5.address"] // .name
                          | ascii_upcase | gsub("[^0-9A-F]"; "")) | contains($a))
                | { name, prio: ((.properties["priority.session"] // "0") | tonumber) }
          ] | sort_by(-.prio) | .[0].name // empty'
      }

      bt_source() {
        pjson sources | jq -r --arg a "$1" '
          [ .[] | select(.name | startswith("bluez_input."))
                | select(.name | ascii_upcase | gsub("[^0-9A-F]"; "") | contains($a))
                | { name, prio: ((.properties["priority.session"] // "0") | tonumber) }
          ] | sort_by(-.prio) | .[0].name // empty'
      }

      exists() { pactl list short "$1" | cut -f2 | grep -qxF "$2"; }

      use_sink() {
        pactl set-default-sink "$1" || return 1
        # Streams do not follow a default change on their own. The short listing
        # avoids pactl's JSON writer choking on non-ASCII stream titles; streams
        # with node.dont-reconnect refuse the move, which is their call.
        while read -r id _; do
          [ -n "$id" ] && pactl move-sink-input "$id" "$1" 2>/dev/null || true
        done < <(pactl list short sink-inputs)
      }

      use_source() {
        pactl set-default-source "$1" || return 1
        ${optionalString cfg.moveRecordings ''
          # Leave captures of a sink monitor (visualisers, screen recorders
          # recording what is playing) alone - only real microphone users move.
          local monitors
          monitors=$(pactl list short sources | awk -F'\t' '$2 ~ /\.monitor$/ { print $1 }')
          while read -r id src _; do
            [ -n "$id" ] || continue
            grep -qxF "$src" <<<"$monitors" && continue
            pactl move-source-output "$id" "$1" 2>/dev/null || true
          done < <(pactl list short source-outputs)
        ''}
      }

      # Dual-mode headsets (e.g. Sony WH-CH720N) also expose a Bluetooth LE link.
      # BlueZ's default PreferredBearer is "last-used", so once such a headset
      # has come up over LE it keeps reconnecting over LE only - which carries
      # no A2DP/HFP, so PipeWire never gets an audio device and the headset is
      # missing from the output/input lists. Pin every paired device that
      # offers classic audio (A2DP sink 110b / HFP 111e) to BR/EDR.
      prefer_bredr() {
        local dev uuids
        while read -r dev; do
          uuids=$(busctl get-property org.bluez "$dev" org.bluez.Device1 UUIDs 2>/dev/null) || continue
          grep -qiE '0000(110b|111e)-' <<<"$uuids" || continue
          [ "$(busctl get-property org.bluez "$dev" org.bluez.Device1 PreferredBearer 2>/dev/null)" = 's "bredr"' ] && continue
          if busctl set-property org.bluez "$dev" org.bluez.Device1 PreferredBearer s bredr 2>/dev/null; then
            echo "bluetooth-audio: $dev now prefers BR/EDR (classic audio)"
          fi
        done < <(busctl --list tree org.bluez 2>/dev/null | grep -E '^/org/bluez/hci[0-9]+/dev_[0-9A-F_]+$')
      }

      connected() {
        local card="$1" addr="$2" sink="" source=""
        # Nodes show up a moment after the card, and the first profile WirePlumber
        # picks may be replaced straight away, so wait for things to settle.
        for _ in $(seq 1 20); do
          sink=$(bt_sink "$addr") || sink=""
          [ -n "$sink" ] && break
          sleep 0.5
        done
        if [ -z "$sink" ]; then
          echo "bluetooth-audio: $card has no audio output, ignoring"
          return 0
        fi
        sleep 1
        sink=$(bt_sink "$addr") || return 0
        [ -n "$sink" ] || return 0
        # Remember what was in use, to go back to it when the headset leaves.
        pactl get-default-sink   > "$state_dir/$addr.prev-sink"   2>/dev/null || true
        pactl get-default-source > "$state_dir/$addr.prev-source" 2>/dev/null || true

        use_sink "$sink"

        # The mic (WirePlumber's bluez_input loopback) is created a few seconds
        # after the output, so keep looking for it. Headsets without a mic
        # (no headset/HFP profile) never get one; don't wait for those.
        local profiles
        profiles=$(pjson cards | jq -r --arg c "$card" '.[] | select(.name == $c) | .profiles | keys[]') || profiles=""
        if grep -q '^headset-head-unit' <<<"$profiles"; then
          for _ in $(seq 1 30); do
            source=$(bt_source "$addr") || source=""
            [ -n "$source" ] && break
            sleep 0.5
          done
        fi
        if [ -n "$source" ]; then use_source "$source"; fi

        local desc
        desc=$(pjson sinks | jq -r --arg s "$sink" '.[] | select(.name == $s) | .description') || desc="$sink"
        notify "''${desc:-$sink}''${source:+ (with microphone)}"
      }

      disconnected() {
        local addr="$1" prev
        # WirePlumber has already fallen back to something by now; prefer what was
        # in use before the headset connected, if it is still around.
        prev=$(cat "$state_dir/$addr.prev-sink" 2>/dev/null || true)
        if [ -n "$prev" ] && exists sinks "$prev"; then use_sink "$prev"; fi
        prev=$(cat "$state_dir/$addr.prev-source" 2>/dev/null || true)
        if [ -n "$prev" ] && exists sources "$prev"; then use_source "$prev"; fi
        rm -f "$state_dir/$addr.prev-sink" "$state_dir/$addr.prev-source"
      }

      apply() {
        local now before card addr
        now=$(bt_cards) || return 0
        before=$(cat "$cards_file" 2>/dev/null || true)
        [ "$now" = "$before" ] && return 0
        printf '%s\n' "$now" > "$cards_file"

        while read -r card addr; do
          [ -n "$card" ] || continue
          grep -qxF "$card $addr" <<<"$before" || connected "$card" "$addr"
        done <<<"$now"

        while read -r card addr; do
          [ -n "$card" ] || continue
          grep -qxF "$card $addr" <<<"$now" || disconnected "$addr"
        done <<<"$before"
      }

      case "''${1:-status}" in
        switch)
          # Force everything onto the (first) connected headset right now.
          read -r card addr < <(bt_cards) || true
          if [ -z "''${card:-}" ]; then notify "No Bluetooth audio device connected"; exit 1; fi
          connected "$card" "$addr"
          ;;
        status)
          echo "default sink  : $(pactl get-default-sink)"
          echo "default source: $(pactl get-default-source)"
          bt_cards | while read -r card addr; do
            echo "bluetooth     : $card  sink=$(bt_sink "$addr")  mic=$(bt_source "$addr")"
          done
          ;;
        watch)
          # A restart (e.g. after a rebuild) must not override a manual choice for
          # a headset that is already connected: only a card that appears while
          # we watch counts as "just connected". On a fresh login there is no
          # state yet, so a headset that is already on gets picked up.
          if [ ! -e "$cards_file" ]; then : > "$cards_file"; fi
          prefer_bredr || true
          apply
          pactl subscribe \
            | grep --line-buffered -E "Event '(new|remove)' on card" \
            | while read -r _; do
                sleep 0.5   # debounce the burst a single connect produces
                apply
              done
          ;;
        *)
          echo "usage: bluetooth-audio {switch|status|watch}" >&2
          exit 2
          ;;
      esac
    '';
  };
in
{
  options.services.bluetooth-audio = {
    enable = mkEnableOption "moving output and microphone to a Bluetooth headset when it connects";

    notify = mkOption {
      type = types.bool;
      default = true;
      description = "Show a desktop notification naming the headset that was selected.";
    };

    moveRecordings = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Also move apps that are already recording (e.g. a call in progress) onto the
        headset microphone. This switches the headset into headset/HFP mode, which
        lowers playback quality while the recording lasts.
      '';
    };
  };

  config = mkIf cfg.enable {
    home.packages = [ bluetooth-audio ];

    systemd.user.services.bluetooth-audio = {
      Unit = {
        Description = "Move default audio output and microphone to Bluetooth headsets on connect";
        After = [ "graphical-session.target" "pipewire.service" "wireplumber.service" ];
        PartOf = [ "graphical-session.target" ];
      };

      Service = {
        ExecStart = "${bluetooth-audio}/bin/bluetooth-audio watch";
        Restart = "always";
        RestartSec = "5s";
      };

      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
