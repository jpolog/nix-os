{
  lib,
  pkgs,
  inputs,
  modulesPath,
  ...
}:
###############################################################################
# hermes — Raspberry Pi 3 B+ on mains power, next to apollo on the same switch
#
#   1. DNS for the LAN: AdGuard Home (ad/tracker blocking, DoH upstreams).
#      Lives here, not on apollo, because apollo is rebooted for maintenance
#      and is shut down by powerguard during outages; DNS must survive both.
#      AdGuard rather than Technitium: Go binary, ~50 MB RAM vs .NET's
#      300-400 MB, which matters on 1 GB.
#   2. Mains canary for apollo:
#      - apollo's powerguard pings hermes (with the router) to tell a power
#        cut from a router reboot;
#      - when power returns hermes boots, waits for the UPS to recharge, then
#        wakes apollo with a magic packet (apollo's BIOS stays OFF on purpose).
#
# Deliberately lean: none of the shared desktop/home-manager modules. 1 GB of
# RAM cannot evaluate the flake, so hermes is built on ares and pushed:
#   just hermes-deploy
# First install: docs/Hermes.md.
###############################################################################
let
  lan = {
    # The 3 B+ ethernet sits on USB (lan78xx); its "predictable" name is a
    # USB path, so use the classic one instead.
    interface = "eth0";
    address = "172.20.0.53";
    prefixLength = 24;
    gateway = "172.20.0.1";
  };

  apollo = {
    mac = "e8:ff:1e:d6:83:a2";
    ip = "172.20.0.43";
  };
  upsRechargeMinutes = 30;

  sshKeys = [
    # jpolo@ares
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHvS30dU0wZ1lVSmUJquVK58gqrnGQ96H7Cek8XNh/8m"
  ];
