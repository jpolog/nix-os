{ config, lib, pkgs, ... }:

###############################################################################
# apollo — Notifications
#
# One bus, many producers. Everything that needs to reach the phone publishes
# to a local ntfy topic; nothing else has to know how notifications work.
#
#   systemd unit failure ─┐
#   smartd (SMART)        │
#   container watchdog    ├─→ ntfy ─→ phone
#   btrbk / btrfs scrub   │
#   Grafana alerts      ──┘
#
# ─ Parity with the Ubuntu install ────────────────────────────────────────────
# ntfy stays an OCI container using the SAME server.yml and the SAME state
# directories on /data/@appdata/ntfy. Its user database — and therefore the
# publishing token — lives on the array, so it survives the reinstall and the
# scripts below keep working with no re-issuing.
#
# The scripts read /etc/apollo-notify.conf, exactly as on Ubuntu, so `notify`
# and `notify-run` behave identically on both systems.
###############################################################################

let
  alertTopic = "apollo-alerts";
  taskTopic  = "apollo-tasks";
  ntfyUrl    = "http://127.0.0.1:8090";
  conf       = "/etc/apollo-notify.conf";

  notify = pkgs.writeShellScriptBin "notify" ''
    # notify <title> [body] [priority] [tags]
    #   priority: min|low|default|high|urgent   (urgent bypasses Do Not Disturb)
    #   tags:     comma-separated, rendered as emoji by the phone app
    set -u
    . ${conf}
    topic="''${NTFY_TOPIC:-$ALERT_TOPIC}"
    ${pkgs.curl}/bin/curl -fsS --max-time 10 \
      -H "Authorization: Bearer $NTFY_TOKEN" \
      -H "Title: ''${1:-apollo}" \
      -H "Priority: ''${3:-default}" \
      -H "Tags: ''${4:-computer}" \
      -d "''${2:-}" \
      "$NTFY_URL/$topic" >/dev/null \
      || ${pkgs.util-linux}/bin/logger -t notify "failed to publish: ''${1:-}"
  '';

  notify-run = pkgs.writeShellScriptBin "notify-run" ''
    # notify-run <command...> — run it, time it, report how it ended.
    set -u
    . ${conf}
    start=$(date +%s)
    "$@"; rc=$?
    dur=$(( $(date +%s) - start ))
    printf -v hms '%02d:%02d:%02d' $((dur/3600)) $((dur%3600/60)) $((dur%60))
    if [ $rc -eq 0 ]; then
      NTFY_TOPIC="$TASK_TOPIC" ${notify}/bin/notify \
        "✅ $1 finished" "took $hms" default white_check_mark
    else
      NTFY_TOPIC="$TASK_TOPIC" ${notify}/bin/notify \
        "❌ $1 failed (exit $rc)" "after $hms" high x
    fi
    exit $rc
  '';

  smartd-notify = pkgs.writeShellScriptBin "smartd-notify" ''
    set -u
    ${notify}/bin/notify \
      "💽 SMART: ''${SMARTD_FAILTYPE:-problem}" \
      "''${SMARTD_DEVICESTRING:-unknown device}
    ''${SMARTD_MESSAGE:-}" \
      urgent "floppy_disk,warning"
  '';

  # Containers that are unhealthy, or exited non-zero without being stopped on
  # purpose. The state file stops the same fault re-notifying every 10 minutes.
  container-watchdog = pkgs.writeShellScriptBin "container-health-notify" ''
    set -u
    STATE=/var/lib/apollo-notify/containers.state
    mkdir -p "$(dirname "$STATE")"; touch "$STATE"
    now=$(mktemp)
    ${pkgs.podman}/bin/podman ps -a --format '{{.Names}}\t{{.Status}}' 2>/dev/null \
      | while IFS=$'\t' read -r name status; do
          case "$status" in
            *unhealthy*)  echo -e "$name\tunhealthy\t$status" ;;
            *"Exited ("*) code=''${status#*Exited (}; code=''${code%%)*}
                          [ "$code" != "0" ] && echo -e "$name\texited\t$status" ;;
          esac
        done > "$now"
    ${pkgs.coreutils}/bin/comm -13 "$STATE" <(sort "$now") \
      | while IFS=$'\t' read -r name kind status; do
          [ -n "''${name:-}" ] || continue
          ${notify}/bin/notify "🐳 $name $kind" "$status" high "whale,warning"
        done
    sort "$now" > "$STATE"; rm -f "$now"
  '';
in
lib.mkMerge [
{
  environment.systemPackages = [ notify notify-run smartd-notify pkgs.curl ];

  # ---------------------------------------------------------------------------
  # Config file — same path and same variable names as the Ubuntu install.
  # The token is a secret, so sops templates it in at activation.
  # ---------------------------------------------------------------------------
  sops.secrets.ntfy-token = { };

  sops.templates."apollo-notify.conf" = {
    path = conf;
    mode = "0600";
    content = ''
      NTFY_URL="${ntfyUrl}"
      NTFY_TOKEN="${config.sops.placeholder.ntfy-token}"
      ALERT_TOPIC="${alertTopic}"
      TASK_TOPIC="${taskTopic}"
    '';
  };

  # ---------------------------------------------------------------------------
  # ntfy — same image, same server.yml, same state on /data. The user database
  # carries over from Ubuntu, so the existing token keeps working.
  # ---------------------------------------------------------------------------
  virtualisation.oci-containers.containers.ntfy = {
    image = "docker.io/binwiederhier/ntfy:latest";
    cmd = [ "serve" ];
    user = "1000:1000";
    environment.TZ = "Europe/Madrid";
    ports = [ "8090:80" ];
    volumes = [
      "/data/@appdata/ntfy/server.yml:/etc/ntfy/server.yml:ro"
      "/data/@appdata/ntfy/cache:/var/cache/ntfy"
      "/data/@appdata/ntfy/lib:/var/lib/ntfy"
    ];
  };

  # ---------------------------------------------------------------------------
  # Any unit can report its own failure, with the last log lines attached.
  # ---------------------------------------------------------------------------
  systemd.services."notify-failure@" = {
    description = "Push %i failure to ntfy";
    serviceConfig.Type = "oneshot";
    scriptArgs = "%i";
    script = ''
      unit="$1"
      lines=$(${pkgs.systemd}/bin/journalctl -u "$unit" -n 15 --no-pager -o cat 2>/dev/null || true)
      ${notify}/bin/notify "🔴 $unit failed on apollo" "$lines" high rotating_light
    '';
  };


  # ---------------------------------------------------------------------------
  # SMART → ntfy. smartd's own -m flag needs a mail transport; this skips mail.
  # Device lines are serial-pinned with SAT passthrough in storage.nix.
  # ---------------------------------------------------------------------------
  services.smartd.notifications.wall.enable = false;
  services.smartd.defaults.monitored =
    "-a -o on -S on -s (S/../.././02|L/../01/./03) -M exec ${smartd-notify}/bin/smartd-notify";

  # ---------------------------------------------------------------------------
  # Container watchdog
  # ---------------------------------------------------------------------------
  systemd.services.container-health-notify = {
    description = "Check container health and notify";
    after = [ "podman.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${container-watchdog}/bin/container-health-notify";
    };
  };

  systemd.timers.container-health-notify = {
    description = "Container health check every 10 minutes";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "5min";
      OnUnitActiveSec = "10min";
    };
  };

  # ---------------------------------------------------------------------------
  # Boot notice — proves the whole chain works after every reboot, and tells
  # you whether the array came back.
  # ---------------------------------------------------------------------------
  systemd.services.notify-boot = {
    description = "Announce apollo boot";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" "podman-ntfy.service" ];
    wants = [ "network-online.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      mounts=$(${pkgs.util-linux}/bin/findmnt -no TARGET \
        /data /data-replica /pool/toshiba /pool/ironwolf /library 2>/dev/null \
        | tr '\n' ' ')
      ${notify}/bin/notify "🟢 apollo is up" \
        "mounted: ''${mounts:-NONE — check the enclosure}" low green_circle
    '';
  };

  # ---------------------------------------------------------------------------
  # Grafana → ntfy.
  #
  # Grafana's unified alerting replaces Alertmanager: one less service, and the
  # rules live beside the dashboards that show them. Your Prometheus already
  # has HighMemoryUsage / HighDiskUsage rules that currently fire into nothing.
  # ---------------------------------------------------------------------------
  services.grafana.provision.alerting.contactPoints.settings = {
    apiVersion = 1;
    contactPoints = [{
      orgId = 1;
      name = "ntfy";
      receivers = [{
        uid = "ntfy-alerts";
        type = "webhook";
        settings = {
          url = "${ntfyUrl}/${alertTopic}";
          httpMethod = "POST";
          title = "{{ .CommonLabels.alertname }}";
          message = "{{ range .Alerts }}{{ .Annotations.summary }}\n{{ end }}";
        };
      }];
    }];
  };}

# Failure notifications for a deliberately short list of units. A blanket rule
# across every unit turns transient noise into phone buzzes, and then you stop
# reading them. Kept as a separate mkMerge element because the keys are dynamic:
# the attrset above sets systemd.services.<name> by dotted path, and Nix rejects
# a dotted path and a whole-attribute assignment for the same key.
{
  systemd.services = lib.genAttrs [
    "btrbk-apollo"
    "btrfs-scrub-data"
    "btrfs-scrub-data-replica"
    "smartd"
    "postgresql"
    "podman-ntfy"
    "tailscaled"
    "sshd"
  ] (name: { onFailure = lib.mkAfter [ "notify-failure@${name}.service" ]; });
}
]
