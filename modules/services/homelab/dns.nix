{ config, lib, pkgs, ... }:

###############################################################################
# apollo — DNS (Technitium)
#
# Replaces the pi-hole container. Technitium does everything pi-hole does
# (blocklists, per-client rules, query logs) and adds what pi-hole cannot:
# authoritative zones for the homelab, DNS-over-TLS/HTTPS upstreams, and
# split-horizon views — from one admin UI with a proper API.
#
# DHCP stays on the router, deliberately. apollo gets rebooted for storage
# maintenance; a DHCP outage silently denies addresses to any device rejoining
# wifi, whereas a DNS outage is immediately visible and survivable. Technitium
# *can* serve DHCP — only move it here if the router refuses to advertise a
# custom DNS server, which is the one case that justifies the dependency.
#
# Do NOT advertise a public resolver as secondary alongside apollo: clients
# query resolvers opportunistically, not in order, so roughly half of all
# lookups would bypass the blocklists and it would look like flaky filtering.
#
# Disabled by default: it binds :53, which collides with the running pi-hole.
# Flip `services.homelab.dns.enable = true` on the NixOS host.
###############################################################################

let
  cfg = config.services.homelab.dns;
in
{
  options.services.homelab.dns = {
    enable = lib.mkEnableOption "Technitium DNS server (replaces pi-hole)";

    lanAddress = lib.mkOption {
      type = lib.types.str;
      default = "192.168.1.10";
      description = "LAN address clients point at for DNS.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Technitium owns port 53. systemd-resolved's stub listener also wants it,
    # so the stub is disabled while resolved stays as the local API.
    services.resolved = {
      enable = true;
      extraConfig = ''
        DNSStubListener=no
      '';
    };

    services.technitium-dns-server = {
      enable = true;
      openFirewall = true;
      # Admin UI. Keep it off the LAN — reach it over Tailscale.
      # firewallUDPPorts/TCPPorts are handled by openFirewall.
    };

    # The admin UI should not be world-reachable; DNS itself must be.
    networking.firewall = {
      allowedTCPPorts = [ 53 ];
      allowedUDPPorts = [ 53 ];
      # 5380 = Technitium web console, Tailscale interface only.
      interfaces."tailscale0".allowedTCPPorts = [ 5380 ];
    };

    # This host must not resolve through itself before Technitium is up, or
    # boot-time name resolution deadlocks.
    networking.nameservers = [ "127.0.0.1" "1.1.1.1" ];

    # Technitium's config and zone data.
    systemd.tmpfiles.rules = [
      "d /var/lib/technitium-dns-server 0750 technitium-dns-server technitium-dns-server -"
    ];

    # Alert if DNS dies — every other service depends on it.
    systemd.services.technitium-dns-server.onFailure =
      lib.mkAfter [ "notify-failure@technitium-dns-server.service" ];
  };
}
