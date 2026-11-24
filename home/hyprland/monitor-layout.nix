# Named monitor layouts for ares, applied automatically on hotplug and
# selectable by hand:
#
#   monitor-layout list | status | auto | <profile>
#
# Everything that turns an output back on (lid-display, display-power,
# sunshine-headless-disconnect) goes through `monitor-enable`, which asks this
# same script where the output belongs, so nothing re-enables a screen with
# `position = 'auto'` and strands it at the far end of the layout.
{ pkgs, lib }:

with lib;

let
  # ── Screens ─────────────────────────────────────────────────────────────
  # How each known screen is driven, independent of where it sits. Outputs
  # behind the USB-C hub get a different DP-n per port, so external screens
  # are matched by description (`hyprctl monitors all -j | jq '.[].description'`).
  screens = {
    laptop = { match = "eDP-1"; mode = "1920x1200@60"; scale = 1; };
    office-benq = { match = "desc:BNQ BenQ GW2480 P5N0263801Q"; mode = "preferred"; scale = 1; };
    # Portrait; transform 1 = rotated 90°.
    office-aoc = { match = "desc:AOC 24B3CF2 AUFR29A012762"; mode = "1920x1080@60"; scale = 1; transform = 1; };
    # Second screen at home.
    home-asus = { match = "desc:Ancor Communications Inc ASUS VP239 J3LMTJ006596"; mode = "preferred"; scale = 1; };
    # Samsung 4K TV via USB-C hub (hub caps it at 4K@30); scale 2 = 1080p-sized UI.
    samsung-tv = { match = "desc:Samsung Electric Company SAMSUNG 0x01000E00"; mode = "3840x2160@30"; scale = 2; };
  };

  # ── Profiles ────────────────────────────────────────────────────────────
  # screen -> "XxY" (logical pixels, after scale and rotation) or "off".
  # `auto` picks the profile whose screens are exactly the ones connected;
  # with no match, screens are laid out left to right with the laptop first.
  profiles = {
    # Laptop | HDMI | vertical. The rotated AOC is 1080 wide.
    office = { laptop = "0x0"; office-benq = "1920x0"; office-aoc = "3840x0"; };
    home = { laptop = "0x0"; home-asus = "1920x0"; };
    tv = { laptop = "0x0"; samsung-tv = "1920x0"; };
    laptop = { laptop = "0x0"; };
  };

  config = pkgs.writeText "monitor-layout.json" (builtins.toJSON { inherit screens profiles; });

  # Static rules, so outputs come up with the right mode/scale/rotation before
  # the script has placed them. Positions are the script's job.
  luaRules = concatStringsSep "\n" (
    mapAttrsToList (_: s:
      "hl.monitor({ output = \"${s.match}\", mode = \"${s.mode}\", "
      + "position = \"${if s.match == "eDP-1" then "0x0" else "auto"}\", scale = ${toString s.scale}"
      + optionalString (s ? transform) ", transform = ${toString s.transform}"
      + " })") screens
    ++ [ ''hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })'' ]
  );

  # Hyprland calls this on every monitor add/remove and config reload.
  luaHooks = ''
    for _, ev in ipairs({ "hyprland.start", "monitor.added", "monitor.removed", "config.reloaded" }) do
      hl.on(ev, function() hl.exec_cmd("monitor-layout event &") end)
    end
  '';

  plan-jq = pkgs.writeText "monitor-layout-plan.jq" ''
    # Inputs: $cfg, $mons (physical outputs from `monitors all`), $profile ("" =
    # no profile, just a row), $lid. Output: [{name, enabled, position, args}].

    def dims($m; $s):
      ($s.mode // "preferred") as $mode
      | (if ($mode | test("^[0-9]+x[0-9]+")) then $mode
         else ($m.availableModes[0] // "\($m.width)x\($m.height)") end)
      | capture("^(?<w>[0-9]+)x(?<h>[0-9]+)") | {w: (.w | tonumber), h: (.h | tonumber)}
      | (if (($s.transform // 0) % 2) == 1 then {w: .h, h: .w} else . end)
      | ($s.scale // 1) as $sc | {w: ((.w / $sc) | floor), h: ((.h / $sc) | floor)};

    def sid($m):
      first($cfg.screens | to_entries[]
            | select(.value.match == $m.name or .value.match == ("desc:" + $m.description))
            | .key) // null;

    def entry($m; $s; $pos):
      { name: $m.name, enabled: true, position: $pos,
        scale: ($s.scale // 1), transform: ($s.transform // 0), d: dims($m; $s),
        args: "mode = '\($s.mode // "preferred")', position = '\($pos)', scale = \($s.scale // 1)"
              + (if $s.transform then ", transform = \($s.transform)" else "" end) };

    ($mons | map(. + {sid: sid(.)})) as $ms
    | (if $profile == "" then {} else $cfg.profiles[$profile] end) as $p
    | [ $ms[] | select(.sid != null and $p[.sid] != null) ] as $in
    | [ $ms[] | select((.sid != null and $p[.sid] != null) | not) ]
      | sort_by(.name != "eDP-1", .name) as $rest
    | [ $in[] | . as $m | $cfg.screens[$m.sid] as $s | $p[$m.sid] as $pos
        | if $pos == "off" then {name: $m.name, enabled: false} else entry($m; $s; $pos) end ] as $planned
    # Anything the profile does not mention goes in a row to its right, so a
    # screen is never hidden and never leaves a gap.
    | ([ $planned[] | select(.enabled and (.position | test("^-?[0-9]+x")))
         | (.position | split("x")[0] | tonumber) + .d.w ] | max // 0) as $start
    | (reduce $rest[] as $m ({cur: $start, out: []};
         ($cfg.screens[$m.sid // ""] // {}) as $s
         | .out += [entry($m; $s; "\(.cur)x0")] | .cur += dims($m; $s).w) | .out) as $row
    | ($planned + $row)
    # Closed lid with another screen on: the panel stays off (lid-display's rule).
    | if $lid == "closed" and any(.[]; .enabled and .name != "eDP-1")
      then map(if .name == "eDP-1" then {name, enabled: false} else . end) else . end
  '';

  monitor-layout = pkgs.writeShellApplication {
    name = "monitor-layout";
    runtimeInputs = with pkgs; [ hyprland jq coreutils gawk util-linux libnotify ];
    text = ''
      CFG=${config}
      PLAN=${plan-jq}
      state_dir="''${XDG_RUNTIME_DIR:-/tmp}/monitor-layout"
      mkdir -p "$state_dir"

      physical() {
        hyprctl monitors all -j | jq '[ .[] | select(.name | test("^(HEADLESS|FALLBACK)") | not) ]'
      }

      # Profile whose screens are exactly the connected ones; empty if none.
      match_profile() {
        jq -rn --slurpfile c "$CFG" --argjson mons "$(physical)" '
          $c[0] as $cfg
          | [ $mons[] as $m
              | first($cfg.screens | to_entries[]
                      | select(.value.match == $m.name or .value.match == ("desc:" + $m.description))
                      | .key) // "?" ] | sort as $have
          | [ $cfg.profiles | to_entries[] | select((.value | keys | sort) == $have) | .key ][0] // ""'
      }

      lid() { awk '{print $2; exit}' /proc/acpi/button/lid/*/state 2>/dev/null || echo open; }

      plan() {
        jq -n --slurpfile c "$CFG" --argjson mons "$(physical)" \
              --arg profile "$1" --arg lid "$(lid)" '$c[0] as $cfg | '"$(cat "$PLAN")"
      }

      # Another tool owns the layout right now: a Moonlight session or server
      # mode (display-power) parks the session on a HEADLESS output.
      busy() {
        hyprctl monitors -j | jq -e 'any(.[]; .name | startswith("HEADLESS"))' >/dev/null 2>&1 \
          || [ -s "''${XDG_RUNTIME_DIR:-/tmp}/display-power/outputs" ]
      }

      # Enabled = listed by `hyprctl monitors -j`; its `disabled` field lies.
      enable_one() {
        local name="$1" args="$2"
        for _ in 1 2 3 4 5; do
          hyprctl eval "hl.monitor({ output = '$name', disabled = false, $args })" >/dev/null 2>&1 || true
          sleep 0.3
          if hyprctl monitors -j | jq -e --arg m "$name" 'any(.[]; .name == $m)' >/dev/null 2>&1; then
            return 0
          fi
        done
        echo "could not enable $name" >&2
        return 1
      }

      # Apply a profile ("" = row). Only touches outputs that are not already
      # where they should be, so re-running it (every hotplug event) is free.
      apply() {
        local p todo
        p=$(plan "$1")
        if ! jq -e 'any(.[]; .enabled)' <<<"$p" >/dev/null; then
          echo "refusing a layout with no screen on" >&2; return 1
        fi
        todo=$(jq -r --argjson cur "$(hyprctl monitors -j)" '
          .[] | . as $e | ([ $cur[] | select(.name == $e.name) ][0]) as $c
          | if $e.enabled then
              if $c == null
                 or ($e.position != "auto"
                     and ("\($c.x)x\($c.y)" != $e.position
                          or (($c.scale - $e.scale) | fabs) > 0.01
                          or $c.transform != $e.transform))
              then "on\t\($e.name)\t\($e.args)" else empty end
            elif $c != null then "off\t\($e.name)\t" else empty end' <<<"$p" | sort -r)
        # Sorted so every "on" runs before any "off": never zero outputs.
        while IFS=$'\t' read -r op name args; do
          [ -n "$op" ] || continue
          if [ "$op" = on ]; then enable_one "$name" "$args" || true
          else hyprctl eval "hl.monitor({ output = '$name', disabled = true })" >/dev/null; fi
        done <<<"$todo"
      }

      active() {
        local pinned
        pinned=$(cat "$state_dir/pinned" 2>/dev/null || true)
        if [ -n "$pinned" ]; then echo "$pinned"; else match_profile; fi
      }

      announce() {
        local name="''${1:-row (no matching profile)}"
        if [ "$name" != "$(cat "$state_dir/announced" 2>/dev/null || true)" ]; then
          printf '%s' "$name" > "$state_dir/announced"
          notify-send -t 2500 -h string:x-canonical-private-synchronous:monitor-layout \
            "Display layout" "$name" || true
        fi
      }

      cmd="''${1:-status}"
      case "$cmd" in
        list)
          jq -r '.profiles | to_entries[] | "\(.key)\t\(.value | to_entries | map("\(.key)@\(.value)") | join("  "))"' "$CFG" \
            | column -t -s $'\t'
          ;;
        status)
          a=$(active || true); m=$(match_profile || true)
          echo "profile : ''${a:-none, screens in a row}$([ -s "$state_dir/pinned" ] && echo ' (chosen by hand)' || true)"
          echo "matches : ''${m:-no profile has exactly these screens}"
          hyprctl monitors -j | jq -r '.[] | "  \(.name)\t\(.x)x\(.y)\t\(.width)x\(.height)\tscale \(.scale)\ttransform \(.transform)\t\(.description)"' \
            | column -t -s $'\t'
          ;;
        auto)
          rm -f "$state_dir/pinned"
          busy && { echo "a remote session or server mode owns the displays; try again after" >&2; exit 1; }
          p=$(match_profile); apply "$p"; announce "$p"
          ;;
        event)
          # Called by Hyprland. Serialised, and debounced: one hotplug fires
          # several events.
          exec 9>"$state_dir/lock"; flock -w 20 9 || exit 0
          sleep 0.5
          busy && exit 0
          # A new set of connected screens ends any hand-picked profile.
          sig=$(physical | jq -c '[ .[] | "\(.name) \(.description)" ] | sort')
          if [ "$sig" != "$(cat "$state_dir/connected" 2>/dev/null || true)" ]; then
            printf '%s' "$sig" > "$state_dir/connected"
            rm -f "$state_dir/pinned"
          fi
          p=$(active); apply "$p"; announce "$p"
          ;;
        enable)
          # enable <output> [scale]: bring one output back where the active
          # profile puts it (used by lid-display, display-power, Sunshine).
          out="''${2:?usage: monitor-layout enable <output> [scale]}"
          args=$(plan "$(active)" | jq -r --arg o "$out" '.[] | select(.name == $o and .enabled) | .args')
          [ -n "$args" ] || args="mode = 'preferred', position = 'auto', scale = ''${3:-1}"
          enable_one "$out" "$args"
          ;;
        -h|--help|help)
          echo "usage: monitor-layout [list|status|auto|<profile>]"
          echo "       monitor-layout enable <output> [scale]"
          ;;
        *)
          if ! jq -e --arg p "$cmd" '.profiles | has($p)' "$CFG" >/dev/null; then
            echo "unknown profile '$cmd'; see 'monitor-layout list'" >&2; exit 2
          fi
          busy && { echo "a remote session or server mode owns the displays; try again after" >&2; exit 1; }
          # Pinned until the set of connected screens changes.
          printf '%s' "$cmd" > "$state_dir/pinned"
          apply "$cmd"; announce "$cmd"
          ;;
      esac
    '';
  };

  monitor-enable = pkgs.writeShellScriptBin "monitor-enable" ''
    exec ${monitor-layout}/bin/monitor-layout enable "$@"
  '';
in
{
  inherit monitor-layout monitor-enable;
  monitorEnable = "${monitor-enable}/bin/monitor-enable";
  inherit luaRules luaHooks;
}
