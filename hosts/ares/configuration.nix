{
  config,
  pkgs,
  inputs,
  lib,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    # Note: System modules are imported via flake.nix sharedModules
    # Only add host-specific modules here
    ../../modules/system/power-profiles.nix
    ./eduroam.nix
    ./university-vpn.nix
  ];

  system.powerProfiles.enable = true;

  # ============================================================================
  # System Information
  # ============================================================================

  networking.hostName = "ares";
  networking.hostId = "8425e34f"; # Required for ZFS
  system.stateVersion = "25.11"; # DO NOT CHANGE

  # ============================================================================
  # Bootloader
  # ============================================================================

  boot = {
    # Build aarch64 systems (hermes, the Raspberry Pi) through QEMU
    binfmt.emulatedSystems = ["aarch64-linux"];

    loader = {
      systemd-boot.enable = true;
      systemd-boot.configurationLimit = 10;
      efi.canTouchEfiVariables = true;
    };

    # Kernel parameters for ThinkPad T14s Gen 6 AMD
    kernelParams = [
      "quiet"
      "splash"
      "amd_pstate=active" # Better AMD P-state driver
    ];

    kernelPackages = pkgs.linuxPackages_latest;

    # Load thinkpad_acpi for fan control
    kernelModules = ["thinkpad_acpi"];
    extraModprobeConfig = ''
      options thinkpad_acpi fan_control=1
    '';
  };

  # ============================================================================
  # Networking
  # ============================================================================

  networking.networkmanager.enable = true;

  # Docker Services Firewall
  networking.firewall = {
    allowedTCPPorts = [
      12000 # Traefik HTTP
      12001 # Traefik Dashboard
      12010 # Auth Service
      12011 # Pipeline Config Service
      12012 # Artifacts Service
      12013 # LangGraph Orchestrator
      12014 # Webapp
      3000 # Langfuse (observability)
      8081 # Mongo Express (dev profile)
      11434 # Ollama
    ];
    # Use extraCommands instead of trustedInterfaces for wildcards
    # as trustedInterfaces doesn't consistently support br-+ wildcards
    extraCommands = ''
      iptables -A INPUT -i docker0 -j ACCEPT
      iptables -A INPUT -i br-+ -j ACCEPT
      iptables -A FORWARD -i docker0 -j ACCEPT
      iptables -A FORWARD -o docker0 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
      iptables -A FORWARD -i br-+ -j ACCEPT
      iptables -A FORWARD -o br-+ -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
    '';
  };

  # Keep Docker in charge of bridge NAT/FORWARD chains for published ports.
  virtualisation.docker.daemon.settings = {
    iptables = true;
    ip6tables = true;
    "ip-forward" = true;
  };

  # Docker bridge/NAT path requires forwarding at kernel level.
  boot.kernel.sysctl = {
    "net.ipv4.ip_forward" = lib.mkDefault 1;
    "net.ipv6.conf.all.forwarding" = lib.mkDefault 1;
  };

  # ============================================================================
  # Nix Settings
  # ============================================================================

  nix = {
    package = pkgs.nix;
    settings = {
      substituters = [
        "https://cache.nixos.org"
        "https://hyprland.cachix.org"
        "https://devenv.cachix.org"
        "https://nixpkgs-python.cachix.org"
        "https://nix-community.cachix.org"
        "https://noctalia.cachix.org"
        "https://quickshell.cachix.org"
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
        "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
        "nixpkgs-python.cachix.org-1:hxjI7pINPn9njGHQxRXUwQ+ZxXqO0mZ59x2uTfRc2h0="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
        "quickshell.cachix.org-1:vBm3s5tZThc5KDLj6zhHVCMp8wX/AZJwle9wqdi81ts="
      ];
      trusted-users = ["root" "@wheel"];
      auto-optimise-store = true;
      experimental-features = ["nix-command" "flakes"];
    };
  };

  # ============================================================================
  # Localization
  # ============================================================================

  time.timeZone = "Europe/Madrid";

  i18n = {
    defaultLocale = "en_US.UTF-8";
    extraLocaleSettings = {
      LC_ADDRESS = "en_US.UTF-8";
      LC_IDENTIFICATION = "en_US.UTF-8";
      LC_MEASUREMENT = "en_US.UTF-8";
      LC_MONETARY = "en_US.UTF-8";
      LC_NAME = "en_US.UTF-8";
      LC_NUMERIC = "en_US.UTF-8";
      LC_PAPER = "en_US.UTF-8";
      LC_TELEPHONE = "en_US.UTF-8";
      LC_TIME = "es_ES.UTF-8";
    };
  };

  # ============================================================================
  # Console
  # ============================================================================

  console = {
    font = "Lat2-Terminus16";
    keyMap = "us";
  };

  # ============================================================================
  # System Profiles - Enable based on host purpose
  # ============================================================================

  profiles.base.enable = true; # Essential system packages
  profiles.desktop.enable = true; # Desktop environment (Hyprland, fonts, etc.)
  # profiles.style.enable = true;     # Replaced by themes.active below

  # Active Theme
  # themes.active = "thinknix"; # Disabled as Stylix/Themes module removed

  profiles.development.enable = true; # Development tools

  # Configure development tools
  profiles.development.languages = {
    python.enable = true;
    nodejs.enable = true;
    rust.enable = false;
    go.enable = false;
    java.enable = true;
  };

  profiles.development.tools = {
    docker.enable = true;
    cloud.enable = false;
    kubernetes.enable = false;
    ai.enable = true;
    android.enable = false; # Android Studio, adb, scrcpy, jadx… (toggle back on when needed)
  };

  # ============================================================================
  # Virtual Machines
  # ============================================================================

  # Disabled for now; set both to true to recreate ~/VMs and the Windows 11 VM setup
  vms.enable = false;
  vms.windows11.enable = false;

  # ============================================================================
  # Users
  # ============================================================================

  users.users.jpolo = {
    isNormalUser = true;
    description = "Javier Polo Gambin";
    extraGroups = [
      "wheel" # sudo access
      "networkmanager" # network management
      "video" # video devices
      "audio" # audio devices
      "input" # input devices
      "power" # power management
      "docker" # docker daemon (when development profile enabled)
      "nordvpn" # official nordvpn client access
    ];
    shell = pkgs.zsh;
  };
  home-manager.users.jpolo = {lib, ...}: {
    imports = [../../home/users/jpolo.nix ../../home/programs/obsidian-phd-vault.nix];
    home.profiles.desktop.environment = "hyprland";
    services.ollama-service = {
      enable = true;
      acceleration = "rocm";
    };

    # Custom theme and Dolphin configuration for jpolo on ares
    home.file."Pictures/Wallpapers/0-black-moon.jpg".source = ../../modules/themes/assets/wallpapers/0-black-moon.jpg;
  };

  # ============================================================================
  # Desktop Environments (System Level)
  # ============================================================================

  services.power-profiles-daemon.enable = lib.mkForce false;

  # Enable TLP for advanced power management
  services.tlp = {
    enable = true;
    settings = {
      # Battery charge thresholds
      START_CHARGE_THRESH_BAT0 = lib.mkForce 70;
      STOP_CHARGE_THRESH_BAT0 = lib.mkForce 80;

      CPU_SCALING_GOVERNOR_ON_AC = lib.mkForce "powersave";
      CPU_SCALING_GOVERNOR_ON_BAT = lib.mkForce "powersave";
      CPU_ENERGY_PERF_POLICY_ON_AC = lib.mkForce "balance_performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = lib.mkForce "balance_power";
      CPU_BOOST_ON_AC = lib.mkForce 0;
      CPU_BOOST_ON_BAT = lib.mkForce 0;
      # Disable USB autosuspend for Logitech Unifying Receiver (K850 keyboard)
      USB_DENYLIST = "046d:c52b";

      # Keep TLP away from the panel's Adaptive Backlight Management. Every
      # write to amdgpu's panel_power_savings sends a DRM hotplug event, and
      # each one makes Hyprland re-probe and re-commit its monitors, the path
      # it has aborted in. TLP's defaults write 1 on battery and 3 in power-saver.
      AMDGPU_ABM_LEVEL_ON_AC = 0;
      AMDGPU_ABM_LEVEL_ON_BAT = 0;
      AMDGPU_ABM_LEVEL_ON_SAV = 0;
    };
  };

  # Enable thinkfan for intelligent fan control
  services.thinkfan = {
    enable = true;

    # Use working temperature sensors
    # Note: ThinkPad ACPI temp sensors (temp1-3,5-8) are not readable on T14s Gen 6 AMD
    # Only k10temp (AMD CPU) and acpitz (ACPI thermal zone) work reliably
    sensors = [
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "k10temp";
        indices = [1]; # AMD CPU temperature (Tctl)
      }
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "acpitz";
        indices = [1]; # ACPI thermal zone
      }
    ];

    # Fan control levels - BALANCED PROFILE (optimized for noise/temps)
    # Format: [fan_level min_temp max_temp]
    # Temperatures in Celsius with proper hysteresis
    levels = [
      [
        0
        0
        42
      ] # Fan off until 42°C - silent operation
      [
        1
        38
        48
      ] # Very quiet - light activity (12°C hysteresis)
      [
        2
        45
        55
      ] # Quiet - moderate load (12°C hysteresis)
      [
        3
        52
        62
      ] # Comfortable - sustained work (12°C hysteresis)
      [
        4
        58
        68
      ] # Active cooling (10°C hysteresis)
      [
        5
        64
        74
      ] # Strong cooling (10°C hysteresis)
      [
        6
        70
        78
      ] # Aggressive cooling (8°C hysteresis)
      [
        7
        75
        32767
      ] # Maximum - emergency only
    ];
  };

  # Enable TTY autologin for jpolo (replaces SDDM)
  services.displayManager.sddm.enable = lib.mkForce false;
  services.getty.autologinUser = "jpolo";

  # Enable touchpad support (libinput)
  services.libinput = {
    enable = true;
    touchpad = {
      tapping = true;
      naturalScrolling = false;
      disableWhileTyping = true;
    };
  };

  # ============================================================================
  # Graphics Support
  # ============================================================================

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      libva-utils
      libvdpau-va-gl
    ];
  };

  # ============================================================================
  # Gaming — system-level Steam/Proton (jpolo home profile adds wine + utils)
  # ============================================================================

  programs.steam.enable = true; # steam + proton + controller udev rules
  programs.steam.protontricks.enable = true;
  programs.gamemode.enable = true; # gamemoded system daemon

  # ============================================================================
  # Home Manager Integration -
  # ============================================================================

  # NOTE: Home-manager is now integrated as NixOS module via flake.nix
  # User configuration is defined above in home-manager.users.jpolo
  # Profiles are enabled per-user and toggle specific dotfiles/configs

  # Ensure profile directory exists
  systemd.tmpfiles.rules = [
    "d /nix/var/nix/profiles/per-user/jpolo 0755 jpolo users -"
    "d /home/jpolo/.local/state/home-manager 0755 jpolo users -"
    "d /home/jpolo/.local/state/home-manager/gcroots 0755 jpolo users -"
  ];

  # AccountsService avatar — SDDM reads icon from /var/lib/AccountsService/
  system.activationScripts.accountsServiceAvatar = lib.stringAfter ["users"] ''
    mkdir -p /var/lib/AccountsService/icons /var/lib/AccountsService/users
    ln -sf ${../../home/users/assets/jpolo_profile.jpg} /var/lib/AccountsService/icons/jpolo
    if ! grep -q "^Icon=" /var/lib/AccountsService/users/jpolo 2>/dev/null; then
      printf '[User]\nIcon=/var/lib/AccountsService/icons/jpolo\nSystemAccount=false\n' \
        > /var/lib/AccountsService/users/jpolo
    fi
  '';

  # ============================================================================
  # Compatibility
  # ============================================================================

  # Enable envfs to allowing standard shebangs (#!/bin/bash, /usr/bin/env, etc.)
  # to work transparently by populating /bin and /usr/bin dynamically.
  services.envfs.enable = true;

  # Enable nix-ld for running unpatched dynamic binaries
  # This fixes issues with Obsidian plugins (like Zotero), VS Code extensions, etc.
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    stdenv.cc.cc.lib
    zlib
    # Add other common libs if needed
    openssl
    glib
    gtk3
    nss
    nspr
    freetype
    fontconfig
    cairo
    pango
    atk
    cairo
    gdk-pixbuf
    libxml2
    libxslt
  ];

  # ============================================================================
  # System Services
  # ============================================================================

  # Opt-in "server mode": `server-mode on` blocks idle suspend so ares stays
  # reachable over SSH (screen still blanks and the session still locks). Off by
  # default; the choice is stored in /var/lib/server-mode and survives reboots.
  modules.system.serverMode.enable = true;

  # Closing the lid suspends, on battery and on AC alike. Remote access is what
  # server mode is for: its block inhibitor covers `handle-lid-switch`, so with
  # it on logind leaves the lid alone. With an external display connected
  # logind counts the laptop as docked and keeps it awake.
  #
  # The lid used to be ignored outright. Hyprland's lid bind then disabled
  # eDP-1, the only screen, and Firefox, Noctalia, hyprlock and Hyprland itself
  # crashed on the resulting zero-output session (see lid-display in
  # home/hyprland/hyprland.nix).
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend";
    HandleLidSwitchExternalPower = "suspend";
    HandleLidSwitchDocked = "ignore";
  };

  # Disable HPLIP (HP Device Manager) as requested
  modules.services.printing.includeHplip = false;

  # Enable Syncthing for jpolo
  services.syncthing-jpolo.enable = true;

  # Enable official NordVPN daemon
  services.nordvpn.enable = true;

  # Declarative SOPS login for NordVPN
  sops.secrets.nordvpn_token = {};
  systemd.services.nordvpn-autologin = {
    description = "Auto-login to NordVPN using token from SOPS";
    after = ["nordvpnd.service" "sops-nix.service"];
    wants = ["nordvpnd.service"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Environment = "HOME=/root";
    };
    script = ''
      # Give daemon a few seconds to fully initialize
      sleep 3

      # Check if already logged in (account command returns user details)
      if ${pkgs.nordvpn}/bin/nordvpn account | grep -q "Email Address"; then
        echo "Already logged into NordVPN."
        exit 0
      fi

      TOKEN_FILE="${config.sops.secrets.nordvpn_token.path}"
      if [ -f "$TOKEN_FILE" ]; then
        echo "Logging into NordVPN..."
        TOKEN=$(cat "$TOKEN_FILE")
        ${pkgs.nordvpn}/bin/nordvpn login --token "$TOKEN" || true
      else
        echo "Token file not found at $TOKEN_FILE"
      fi
    '';
  };

  # Enable Plex Client firewall rules for downloads/sync
  services.plex-client.enable = true;

  # Sunshine for remote streaming. autoStart = false keeps it out of the
  # graphical-session boot path; start it on demand with
  #   systemctl --user start sunshine
  services.sunshine = {
    enable = true;
    autoStart = false;
    capSysAdmin = true;
    openFirewall = true;
  };

  # Udev rules for Moonlight Keyboard Passthrough and Pebble K380s
  services.udev.extraRules = ''
    KERNEL=="event*", SUBSYSTEM=="input", ATTRS{name}=="Keyboard passthrough", SYMLINK+="input/by-id/moonlight-keyboard", TAG+="systemd"
    KERNEL=="event*", SUBSYSTEM=="input", ATTRS{name}=="*K380*|*Pebble*Keys*", SYMLINK+="input/by-id/pebble-keyboard", TAG+="systemd"
  '';

  # KMonad Keyboard Configuration
  modules.services.kmonad = let
      # Choose layout: "standard" or "miryoku"
      # The selectedLayout variable now controls the *default* behavior.
      # Specific keyboards can override this.
      defaultLayout = "standard";

      mkKmonadConfig = devicePath:
        if defaultLayout == "miryoku"
        then mkMiryokuConfig devicePath
        else mkStandardConfig devicePath;

      mkStandardConfig = mkStandardConfigWithSink "My KMonad output";

      mkStandardConfigWithSink = sinkName: devicePath: ''
        ;; --------------------------------------------------------------------------
        ;; Custom KMonad Configuration for jpolo (v9 - Fixed symbols layer)
        ;;
        ;; 1. Dual-role Caps Lock : Tap = Escape,  Hold = control layer
        ;; 2. Dual-role 'k'       : Tap = k,       Hold = numpad layer
        ;; 3. Dual-role 'l'       : Tap = l,       Hold = Left Alt
        ;; 4. Dual-role ';'       : Tap = ;,       Hold = Left Ctrl
        ;; 5. Dual-role 'a'       : Tap = a,       Hold = Left Ctrl  (mirrors ;)
        ;; 6. Dual-role 's'       : Tap = s,       Hold = Left Alt   (mirrors l)
        ;; 7. Dual-role 'd'       : Tap = d,       Hold = symbols layer (mirrors k)
        ;;
        ;; Symbols layer zones:
        ;;   Left  = Shift+number mirror of numpad (same spatial grid)
        ;;   Right = Bracket/operator grid on uiojklm,.
        ;; --------------------------------------------------------------------------

        (defcfg
          input  (device-file "${devicePath}")
          output (uinput-sink "${sinkName}")
          fallthrough true
          allow-cmd true
        )

        (defsrc
          esc  1    2    3    4    5    6    7    8    9    0    -    =    bspc
          tab  q    w    e    r    t    y    u    i    o    p    [    ]    \
          caps a    s    d    f    g    h    j    k    l    ;    '    ret
          lsft z    x    c    v    b    n    m    ,    .    /    rsft
          lctl lmet lalt           spc            ralt comp rctl
        )

        (defalias
          ctl_esc       (tap-hold-next-release 200 esc (layer-toggle control))
          k_numpad      (tap-hold-next-release 300 k   (layer-toggle numpad))
          l_alt         (tap-hold-next-release 300 l   lalt)
          semicolon_ctl (tap-hold-next-release 200 ;   lctl)
          a_ctl         (tap-hold-next-release 300 a   lctl)
          s_alt         (tap-hold-next-release 300 s   lalt)
          d_sym         (tap-hold-next-release 300 d   (layer-toggle symbols))
        )

        (deflayer qwerty
          _    _    _    _    _    _    _    _    _    _    _    _    _    _
          _    _    _    _    _    _    _    _    _    _    _    _    _    _
          @ctl_esc @a_ctl @s_alt @d_sym _ _ _ _ @k_numpad @l_alt @semicolon_ctl _ _
          _    _    _    _    _    _    _    _    _    _    _    _
          _    _    _              _              _    _    _
        )

        (deflayer control
          C-esc C-1 C-2 C-3 C-4 C-5 C-6 C-7 C-8 C-9 C-0 C-- C-= C-bspc
          C-tab C-q C-w C-e C-r C-t C-y C-u C-i C-o C-p C-[ C-] C-bksl
          caps  C-a C-s C-d C-f C-g left down up right C-; C-' C-ret
          lsft  C-z C-x C-c C-v C-b C-n C-m C-, C-. C-/ rsft
          lctl  lmet lalt           C-spc          ralt comp rctl
        )

        (deflayer numpad
          _    _    _    _    _    _    _    _    _    _    _    _    _    _
          _    _    7    8    9    A-t   _    _    _    _    _    _    _    _
          _    _    4    5    6    _    _    _    k    _    _    _    _
          _    0    1    2    3    _    _    _    _    _    _    _
          _    _    _              _              _    _    _
        )

        (deflayer symbols
          ;; Left side  = Shift+number mirror of numpad (same spatial memory)
          ;; Right side = bracket/operator grid on uiojklm,.
          ;;
          ;;  numpad:   w=7   e=8   r=9       u=[  i=]  o=\  p=~
          ;;  symbols:  w=&   e=*   r=(  t=%  u=[  i=]  o=\  p=~
          ;;
          ;;  numpad:   s=4   d=5   f=6       j=(  k=)  l=|
          ;;  symbols:  s=$   d=XX  f=^       j={  k=}  l=|
          ;;
          ;;  numpad:   z=0   x=1   c=2   v=3     m=_  ,=-  .==
          ;;  symbols:  z=)   x=!   c=@   v=#     m=_  ,=-  .==
          _    _    _    _    _    _    _    _    _    _    _    _    _    _
          _    _    (around lsft 7) (around lsft 8) (around lsft 9) (around lsft 5) _    [    ]    bksl   (around lsft grv) _    _    _
          _    _    (around lsft 4) XX   (around lsft 6) _    _    (around lsft lbrc) (around lsft rbrc) (around lsft bksl) _    _    _
          _    (around lsft 0) (around lsft 1) (around lsft 2) (around lsft 3) _    _    (around lsft -) -    =    _    _
          _    _    _              _              _    _    _
        )
      '';

      mkMiryokuConfig = devicePath: ''
                ;; Copyright 2021 Manna Harbour
        ;; github.com/manna-harbour/miryoku





        (defcfg
          input (device-file "keyboard")
          output (uinput-sink "Miryoku KMonad output")
          fallthrough false
        )
        (defsrc
          2 3 4 5 6 8 9 0 - =
          q w e r t i o p [ ]
          caps a s d f k l ; ' ent
                        x c v , . /
        )
        (deflayer U_BASE
        q	w	f	p	b	j	l	u	y	'
        (tap-hold-next-release 200 a met)	(tap-hold-next-release 200 r alt)	(tap-hold-next-release 200 s ctl)	(tap-hold-next-release 200 t sft)	g	m	(tap-hold-next-release 200 n sft)	(tap-hold-next-release 200 e ctl)	(tap-hold-next-release 200 i alt)	(tap-hold-next-release 200 o met)
        (tap-hold-next-release 200 z (layer-toggle U_BUTTON))	(tap-hold-next-release 200 x ralt)	c	d	v	k	h	,	(tap-hold-next-release 200 . ralt)	(tap-hold-next-release 200 / (layer-toggle U_BUTTON))
        		(tap-hold-next-release 200 esc (layer-toggle U_MEDIA))	(tap-hold-next-release 200 spc (layer-toggle U_NAV))	(tap-hold-next-release 200 tab (layer-toggle U_MOUSE))	(tap-hold-next-release 200 ent (layer-toggle U_SYM))	(tap-hold-next-release 200 bspc (layer-toggle U_NUM))	(tap-hold-next-release 200 del (layer-toggle U_FUN))
        )
        (deflayer U_EXTRA
        q	w	e	r	t	y	u	i	o	p
        (tap-hold-next-release 200 a met)	(tap-hold-next-release 200 s alt)	(tap-hold-next-release 200 d ctl)	(tap-hold-next-release 200 f sft)	g	h	(tap-hold-next-release 200 j sft)	(tap-hold-next-release 200 k ctl)	(tap-hold-next-release 200 l alt)	(tap-hold-next-release 200 ' met)
        (tap-hold-next-release 200 z (layer-toggle U_BUTTON))	(tap-hold-next-release 200 x ralt)	c	v	b	n	m	,	(tap-hold-next-release 200 . ralt)	(tap-hold-next-release 200 / (layer-toggle U_BUTTON))
        		(tap-hold-next-release 200 esc (layer-toggle U_MEDIA))	(tap-hold-next-release 200 spc (layer-toggle U_NAV))	(tap-hold-next-release 200 tab (layer-toggle U_MOUSE))	(tap-hold-next-release 200 ent (layer-toggle U_SYM))	(tap-hold-next-release 200 bspc (layer-toggle U_NUM))	(tap-hold-next-release 200 del (layer-toggle U_FUN))
        )
        (deflayer U_TAP
        q	w	f	p	b	j	l	u	y	'
        a	r	s	t	g	m	n	e	i	o
        z	x	c	d	v	k	h	,	.	/
        		esc	spc	tab	ent	bspc	del
        )
        (deflayer U_BUTTON
        undo	S-del	C-ins	S-ins	again	again	S-ins	C-ins	S-del	undo
        met	alt	ctl	sft	XX	XX	sft	ctl	alt	met
        undo	S-del	C-ins	S-ins	again	again	S-ins	C-ins	S-del	undo
        		#(kp* kp5)	#(kp/ kp5)	#(kp- kp5)	#(kp- kp5)	#(kp/ kp5)	#(kp* kp5)
        )
        (deflayer U_NAV
        XX	(multi-tap 200 XX (layer-switch U_TAP))	(multi-tap 200 XX (layer-switch U_EXTRA))	(multi-tap 200 XX (layer-switch U_BASE))	XX	again	S-ins	C-ins	S-del	undo
        met	alt	ctl	sft	XX	caps	left	down	up	right
        XX	ralt	(multi-tap 200 XX (layer-switch U_NUM))	(multi-tap 200 XX (layer-switch U_NAV))	XX	ins	home	pgdn	pgup	end
        		XX	XX	XX	ent	bspc	del
        )
        (deflayer U_MOUSE
        XX	(multi-tap 200 XX (layer-switch U_TAP))	(multi-tap 200 XX (layer-switch U_EXTRA))	(multi-tap 200 XX (layer-switch U_BASE))	XX	again	S-ins	C-ins	S-del	undo
        met	alt	ctl	sft	XX	XX	kp4	kp2	kp8	kp6
        XX	ralt	(multi-tap 200 XX (layer-switch U_SYM))	(multi-tap 200 XX (layer-switch U_MOUSE))	XX	XX	XX	XX	XX	XX
        		XX	XX	XX	#(kp- kp5)	#(kp/ kp5)	#(kp* kp5)
        )
        (deflayer U_MEDIA
        XX	(multi-tap 200 XX (layer-switch U_TAP))	(multi-tap 200 XX (layer-switch U_EXTRA))	(multi-tap 200 XX (layer-switch U_BASE))	XX	XX	XX	XX	XX	XX
        met	alt	ctl	sft	XX	XX	previoussong	vold	volu	nextsong
        XX	ralt	(multi-tap 200 XX (layer-switch U_FUN))	(multi-tap 200 XX (layer-switch U_MEDIA))	XX	XX	XX	XX	XX	XX
        		XX	XX	XX	stopcd	playpause	mute
        )
        (deflayer U_NUM
        [	7	8	9	]	XX	(multi-tap 200 XX (layer-switch U_BASE))	(multi-tap 200 XX (layer-switch U_EXTRA))	(multi-tap 200 XX (layer-switch U_TAP))	XX
        ;	4	5	6	=	XX	sft	ctl	alt	met
        `	1	2	3	\	XX	(multi-tap 200 XX (layer-switch U_NUM))	(multi-tap 200 XX (layer-switch U_NAV))	ralt	XX
        		.	0	-	XX	XX	XX
        )
        (deflayer U_SYM
        {	&	*	\\(	}	XX	(multi-tap 200 XX (layer-switch U_BASE))	(multi-tap 200 XX (layer-switch U_EXTRA))	(multi-tap 200 XX (layer-switch U_TAP))	XX
        :	$	%	^	+	XX	sft	ctl	alt	met
        ~	!	@	#	|	XX	(multi-tap 200 XX (layer-switch U_SYM))	(multi-tap 200 XX (layer-switch U_MOUSE))	ralt	XX
        		\\(	\\)	\\_	XX	XX	XX
        )
        (deflayer U_FUN
        f12	f7	f8	f9	sysrq	XX	(multi-tap 200 XX (layer-switch U_BASE))	(multi-tap 200 XX (layer-switch U_EXTRA))	(multi-tap 200 XX (layer-switch U_TAP))	XX
        f11	f4	f5	f6	slck	XX	sft	ctl	alt	met
        f10	f1	f2	f3	pause	XX	(multi-tap 200 XX (layer-switch U_FUN))	(multi-tap 200 XX (layer-switch U_MEDIA))	ralt	XX
        		comp	spc	tab	XX	XX	XX
        )

      '';
  in {
    enable = true;
    # Any keyboard (USB, receiver, Bluetooth, built-in) gets the standard
    # config as soon as it appears, including after suspend/replug.
    autoAttach = {
      enable = true;
      config = mkStandardConfig "@DEVICE@";
      # Handled by the dedicated moonlight service below
      excludeNames = [ "Keyboard passthrough" ];
    };
    keyboards."moonlight-keyboard" = {
      device = "/dev/input/by-id/moonlight-keyboard";
      config = mkStandardConfigWithSink "Moonlight KMonad output" "/dev/input/by-id/moonlight-keyboard";
    };
  };

  systemd.services."kmonad-moonlight-keyboard" = {
    wantedBy = lib.mkForce [];
    unitConfig.ConditionPathExists = "/dev/input/by-id/moonlight-keyboard";
    serviceConfig = {
      Restart = lib.mkForce "on-failure";
      RestartSec = lib.mkForce 1;
    };
  };

  # OpenSSH - Configuration inherited from modules/system/ssh.nix
  # Default settings: PermitRootLogin = "no", PasswordAuthentication = true
  # Uncomment to override:
  # services.openssh.settings.PermitRootLogin = "yes";  # Only if needed

  # Allow adding a tag to the generation via environment variable
  # Usage: REBUILD_TAG="my-tag" nh os switch --impure
  system.nixos.tags = let
    tag = builtins.getEnv "REBUILD_TAG";
  in
    if tag != ""
    then [tag]
    else [];

  # ============================================================================
  # System Optimization
  # ============================================================================

  # Disable documentation to avoid failing documentation builds (like python3.12-doc)
  documentation.enable = false;
  documentation.nixos.enable = false;

  # ZRAM swap for better performance
  zramSwap.enable = true;

  # ============================================================================
  # Spanish Government Certificate Tools
  # ============================================================================

  programs.configuradorfnmt.enable = true;
  # DNIeRemote (phone NFC as a DNIe reader) disabled: closed-source vendor
  # binary linked against EOL/vulnerable OpenSSL 1.1. Physical card readers
  # still work through pcscd.
  services.pcscd.enable = true;
  # ============================================================================
  # Flatpak — for apps not in nixpkgs (e.g. official gov binaries)
  # Managed declaratively via nix-flatpak (github:gmodena/nix-flatpak).
  # ============================================================================

  services.flatpak = {
    enable = true;

    # Add Flathub as the package source
    remotes = [
      {
        name = "flathub";
        location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
      }
    ];

    # Packages installed system-wide (available to all users).
    # These are the unmodified official binaries as published by their authors.
    packages = [
      # AutoFirma moved to the native autofirma-nix build (home/programs/firefox.nix):
      # the Flathub 1.9 build fails to sign with Firefox NSS stores (SAF_08).
    ];

    # Don't auto-update on every nixos-rebuild switch;
    # update manually with: flatpak update
    update.onActivation = false;
  };

  # ============================================================================
  # System Packages
  # ============================================================================

  # NOTE: Most packages are now installed via profiles
  # Only add host-specific overrides here if needed
  environment.systemPackages = with pkgs; [
    # Home Manager CLI (useful for debugging)
    home-manager
    brightnessctl
    desktop-file-utils
    shared-mime-info
    codex
    # Sunshine streams a virtual output so the laptop panel can stay dark (headless mode)
    # or act as a secondary external monitor for an iPad (extend mode).
    (writeShellScriptBin "sunshine-headless-connect" ''
      set -euo pipefail

      export HYPRLAND_INSTANCE_SIGNATURE=$(systemctl --user show-environment | grep '^HYPRLAND_INSTANCE_SIGNATURE=' | cut -d= -f2-)
      export WAYLAND_DISPLAY=$(systemctl --user show-environment | grep '^WAYLAND_DISPLAY=' | cut -d= -f2-)

      state_dir="''${XDG_RUNTIME_DIR:-/tmp}/sunshine-headless"
      mkdir -p "$state_dir"

      mode="headless"
      if [ -f "$state_dir/mode" ]; then
        mode=$(cat "$state_dir/mode")
      fi

      direction="right"
      if [ -f "$state_dir/direction" ]; then
        direction=$(cat "$state_dir/direction")
      fi

      scale="1"
      if [ -f "$state_dir/scale" ]; then
        scale=$(cat "$state_dir/scale")
      fi

      case "$direction" in
        left)   POSITION="auto-left" ;;
        up|top|above) POSITION="auto-up" ;;
        down|bottom|below) POSITION="auto-down" ;;
        right|*) POSITION="auto-right" ;;
      esac

      HEADLESS_MON="HEADLESS-1"
      if ! hyprctl monitors all -j | jq -e 'any(.[]; .name == "HEADLESS-1")' >/dev/null; then
        hyprctl output create headless HEADLESS-1 || true
        sleep 0.5
      fi

      # Match the headless output to the Moonlight client (e.g. iPad).
      if [ -n "''${SUNSHINE_CLIENT_WIDTH:-}" ] && [ -n "''${SUNSHINE_CLIENT_HEIGHT:-}" ] && [ -n "''${SUNSHINE_CLIENT_FPS:-}" ]; then
          MODE="''${SUNSHINE_CLIENT_WIDTH}x''${SUNSHINE_CLIENT_HEIGHT}@''${SUNSHINE_CLIENT_FPS}"
          hyprctl eval "hl.monitor({ output = '$HEADLESS_MON', mode = '$MODE', position = '$POSITION', scale = $scale })"
      else
          hyprctl eval "hl.monitor({ output = '$HEADLESS_MON', mode = 'preferred', position = '$POSITION', scale = $scale })"
      fi

      if [ "$mode" = "extend" ]; then
        # In extend mode: physical screen eDP-1 stays on and active.
        echo "Sunshine connected in EXTEND mode ($direction). Headless monitor $HEADLESS_MON active, physical screens untouched."
        exit 0
      fi

      # --- Default: Remote Headless Mode ---
      # Remember which physical outputs are on, so disconnect can restore exactly
      # those and nothing else.
      # `hyprctl monitors` lists only enabled outputs; its JSON `disabled` field
      # reads `true` for active outputs on Hyprland 0.56, so it is not used.
      hyprctl monitors -j \
        | jq -r '.[] | select((.name | startswith("HEADLESS")) or (.name | startswith("FALLBACK")) | not) | .name' \
        > "$state_dir/outputs"

      # Move every workspace off the physical outputs onto the headless one.
      while read -r out; do
          [ -n "$out" ] || continue
          for ws in $(hyprctl workspaces -j | jq -r --arg m "$out" '.[] | select(.monitor == $m) | .id'); do
              hyprctl dispatch "hl.dsp.workspace.move({ workspace = $ws, monitor = \"$HEADLESS_MON\" })"
          done
      done < "$state_dir/outputs"

      # Now dark: the only output left is the one being streamed.
      while read -r out; do
          [ -n "$out" ] || continue
          hyprctl eval "hl.monitor({ output = '$out', disabled = true })"
      done < "$state_dir/outputs"
    '')
    (writeShellScriptBin "sunshine-headless-disconnect" ''
      set -euo pipefail

      export HYPRLAND_INSTANCE_SIGNATURE=$(systemctl --user show-environment | grep '^HYPRLAND_INSTANCE_SIGNATURE=' | cut -d= -f2-)
      export WAYLAND_DISPLAY=$(systemctl --user show-environment | grep '^WAYLAND_DISPLAY=' | cut -d= -f2-)

      state_dir="''${XDG_RUNTIME_DIR:-/tmp}/sunshine-headless"

      mode="headless"
      if [ -f "$state_dir/mode" ]; then
        mode=$(cat "$state_dir/mode")
      fi

      HEADLESS_MON="HEADLESS-1"

      if [ "$mode" = "extend" ]; then
        # In extend mode, move any workspaces from HEADLESS-1 back to primary physical output (eDP-1)
        PRIMARY=$(hyprctl monitors -j | jq -r '.[] | select(.name | startswith("HEADLESS") | not) | .name' | head -n 1)
        [ -n "$PRIMARY" ] || PRIMARY="eDP-1"

        for ws in $(hyprctl workspaces -j | jq -r --arg m "$HEADLESS_MON" '.[] | select(.monitor == $m) | .id'); do
          hyprctl dispatch "hl.dsp.workspace.move({ workspace = $ws, monitor = \"$PRIMARY\" })"
        done

        hyprctl output remove "$HEADLESS_MON" || true
        # Reset mode back to default headless for subsequent remote sessions
        echo "headless" > "$state_dir/mode"
        echo "Sunshine disconnected in EXTEND mode. Cleaned up $HEADLESS_MON and reset mode to default headless."
        exit 0
      fi

      # --- Default: Remote Headless Mode Restore ---
      # Restore whatever was on before the session. Fall back to eDP-1 if the
      # record is missing, so a crashed connect cannot leave a headless laptop.
      outputs=$(cat "$state_dir/outputs" 2>/dev/null || true)
      [ -n "$outputs" ] || outputs="eDP-1"

      enabled() {
        hyprctl monitors -j \
          | jq -e --arg m "$1" 'any(.[]; .name == $m)' >/dev/null 2>&1
      }

      # `hl.monitor` reports "ok" whether or not the output actually came back, and
      # a re-enable issued while every output is off does not always stick. So
      # assert the result and retry rather than trusting the return.
      restore() {
        local out="$1" i
        # Prefer Home Manager's monitor-enable, which puts the output back in its
        # configured slot. `position = 'auto'` below appends it to the right of
        # everything, stranding the laptop panel past the external monitors.
        local me="/etc/profiles/per-user/$(id -un)/bin/monitor-enable"
        if [ -x "$me" ]; then "$me" "$out"; return; fi
        for i in 1 2 3 4 5; do
          hyprctl eval "hl.monitor({ output = '$out', disabled = false, mode = 'preferred', position = 'auto', scale = 1 })" >/dev/null 2>&1 || true
          sleep 0.5
          if enabled "$out"; then return 0; fi
        done
        return 1
      }

      FIRST=""
      for out in $outputs; do
          if restore "$out"; then
            [ -n "$FIRST" ] || FIRST="$out"
          else
            echo "could not re-enable $out" >&2
          fi
      done

      if [ -n "$FIRST" ]; then
          for ws in $(hyprctl workspaces -j | jq -r --arg m "$HEADLESS_MON" '.[] | select(.monitor == $m) | .id'); do
              hyprctl dispatch "hl.dsp.workspace.move({ workspace = $ws, monitor = \"$FIRST\" })"
          done
      fi
      hyprctl output remove "$HEADLESS_MON" || true

      # Last-resort safety net: never leave the machine with no usable output.
      # Without this a failed restore means a black laptop with nothing to type on.
      if ! hyprctl monitors -j | jq -e 'any(.[]; (.name | startswith("HEADLESS") or startswith("FALLBACK") | not))' >/dev/null 2>&1; then
          echo "no physical output came back; forcing eDP-1" >&2
          restore "eDP-1" || true
      fi

      rm -f "$state_dir/outputs"

      # Leave the screen off; a keypress or the trackpad brings it back.
      sleep 2
      hyprctl dispatch 'hl.dsp.dpms("off")'
    '')
    (writeShellScriptBin "extend-screen" ''
      set -euo pipefail

      export HYPRLAND_INSTANCE_SIGNATURE=$(systemctl --user show-environment | grep '^HYPRLAND_INSTANCE_SIGNATURE=' | cut -d= -f2-)
      export WAYLAND_DISPLAY=$(systemctl --user show-environment | grep '^WAYLAND_DISPLAY=' | cut -d= -f2-)

      state_dir="''${XDG_RUNTIME_DIR:-/tmp}/sunshine-headless"
      mkdir -p "$state_dir"

      sunshine_conf="''${HOME}/.config/sunshine/sunshine.conf"

      set_audio_streaming() {
        local state="$1" # "enabled" or "disabled"
        if [ -f "$sunshine_conf" ]; then
          if grep -q "^stream_audio" "$sunshine_conf"; then
            local current
            current=$(grep "^stream_audio" "$sunshine_conf" | cut -d= -f2- | tr -d ' ')
            if [ "$current" != "$state" ]; then
              sed -i "s/^stream_audio = .*/stream_audio = $state/" "$sunshine_conf"
              systemctl --user restart sunshine
            fi
          else
            echo "stream_audio = $state" >> "$sunshine_conf"
            systemctl --user restart sunshine
          fi
        fi
      }

      cmd="''${1:-toggle}"

      parse_direction() {
        case "$1" in
          left) echo "left" ;;
          up|top|above) echo "up" ;;
          down|bottom|below) echo "down" ;;
          right|*) echo "right" ;;
        esac
      }

      to_hypr_position() {
        case "$1" in
          left) echo "auto-left" ;;
          up) echo "auto-up" ;;
          down) echo "auto-down" ;;
          right|*) echo "auto-right" ;;
        esac
      }

      case "$cmd" in
        on|start|enable)
          dir_arg="''${2:-$(cat "$state_dir/direction" 2>/dev/null || echo "left")}"
          scale_arg="''${3:-$(cat "$state_dir/scale" 2>/dev/null || echo "1")}"
          dir=$(parse_direction "$dir_arg")

          # In extend mode: audio stays on laptop (disabled on Moonlight)
          set_audio_streaming "disabled"

          # Ensure sunshine.conf has output_name = HEADLESS-1
          if [ -f "$sunshine_conf" ]; then
            if ! grep -q "^output_name" "$sunshine_conf"; then
              echo "output_name = HEADLESS-1" >> "$sunshine_conf"
            else
              sed -i 's/^output_name = .*/output_name = HEADLESS-1/' "$sunshine_conf"
            fi
          fi

          # Ensure Sunshine service is started
          systemctl --user start sunshine

          echo "extend" > "$state_dir/mode"
          echo "$dir" > "$state_dir/direction"
          echo "$scale_arg" > "$state_dir/scale"

          pos=$(to_hypr_position "$dir")
          if hyprctl monitors all -j | jq -e 'any(.[]; .name == "HEADLESS-1")' >/dev/null 2>&1; then
            hyprctl eval "hl.monitor({ output = 'HEADLESS-1', position = '$pos', scale = $scale_arg })" >/dev/null 2>&1 || true
            echo "Repositioned active virtual display to: $dir ($pos) with scale $scale_arg"
          fi

          echo "======================================================"
          echo "  iPad Extended Screen Mode: READY"
          echo "  Direction: $dir ($pos) | Scale: $scale_arg"
          echo "  Audio:     Laptop speakers/headphones only (Moonlight muted)"
          echo "======================================================"
          echo "1. Connect from your iPad using Moonlight (app: Desktop)."
          echo "2. Your laptop display stays ON."
          echo "3. iPad acts as external screen to the $dir of your laptop."
          echo "   - Move your mouse past the $dir edge to reach iPad."
          echo "   - Drag windows or press 'SUPER + CTRL + L/H' to move workspaces."
          echo ""
          echo "Change direction anytime:  extend-screen left / right / up / down"
          echo "Change scale anytime:      extend-screen scale 1.5"
          echo "Turn off when done:        extend-screen off"
          echo "======================================================"
          ;;

        left|right|up|down|top|above|bottom|below)
          dir=$(parse_direction "$cmd")
          scale_arg="''${2:-$(cat "$state_dir/scale" 2>/dev/null || echo 1)}"

          # In extend mode: audio stays on laptop
          set_audio_streaming "disabled"

          systemctl --user start sunshine

          echo "extend" > "$state_dir/mode"
          echo "$dir" > "$state_dir/direction"
          echo "$scale_arg" > "$state_dir/scale"
          pos=$(to_hypr_position "$dir")

          if hyprctl monitors all -j | jq -e 'any(.[]; .name == "HEADLESS-1")' >/dev/null 2>&1; then
            hyprctl eval "hl.monitor({ output = 'HEADLESS-1', position = '$pos', scale = $scale_arg })" >/dev/null 2>&1 || true
          fi
          echo "Extended screen direction set to: $dir ($pos) [Scale: $scale_arg | Audio: Host only]"
          ;;

        scale)
          scale_val="''${2:-1}"
          echo "$scale_val" > "$state_dir/scale"
          if hyprctl monitors all -j | jq -e 'any(.[]; .name == "HEADLESS-1")' >/dev/null 2>&1; then
            hyprctl eval "hl.monitor({ output = 'HEADLESS-1', scale = $scale_val })" >/dev/null 2>&1 || true
            echo "Extended screen scale set to: $scale_val"
          else
            echo "Scale set to $scale_val (will apply when iPad connects)"
          fi
          ;;

        off|stop|disable)
          echo "headless" > "$state_dir/mode"

          # Restore audio streaming for remote headless sessions
          set_audio_streaming "enabled"

          PRIMARY=$(hyprctl monitors -j | jq -r '.[] | select(.name | startswith("HEADLESS") | not) | .name' | head -n 1)
          [ -n "$PRIMARY" ] || PRIMARY="eDP-1"

          for ws in $(hyprctl workspaces -j 2>/dev/null | jq -r '.[] | select(.monitor | startswith("HEADLESS")) | .id'); do
            hyprctl dispatch "hl.dsp.workspace.move({ workspace = $ws, monitor = \"$PRIMARY\" })" >/dev/null 2>&1 || true
          done

          for m in $(hyprctl monitors all -j 2>/dev/null | jq -r '.[] | select(.name | startswith("HEADLESS")) | .name'); do
            hyprctl output remove "$m" >/dev/null 2>&1 || true
          done

          echo "Extended screen mode disabled."
          echo "Audio streaming re-enabled for remote sessions."
          echo "Default remote headless mode restored."
          ;;

        status)
          current="headless (default remote desktop)"
          if [ -f "$state_dir/mode" ] && [ "$(cat "$state_dir/mode")" = "extend" ]; then
            dir=$(cat "$state_dir/direction" 2>/dev/null || echo "right")
            scale=$(cat "$state_dir/scale" 2>/dev/null || echo "1")
            current="extend (direction: $dir, scale: $scale, audio: host only)"
          fi
          audio_cfg=$(grep "^stream_audio" "$sunshine_conf" 2>/dev/null || echo "stream_audio = enabled (default)")
          echo "Current Mode:     $current"
          echo "Sunshine Service: $(systemctl --user is-active sunshine 2>/dev/null || echo 'inactive')"
          echo "Sunshine Audio:   $audio_cfg"
          echo "Active Monitors:"
          hyprctl monitors -j 2>/dev/null | jq -r '.[] | "  - \(.name): \(.width)x\(.height)@\(.refreshRate | round)Hz at \(.x)x\(.y) (scale \(.scale))"' || true
          ;;

        toggle)
          if [ -f "$state_dir/mode" ] && [ "$(cat "$state_dir/mode")" = "extend" ]; then
            exec "$0" off
          else
            exec "$0" on
          fi
          ;;

        *)
          echo "Usage: extend-screen [on [right|left|up|down]|off|left|right|up|down|scale <val>|status|toggle]" >&2
          exit 1
          ;;
      esac
    '')
  ];

  # ============================================================================
  # Programs
  # ============================================================================

  programs.zsh.enable = true;
  programs.zsh.interactiveShellInit = ''
    # Auto-start or attach to tmux over SSH
    if [ -n "$PS1" ] && [ -z "$TMUX" ] && [ -n "$SSH_CONNECTION" ]; then
      exec tmux new-session -A -s ssh
    fi
  '';

  # Allow unfree packages (system-wide)
  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.android_sdk.accept_license = true;

  # Permit insecure packages (required by some applications)
  nixpkgs.config.permittedInsecurePackages = [
    "electron-39.8.10"
  ];

  # Disable kwallet as requested for a pure Hyprland system
  security.pam.services.login.enableKwallet = false;

  # ============================================================================
  # SSD/NVMe Optimizations
  # ============================================================================

  # BTRFS optimizations to reduce wear and improve performance on NVMe
  fileSystems."/".options = ["noatime" "compress=zstd" "discard=async" "space_cache=v2"];
  fileSystems."/home".options = ["noatime" "compress=zstd" "discard=async" "space_cache=v2"];
  fileSystems."/nix".options = ["noatime" "compress=zstd" "discard=async" "space_cache=v2"];
}
