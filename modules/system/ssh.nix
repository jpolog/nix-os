{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.modules.system.ssh;
in
{
  options.modules.system.ssh = {
    enable = mkEnableOption "SSH server" // { default = true; };
  };

  config = mkIf cfg.enable {
    # SSH Server
    services.openssh = {
      enable = true;
      # Baseline defaults only -- mkDefault throughout so the server profile and
      # the homelab modules can tighten them without a conflicting definition.
      settings = {
        PermitRootLogin = lib.mkDefault "yes";
        PasswordAuthentication = lib.mkDefault true;
        PubkeyAuthentication = lib.mkDefault true;
      };
    };

    # SSH and SFTP packages
    environment.systemPackages = with pkgs; [
      openssh
      sshfs
    ];

    # Open SSH port in firewall
    networking.firewall.allowedTCPPorts = [ 22 ];
  };
}
