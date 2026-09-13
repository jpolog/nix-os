###############################################################################
# apollo — Declarative disk layout (disko)
#
#   nix run github:nix-community/disko -- --mode disko \
#     --flake /path/to/ecosystem#apollo
#
# ⚠  THIS FILE ONLY EVER TOUCHES THE INTERNAL SSD.
#
#    The device is pinned to its ata- by-id path. The two 8 TB data drives are
#    USB (usb-TerraMas_TDAS-0:0 / -0:1) and can never match an ata- path, so a
#    device-letter shuffle cannot redirect disko at the array.
#
#    The toshiba / ironwolf volume groups are NOT declared here. They already
#    exist, hold all the data, and are mounted read-only-by-declaration in
#    modules/services/homelab/storage.nix. disko must never see them.
#
# Layout:
#   ESP    1 GiB  vfat    /boot
#   root   rest   btrfs   subvolumes, zstd:1, noatime
#
# btrfs subvolumes give filesystem rollback underneath NixOS generation
# rollback — /var can be restored without touching /nix.
###############################################################################
{
  disko.devices = {
    disk = {
      main = {
        type = "disk";
        # Pinned by serial. Never use /dev/sda here.
        device = "/dev/disk/by-id/ata-NGFF_2280_512GB_SSD_20240918101878";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              priority = 1;
              name = "ESP";
              start = "1M";
              end = "1G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };

            root = {
              size = "100%";
              content = {
                type = "btrfs";
                extraArgs = [ "-L" "nixos" "-f" ];

                subvolumes = {
                  "@root" = {
                    mountpoint = "/";
                    mountOptions = [ "compress=zstd:1" "noatime" ];
                  };

                  # No compression on /nix — the store is already deduplicated
                  # and hot-path reads matter more than a few GiB.
                  "@nix" = {
                    mountpoint = "/nix";
                    mountOptions = [ "noatime" ];
                  };

                  "@home" = {
                    mountpoint = "/home";
                    mountOptions = [ "compress=zstd:1" "noatime" ];
                  };

                  # Service state: databases, container layers, logs.
                  "@var" = {
                    mountpoint = "/var";
                    mountOptions = [ "compress=zstd:1" "noatime" ];
                  };

                  # Container storage is excluded from CoW at activation time
                  # (see homelab/storage.nix) — CoW on overlay layers fragments
                  # badly and gains nothing.
                  "@containers" = {
                    mountpoint = "/var/lib/containers";
                    mountOptions = [ "noatime" ];
                  };

                  "@snapshots" = {
                    mountpoint = "/.snapshots";
                    mountOptions = [ "compress=zstd:1" "noatime" ];
                  };

                  # btrfs swapfiles require nodatacow and no compression;
                  # disko handles that for a swap subvolume.
                  "@swap" = {
                    mountpoint = "/.swapvol";
                    swap.swapfile.size = "8G";
                  };
                };
              };
            };
          };
        };
      };
    };
  };

  # 15 GiB RAM, ~40 services: compressed RAM swap absorbs pressure spikes long
  # before the 8 GiB disk swapfile is touched.
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 25;
  };
}