in {
  imports = ["${modulesPath}/installer/sd-card/sd-image-aarch64.nix"];

  networking.hostName = "hermes";
  system.stateVersion = "26.11"; # DO NOT CHANGE after first install
  nixpkgs.hostPlatform = "aarch64-linux";

  # ==========================================================================
  # Boot / hardware
  # ==========================================================================
  # The image goes on a USB stick: the 3 B+ boots from USB with no SD card.
  sdImage.compressImage = false;

  # 1 GB RAM: compressed swap in RAM, and keep journald small (USB flash)
  zramSwap = {
    enable = true;
    memoryPercent = 50;
  };
  services.journald.settings.Journal = {
    SystemMaxUse = "100M";
    Storage = "persistent";
    SyncIntervalSec = "15s"; # keep the log on disk if power is pulled
  };
  documentation.enable = false;
  hardware.enableRedistributableFirmware = true;

  # Headless and wired: drop what the first boots hung on. The journal of
  # every boot so far ends ~25 s in, right after udev loads drivers, with
  # no ethernet driver bound. Wi-Fi, Bluetooth and the GPU driver are the
  # usual Pi 3 suspects (and draw power); ZFS just costs RAM.
  boot.blacklistedKernelModules = [
    "brcmfmac"
    "brcmutil"
    "hci_uart"
    "btbcm"
    "bluetooth"
    "vc4" # simple framebuffer still gives an HDMI console
  ];
  boot.supportedFilesystems.zfs = lib.mkForce false;

  # Kernel: Raspberry Pi's own (linux_rpi3, what Raspberry Pi OS ships)
  # instead of mainline. Both mainline boots hung the moment the ethernet
  # driver (lan78xx, behind the Pi's USB controller) loaded; the vendor
  # tree carries its own USB host driver (dwc_otg) and the lan78xx fixes
  # this board needs. Its DTBs are copied to the mainline names, so U-Boot
  # finds them unchanged.
  #
  # Taken from nixos-hardware (raspberry-pi/common/kernel.nix: Raspberry
  # Pi's stable tags), which replaces nixpkgs' linux_rpi3, now deprecated.
  # Only the kernel: the module's config.txt/firmware handling would fight
  # the sd-image setup below.
  #
  # Not in the binary cache, so it is cross-compiled on ares (x86_64,
  # native speed) instead of under QEMU: ~30-60 min once per kernel bump.
  boot.kernelPackages = let
    cross = inputs.nixpkgs.legacyPackages.x86_64-linux.pkgsCross.aarch64-multiplatform;
    inherit (lib.kernel) no;
    base = cross.callPackage "${inputs.nixos-hardware}/raspberry-pi/common/kernel.nix" {rpiVersion = 3;};
    # Pi 3 B+ only, headless and wired. The vendor arm64 defconfig
    # (bcm2711) covers Pi 3/4/400/CM4, and nixpkgs' autoModules then turns
    # every other driver in the tree into a module (thousands: GPUs,
    # InfiniBand, Wi-Fi...), hours of cross-compiling for nothing. Keep
    # the defconfig as-is, no automatic extras, and drop whole subsystems
    # this box never uses.
    slim = base.override {
      argsOverride = {
        autoModules = false;
        structuredExtraConfig =
          base.structuredExtraConfig
          // lib.mapAttrs (_: lib.mkForce) {
            SOUND = no;
            MEDIA_SUPPORT = no; # cameras, TV tuners, codecs
            WLAN = no;
            WIRELESS = no;
            CFG80211 = no;
            BT = no;
            NFC = no;
            IIO = no;
            CAN = no;
            STAGING = no;
            INPUT_JOYSTICK = no;
            INPUT_TABLET = no;
            INPUT_TOUCHSCREEN = no;
          };
      };
    };
  in
    cross.linuxPackagesFor slim;

  # The generic sd-image lists initrd modules for many boards (Rockchip,
  # Allwinner...) that the Pi kernel does not build; skip missing ones.
  nixpkgs.overlays = [
    (_final: prev: {
      makeModulesClosure = args: prev.makeModulesClosure (args // {allowMissing = true;});
    })
  ];

  # Hardware watchdog: a hung Pi reboots by itself instead of staying dead
  systemd.settings.Manager = {
    RuntimeWatchdogSec = "30s";
    RebootWatchdogSec = "2min";
  };

  # ==========================================================================
  # Network: static address, the router keeps DHCP
  # ==========================================================================
  networking = {
    usePredictableInterfaceNames = false;
    useDHCP = false;
    interfaces.${lan.interface} = {
      ipv4.addresses = [
        {inherit (lan) address prefixLength;}
      ];
      # Safety net: also ask the router for an address, so hermes shows up
      # in its client list even if the static setup is wrong.
      useDHCP = true;
    };
    defaultGateway = {
      address = lan.gateway;
      interface = lan.interface;
    };
    # hermes resolves through its own AdGuard; fallback only while it starts
    nameservers = ["127.0.0.1" "9.9.9.9"];
    wireless.enable = false;
    # The DHCP lease must not replace hermes' own resolver
    dhcpcd.extraConfig = "nooption domain_name_servers, domain_name, domain_search";

    firewall = {
      enable = true;
      allowedTCPPorts = [53];
      allowedUDPPorts = [53];
      # AdGuard web UI only over Tailscale, never the plain LAN
      trustedInterfaces = ["tailscale0"];
    };
  };

  services.tailscale = {
    enable = true;
    # Don't let tailnet DNS override hermes' own resolver
    extraUpFlags = ["--accept-dns=false"];
  };

  # ==========================================================================
  # DNS: AdGuard Home
  # ==========================================================================
  services.adguardhome = {
    enable = true;
    mutableSettings = false; # Nix owns the config; UI changes reset on restart
    host = "0.0.0.0";
    port = 3000;
    settings = {
      dns = {
        bind_hosts = ["0.0.0.0"];
        port = 53;
        # Encrypted upstreams; parallel = fastest answer wins
        upstream_dns = [
          "https://dns.quad9.net/dns-query"
          "https://cloudflare-dns.com/dns-query"
        ];
        upstream_mode = "parallel";
        bootstrap_dns = ["9.9.9.9" "1.1.1.1"];
        fallback_dns = ["9.9.9.9" "1.1.1.1"];
        cache_size = 16777216; # 16 MB
        cache_optimistic = true; # serve stale while refreshing
        ratelimit = 0; # LAN only, not exposed to the internet
        enable_dnssec = true;
      };
      filtering = {
        protection_enabled = true;
        filtering_enabled = true;
        # Blocklists refresh themselves every 24 h; no cron needed
        filters_update_interval = 24;
        safe_search.enabled = false;
        # Homelab names
        rewrites = [
          {
            domain = "apollo.lan";
            answer = apollo.ip;
            enabled = true;
          }
          {
            domain = "hermes.lan";
            answer = lan.address;
            enabled = true;
          }
        ];
      };
      filters = [
        {
          enabled = true;
          id = 1;
          name = "AdGuard DNS filter";
          url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt";
        }
        {
          enabled = true;
          id = 2;
          name = "OISD big";
          url = "https://big.oisd.nl";
        }
        {
          enabled = true;
          id = 3;
          name = "HaGeZi Threat Intelligence Feeds";
          url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_44.txt";
        }
      ];
      querylog = {
        enabled = true;
        interval = "168h"; # 7 days
      };
      statistics = {
        enabled = true;
        interval = "168h";
      };
    };
  };

  # The Pi has no real-time clock: it boots with the time of the last
  # shutdown, so HTTPS (DoH upstreams, blocklist downloads) fails until NTP
  # syncs. Start AdGuard only once the clock is right.
  systemd.additionalUpstreamSystemUnits = ["systemd-time-wait-sync.service"];
  systemd.services.systemd-time-wait-sync.wantedBy = ["sysinit.target"];
  systemd.services.adguardhome = {
    wants = ["time-sync.target"];
    after = ["time-sync.target"];
  };

  # ==========================================================================
  # Canary: wake apollo once mains has been back long enough
  # ==========================================================================
  systemd.services.wake-apollo = {
    description = "Wake apollo after the UPS has recharged (${toString upsRechargeMinutes} min)";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target"];
    after = ["network-online.target"];
    # Only after a boot (= power returned), not on every deploy
    restartIfChanged = false;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [pkgs.iputils pkgs.wakeonlan pkgs.coreutils];
    script = ''
      sleep ${toString (upsRechargeMinutes * 60)}
      for i in 1 2 3 4 5; do
        if ping -c1 -W2 ${apollo.ip} >/dev/null 2>&1; then
          echo "apollo is up"
          exit 0
        fi
        echo "apollo down, sending magic packet ($i/5)"
        wakeonlan -i 172.20.0.255 ${apollo.mac}
        sleep 120
      done
      echo "apollo did not come up after 5 magic packets" >&2
      exit 1
    '';
  };

  # ==========================================================================
  # Access and maintenance
  # ==========================================================================
  users.users.jpolo = {
    isNormalUser = true;
    extraGroups = ["wheel"];
    openssh.authorizedKeys.keys = sshKeys;
  };
  security.sudo.wheelNeedsPassword = false; # key-only login, no password set

  # Recovery: a keyboard + HDMI screen plugged into the Pi logs straight in
  # as jpolo (no password exists). Physical access only; SSH stays key-only.
  services.getty.autologinUser = "jpolo";
  users.mutableUsers = false;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  nix = {
    settings = {
      experimental-features = ["nix-command" "flakes"];
      trusted-users = ["root" "@wheel"]; # lets ares push closures
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  environment.systemPackages = with pkgs; [htop dig tcpdump];
  time.timeZone = "Europe/Madrid";

  # The onboard LED reports nothing useful; keep the tiny box quiet
  # (sd-image already logs the kernel at loglevel 7 to HDMI and serial)
  boot.kernelParams = lib.mkAfter ["consoleblank=60"];
}
