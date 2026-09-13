{ config, lib, pkgs, ... }:

###############################################################################
# apollo — Storage (post-migration, two-disk layout)
#
#   toshiba  (TOSHIBA MN10ADA800S, 66E2A02NFNHL, 7200rpm)  — primary
#   ironwolf (Seagate ST8000VN002, ZPV0SWLP,     5400rpm)  — replica + branch
#
#   /data            btrfs   toshiba/data    subvolumes, compressed, snapshotted
#   /data-replica    btrfs   ironwolf/data   btrbk receive target
#   /pool/toshiba    ext4    toshiba/media   mergerfs branch
#   /pool/ironwolf   ext4    ironwolf/media  mergerfs branch
#   /library         fuse    mergerfs        what every service actually uses
#
# Both disks live in one USB enclosure, so every mount is `nofail` — a
# disconnected enclosure at boot must degrade, never drop to an emergency
# shell.
###############################################################################
let
  # btrfs on LVM: addressed by filesystem UUID, which survives device-letter
  # churn and enclosure re-enumeration.
  dataUUID     = "736b200e-d874-4742-9dda-b10f30dbfa67";  # toshiba/data
  replicaUUID  = "fbc26e76-a08c-41f9-b20a-933895b86d94";  # ironwolf/data
  mediaTosUUID = "2a297f07-e8aa-436a-8fe1-7540d4c1a0fc";  # toshiba/media
  mediaIroUUID = "d156814c-f76c-471e-940c-b9f0b73c6033";  # ironwolf/media

  btrfsOpts = subvol: [
    "subvol=${subvol}"
    "compress=zstd:1"
    "noatime"
    "nofail"
    "x-systemd.device-timeout=30s"
  ];

  ext4Opts = [ "noatime" "nofail" "x-systemd.device-timeout=30s" ];
in
{
  # ---------------------------------------------------------------------------
  # Primary data — btrfs subvolumes
  #
  # Named by what survives an application swap: portable content by content
  # (@notes, @books, @archive), application-owned stores by application
  # (@immich, @nextcloud, @paperless).
  # ---------------------------------------------------------------------------
  fileSystems = {
    "/data" = {
      device = "/dev/disk/by-uuid/${dataUUID}";
      fsType = "btrfs";
      options = btrfsOpts "/";
    };

    "/data-replica" = {
      device = "/dev/disk/by-uuid/${replicaUUID}";
      fsType = "btrfs";
      # Mounted READ-WRITE: `btrfs receive` must write to the filesystem.
      # The subvolumes it creates are read-only on their own — that is what
      # protects the replica, not a read-only mount.
      options = [ "noatime" "nofail" "x-systemd.device-timeout=30s" ];
    };

    # -------------------------------------------------------------------------
    # Media branches — plumbing. Nothing but mergerfs and rebalance commands
    # should ever reference these paths.
    # -------------------------------------------------------------------------
    "/pool/toshiba" = {
      device = "/dev/disk/by-uuid/${mediaTosUUID}";
      fsType = "ext4";
      options = ext4Opts;
    };

    "/pool/ironwolf" = {
      device = "/dev/disk/by-uuid/${mediaIroUUID}";
      fsType = "ext4";
      options = ext4Opts;
    };

    # -------------------------------------------------------------------------
    # Merged media pool — the only media path services should know about.
    #
    # category.create=epmfs → "existing path, most free space": a new episode
    # lands on the branch already holding that series, so series stay whole;
    # genuinely new libraries go to whichever disk has more room. That keeps
    # the branches balancing themselves without manual intervention.
    # -------------------------------------------------------------------------
    "/library" = {
      device = "/pool/toshiba:/pool/ironwolf";
      fsType = "fuse.mergerfs";
      options = [
        "defaults"
        "allow_other"
        "use_ino"
        "cache.files=partial"
        "dropcacheonclose=true"
        "category.create=epmfs"
        "moveonenospc=true"
        "minfreespace=50G"
        "nofail"
        "x-systemd.requires=/pool/toshiba"
        "x-systemd.requires=/pool/ironwolf"
      ];
    };

    # -------------------------------------------------------------------------
    # Nextcloud AIO workaround.
    #
    # AIO records NEXTCLOUD_DATADIR in the mastercontainer's own config volume
    # at first install and ignores the environment variable afterwards — the
    # value cannot be changed. So the old path is bound onto the real data.
    # AIO never learns anything moved.
    # -------------------------------------------------------------------------
    "/mnt/das1/nextcloud_data" = {
      device = "/data/@nextcloud";
      fsType = "none";
      options = [ "bind" "nofail" "x-systemd.requires=/data" ];
    };
  };

  # mergerfs must be present for the /library mount unit to succeed.
  environment.systemPackages = with pkgs; [
    mergerfs
    mergerfs-tools
    btrbk
    lvm2
    smartmontools
    hdparm
  ];

  # ---------------------------------------------------------------------------
  # Container storage: disable copy-on-write.
  #
  # Overlay layers rewritten in place fragment badly under CoW and gain nothing
  # from it. Must be applied while the directory is still empty.
  # ---------------------------------------------------------------------------
  systemd.tmpfiles.rules = [
    "d /var/lib/containers 0755 root root -"
    "h /var/lib/containers - - - - +C"

    # mergerfs branch roots — mergerfs needs both to exist before mounting.
    "d /pool/toshiba  0755 root root -"
    "d /pool/ironwolf 0755 root root -"
    "d /library       0755 root root -"

    # AIO bind target.
    "d /mnt/das1/nextcloud_data 0750 www-data www-data -"
  ];

  # ---------------------------------------------------------------------------
  # SMART monitoring.
  #
  # This enclosure needs `-d sat` for passthrough; without it smartd sees
  # nothing. Serial-pinned so a device-letter shuffle can't silently monitor
  # the wrong disk.
  # ---------------------------------------------------------------------------
  services.smartd = {
    enable = true;
    autodetect = false;
    devices = [
      { device = "/dev/disk/by-id/usb-TerraMas_TDAS-0:0"; options = "-d sat -a -o on -S on -s (S/../.././02|L/../01/./03)"; }
      { device = "/dev/disk/by-id/usb-TerraMas_TDAS-0:1"; options = "-d sat -a -o on -S on -s (S/../.././02|L/../01/./03)"; }
      { device = "/dev/disk/by-id/ata-NGFF_2280_512GB_SSD_20240918101878"; options = "-a -o on -S on"; }
    ];
  };

  # Monthly scrub of the two btrfs filesystems — the only thing that surfaces
  # bit rot before you discover it during a restore.
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/data" "/data-replica" ];
  };
}
