{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/services/homelab
  ];

  # ============================================================================
  # System Identity
  # ============================================================================
  networking.hostName = "apollo";
  system.stateVersion = "24.11"; # DO NOT CHANGE after first install

  # ============================================================================
  # Profiles
  # ============================================================================
  profiles.base.enable = true;
  profiles.homelab.enable = true;
  profiles.desktop.enable = false; # Headless

  # ============================================================================
  # Networking
  # ============================================================================
  networking.networkmanager.enable = true;

  # Wake-on-LAN. The BIOS is set to stay OFF after mains loss — deliberately,
  # so the machine never boots onto a half-charged UPS. Recovery instead comes
  # from the mains-powered Pi canary, which boots when power returns, waits for
  # the UPS to recharge, then sends the magic packet. That gives the delayed
  # restart the BIOS cannot.
  networking.interfaces.enp1s0.wakeOnLan.enable = true;

  # ============================================================================
  # Power
  # ============================================================================
  # The UPS has no signalling, so mains loss is inferred from the router, which
  # sits on mains deliberately for this purpose. See powerguard.nix for the
  # arming latch that keeps a broken-network boot from triggering a shutdown.
  services.homelab.powerguard = {
    enable = true;
    canaries = [ "172.20.0.1" "172.20.0.53" ]; # router + hermes (both on mains)
    interface = "enp1s0";
  };

  # ============================================================================
  # DNS — Technitium, replacing pi-hole. Off until the reinstall; it binds :53.
  # ============================================================================
  services.homelab.dns.enable = false;
}