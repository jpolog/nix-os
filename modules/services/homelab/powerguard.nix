{ config, lib, pkgs, ... }:

###############################################################################
# apollo — powerguard
#
# Mains-loss detection for a UPS with no signalling. The router sits on mains
# (deliberately, for this purpose) while apollo sits on the UPS; when the
# router stops answering, the mains are gone.
#
# ─ Arming latch ──────────────────────────────────────────────────────────────
# /run is tmpfs, so the armed flag clears on every boot. powerguard does
# nothing until it has reached BOTH the router and an external host since that
# boot. A network that has never worked cannot be evidence of a power cut — so
# booting into a broken network config leaves the server safely up to debug.
#
# The external host arms but never triggers: an ISP outage makes it
# unreachable while the router stays up on mains, and that is not a power cut.
#
# ─ Shutdown ─────────────────────────────────────────────────────────────────
# Not a bare poweroff. The TDAS enclosure does not reliably pass the head-park
# command — the IronWolf already carries 255 emergency retracts against 14
# power cycles. Parking the heads before the battery dies is the entire point.
###############################################################################

let
  cfg = config.services.homelab.powerguard;

  notifyBin = "/run/current-system/sw/bin/notify";

  checkScript = pkgs.writeShellScript "powerguard-check" ''
    set -u
    STATE=/run/powerguard.fails
    INHIBIT=/run/powerguard.inhibit
    ARMED=/run/powerguard.armed

    notify() {
      [ -x ${notifyBin} ] && ${notifyBin} "$@" \
        || ${pkgs.util-linux}/bin/logger -t powerguard "$1 ''${2:-}"
    }

    # --- inhibit, with expiry so a forgotten "off" cannot silently disable it
    if [ -f "$INHIBIT" ]; then
      until=$(cat "$INHIBIT" 2>/dev/null || echo 0)
      if [ "$until" = "0" ] || [ "$(date +%s)" -lt "$until" ]; then
        echo 0 > "$STATE"; exit 0
      fi
      rm -f "$INHIBIT"
      notify "🔌 powerguard re-armed" "inhibit expired" default electric_plug
    fi

    # --- arming latch
    if [ ! -f "$ARMED" ]; then
      lan_ok=0
      for host in ${lib.concatStringsSep " " cfg.canaries}; do
        ${pkgs.iputils}/bin/ping -c1 -W2 "$host" >/dev/null 2>&1 && { lan_ok=1; break; }
      done
      ext_ok=0
      ${pkgs.iputils}/bin/ping -c1 -W2 ${cfg.externalCanary} >/dev/null 2>&1 && ext_ok=1

      if [ "$lan_ok" -eq 1 ] && [ "$ext_ok" -eq 1 ]; then
        date +%s > "$ARMED"
        notify "🔌 powerguard armed" \
          "router and ${cfg.externalCanary} both reachable — auto-shutdown active" \
          low electric_plug
      fi
      echo 0 > "$STATE"; exit 0
    fi

    # --- probe: ANY LAN canary answering means mains is up
    alive=0
    for host in ${lib.concatStringsSep " " cfg.canaries}; do
      ${pkgs.iputils}/bin/ping -c1 -W2 "$host" >/dev/null 2>&1 && { alive=1; break; }
    done

    fails=$(cat "$STATE" 2>/dev/null || echo 0)

    if [ "$alive" -eq 1 ]; then
      if [ "$fails" -gt 0 ]; then
        notify "🟢 canaries back" "recovered after $fails failed checks — no action taken" \
          default electric_plug
      fi
      echo 0 > "$STATE"; exit 0
    fi

    fails=$((fails + 1)); echo "$fails" > "$STATE"

    # Uptime stands in for battery state: a machine that booted recently
    # probably booted BECAUSE of an outage, so the UPS behind it is still
    # recharging and the normal budget no longer fits. React faster.
    uptime_s=$(cut -d. -f1 /proc/uptime)
    if [ "$uptime_s" -lt ${toString cfg.rechargeSeconds} ]; then
      THRESHOLD=${toString cfg.failThresholdRecharging}
      MODE="recharging (uptime ''${uptime_s}s) — reduced UPS runtime assumed"
    else
      THRESHOLD=${toString cfg.failThreshold}
      MODE="normal"
    fi

    if [ "$fails" -eq 1 ]; then
      # If the router is also the switch, losing its power drops our carrier
      # too — so NO-CARRIER alongside unreachable canaries is a much stronger
      # mains-loss signal than a router that merely stopped answering.
      if ${pkgs.iproute2}/bin/ip -br link show ${cfg.interface} 2>/dev/null | grep -q LOWER_UP; then
        hint="link is UP — router not answering but the switch is alive. More likely a router fault than a power cut."
      else
        hint="link is DOWN (no carrier) — consistent with the router losing power."
      fi
      notify "⚠️ all canaries unreachable" \
        "$hint

    Mode: $MODE
    Shutdown at $THRESHOLD consecutive checks (~$((THRESHOLD * ${toString cfg.intervalSeconds}))s from the first).
    To cancel: sudo powerguard off 2h" \
        high warning
    fi

    [ "$fails" -lt "$THRESHOLD" ] && exit 0

    ${lib.optionalString cfg.dryRun ''
      notify "🧪 powerguard WOULD shut down now" \
        "$fails consecutive failures. dryRun is enabled, so nothing happened." \
        high test_tube
      echo 0 > "$STATE"; exit 0
    ''}

    notify "🔴 MAINS LOSS — shutting down apollo" \
      "$fails consecutive canary failures. Graceful shutdown starting." \
      urgent rotating_light
    sleep 5
    ${shutdownScript}
  '';

  shutdownScript = pkgs.writeShellScript "powerguard-shutdown" ''
    set -u
    log() { ${pkgs.util-linux}/bin/logger -t powerguard "$*"; }

    # Bounded hard at 30s. Postgres is crash-safe via WAL, so a killed
    # database replays on next start — losing the array to an unclean
    # power-off is much worse than an ungraceful container stop.
    log "stopping containers (30s budget)"
    timeout 30 ${pkgs.podman}/bin/podman stop --all -t 20 2>/dev/null || true

    log "syncing"
    sync

    log "unmounting array"
    for m in /library /pool/toshiba /pool/ironwolf /data-replica /data; do
      ${pkgs.util-linux}/bin/umount "$m" 2>/dev/null && log "unmounted $m" || log "could not unmount $m"
    done

    # The whole reason for shutting down early rather than riding the battery
    # to zero: park the heads deliberately instead of letting the enclosure
    # fail to do it.
    log "parking heads"
    for d in ${lib.concatStringsSep " " cfg.parkDevices}; do
      ${pkgs.smartmontools}/bin/smartctl -d sat -s standby,now "$d" >/dev/null 2>&1 && log "parked $d"
    done
    sleep 5

    log "powering off"
    ${pkgs.systemd}/bin/systemctl poweroff
  '';

  powerguardCli = pkgs.writeShellScriptBin "powerguard" ''
    set -u
    INHIBIT=/run/powerguard.inhibit
    STATE=/run/powerguard.fails
    ARMED=/run/powerguard.armed

    case "''${1:-status}" in
      off)
        d="''${2:-2h}"
        case "$d" in
          *h) secs=$(( ''${d%h} * 3600 )) ;;
          *m) secs=$(( ''${d%m} * 60 )) ;;
          forever) secs=0 ;;
          *)  secs="$d" ;;
        esac
        if [ "$secs" = "0" ]; then echo 0 > "$INHIBIT"; echo "powerguard DISABLED indefinitely"
        else echo $(( $(date +%s) + secs )) > "$INHIBIT"
             echo "powerguard disabled until $(date -d "@$(cat $INHIBIT)" '+%F %T')"; fi
        [ -x ${notifyBin} ] && ${notifyBin} "🔇 powerguard disabled" "for $d" default mute
        ;;
      on)
        rm -f "$INHIBIT"; echo 0 > "$STATE"; echo "powerguard ARMED"
        [ -x ${notifyBin} ] && ${notifyBin} "🔌 powerguard armed" "auto-shutdown active" default electric_plug
        ;;
      test)
        echo "LAN canaries (trigger detection):"
        for h in ${lib.concatStringsSep " " cfg.canaries}; do
          if ${pkgs.iputils}/bin/ping -c1 -W2 "$h" >/dev/null 2>&1; then echo "  $h  REACHABLE"; else echo "  $h  UNREACHABLE"; fi
        done
        echo "external canary (arming only):"
        if ${pkgs.iputils}/bin/ping -c1 -W2 ${cfg.externalCanary} >/dev/null 2>&1; then
          echo "  ${cfg.externalCanary}  REACHABLE"; else echo "  ${cfg.externalCanary}  UNREACHABLE"; fi
        ;;
      *)
        echo "threshold : ${toString cfg.failThreshold} consecutive failures (~${toString (cfg.failThreshold * cfg.intervalSeconds)}s)"
        echo "dry-run   : ${if cfg.dryRun then "yes" else "no"}"
        echo "failures  : $(cat "$STATE" 2>/dev/null || echo 0)"
        if [ -f "$ARMED" ]; then
          echo "armed     : YES (since $(date -d "@$(cat $ARMED)" '+%F %T'))"
        else
          echo "armed     : NO — network has not been fully reachable since boot,"
          echo "            so auto-shutdown cannot trigger. Safe to debug."
        fi
        if [ -f "$INHIBIT" ]; then
          u=$(cat "$INHIBIT")
          [ "$u" = "0" ] && echo "state     : DISABLED (indefinitely)" \
                         || echo "state     : DISABLED until $(date -d "@$u" '+%F %T')"
        else
          echo "state     : active"
        fi
        ;;
    esac
  '';
