{ config, pkgs, lib, ... }:

{
  # Enable systemd-resolved for robust DNS management
  services.resolved = {
    enable = true;
  };

  # NetworkManager for easy WiFi management
  networking = {
    networkmanager = {
      enable = true;
      # Configure NetworkManager to use systemd-resolved
      dns = "systemd-resolved";
      wifi.powersave = true;
      plugins = with pkgs; [ networkmanager-openconnect ];
    };
    
    # Firewall
    firewall = {
      enable = true;
      allowPing = true;
      # Add ports as needed
      allowedTCPPorts = [ ];
      allowedUDPPorts = [ config.services.tailscale.port ]; # Allow Tailscale UDP port
      
      # Trust tailscale interface
      trustedInterfaces = [ "tailscale0" ];
    };
  };
  
  # Enable Tailscale service
  services.tailscale = {
    enable = true;
    # Baseline for laptops/desktops; the homelab profile raises this to
    # "server" (subnet router + exit node), so it must be overridable.
    useRoutingFeatures = lib.mkDefault "client";
    
    # Automatically authenticate using the key from secrets
    authKeyFile = config.sops.secrets.tailscale_key.path;
    extraUpFlags = [
      "--operator=${config.users.users.jpolo.name}" # Allow user to control tailscale
      "--ssh" # Enable Tailscale SSH
    ];
  };

  # Network tools
  environment.systemPackages = with pkgs; [
    networkmanager
    networkmanagerapplet
    wireguard-tools
    openresolv
    tailscale
  ];
}
