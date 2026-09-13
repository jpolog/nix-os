###############################################################################
# apollo — Hardware
#
#   Intel N100 (4 cores, no SMT, Alder Lake-N)   15 GiB RAM
#   512 GB SATA M.2 SSD  (ata-NGFF_2280_512GB_SSD_20240918101878)
#   TerraMaster TDAS enclosure, 2 × 8 TB over USB 3 (uas)
#
# File systems are NOT declared here:
#   • SSD  → hosts/apollo/disko.nix
#   • DAS  → modules/services/homelab/storage.nix
#
# So this file never needs regenerating after a reinstall.
###############################################################################
{ config, lib, pkgs, modulesPath, ... }:

{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  # ahci  — the M.2 SSD is SATA, not NVMe
  # uas   — the TDAS enclosure uses USB Attached SCSI, materially faster than
  #         plain usb_storage (bulk-only transport)
  boot.initrd.availableKernelModules = [
    "xhci_pci" "ahci" "nvme" "usb_storage" "uas" "usbhid" "sd_mod"
  ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ "kvm-intel" ];
  boot.extraModulePackages = [ ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;

  # The USB bridge mishandles queued TRIM/UNMAP on some TerraMaster firmware.
  # Harmless on spinning disks, and avoids a class of enclosure resets.
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="scsi_disk", \
      ATTR{provisioning_mode}=="unmap", ATTR{provisioning_mode}="full"
  '';

  networking.useDHCP = lib.mkDefault true;

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