in
{
  options.services.homelab.powerguard = {
    enable = lib.mkEnableOption "mains-loss detection via network canaries";

    canaries = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "172.20.0.1" ];
      description = ''
        Hosts that MUST be on mains power, never on the UPS. A canary sharing
        the UPS survives the outage and the whole mechanism is useless.
        Two on different devices is materially better than one: with a single
        canary, a router firmware reboot is indistinguishable from a power cut.
      '';
    };

    externalCanary = lib.mkOption {
      type = lib.types.str;
      default = "1.1.1.1";
      description = "Used only to arm powerguard after boot, never to trigger it.";
    };

    interface = lib.mkOption {
      type = lib.types.str;
      default = "enp1s0";
      description = "Interface used for the link-state hint in alerts.";
    };

    failThreshold = lib.mkOption {
      type = lib.types.int;
      default = 4;
      description = ''
        Consecutive failed checks before declaring mains loss. At 20s intervals,
        4 = 80 seconds of sustained unreachability.

        Budget against a measured ~6 minute UPS runtime (360s):
          detection 80s, notify 5s, containers 30s, sync+unmount ~40s,
          park 10s, poweroff ~20s = ~185s, leaving ~3 minutes of margin.

        Chosen low deliberately. The failure modes are not symmetric: a false
        positive costs a clean head-parked shutdown you simply undo, while
        detecting late means the battery dies mid-shutdown and the drives take
        another emergency retract — the exact outcome this prevents.
      '';
    };

    intervalSeconds = lib.mkOption {
      type = lib.types.int;
      default = 20;
      description = "Seconds between checks.";
    };

    rechargeSeconds = lib.mkOption {
      type = lib.types.int;
      default = 7200;
      description = ''
        Seconds after boot during which reduced UPS runtime is assumed. A small
        UPS takes hours, not minutes, to recover from a discharge, and a machine
        that booted recently most likely booted because of an outage.
      '';
    };

    failThresholdRecharging = lib.mkOption {
      type = lib.types.int;
      default = 2;
      description = ''
        Threshold used inside the recharge window. Lower than normal: trades a
        higher false-positive rate for a shutdown that can finish on a
        half-charged battery. A false positive is still a clean, head-parked
        shutdown.
      '';
    };

    dryRun = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Notify what would happen, but never actually power off.";
    };

    parkDevices = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "/dev/disk/by-id/usb-TerraMas_TDAS-0:0"
        "/dev/disk/by-id/usb-TerraMas_TDAS-0:1"
      ];
      description = "Disks to park explicitly before powering off.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ powerguardCli ];

    systemd.services.powerguard = {
      description = "Check mains canaries";
      after = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${checkScript}";
      };
    };

    systemd.timers.powerguard = {
      description = "Mains canary check every ${toString cfg.intervalSeconds}s";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "2min";
        OnUnitActiveSec = "${toString cfg.intervalSeconds}s";
        AccuracySec = "1s";
      };
    };
  };
}
