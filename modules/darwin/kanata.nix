{
  config,
  lib,
  pkgs,
  ...
}:
# kanata on macOS: the same home-row-mods layout as KMonad on ares.
#
# kanata needs pqrs' Karabiner VirtualHIDDevice driver to emit keys. We use
# the driver version kanata's nixpkgs package pins (passthru.darwinDriver)
# and install it exactly where the official .pkg would: macOS refuses to
# load a system extension from /nix/store or through a symlink.
#
# First run needs three one-time approvals (see docs/Athena.md):
#   - System Settings > General > Login Items & Extensions > Driver Extensions:
#     allow "Karabiner-VirtualHIDDevice-Manager"
#   - System Settings > Privacy & Security > Input Monitoring and
#     Accessibility: allow kanata (again after a kanata update, since its
#     store path changes)
let
  cfg = config.services.kanata;
  driver = cfg.package.darwinDriver;

  managerApp = "/Applications/.Karabiner-VirtualHIDDevice-Manager.app";
  supportDir = "/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice";
  vhidDaemon = "${supportDir}/Applications/Karabiner-VirtualHIDDevice-Daemon.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Daemon";
in {
  options.services.kanata = {
    enable = lib.mkEnableOption "kanata keyboard remapper";
    package = lib.mkPackageOption pkgs "kanata" {};
    configFile = lib.mkOption {
      type = lib.types.path;
      description = "kanata .kbd configuration.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [cfg.package];

    system.activationScripts.postActivation.text = ''
      # --- kanata: Karabiner VirtualHIDDevice driver ${driver.version} ---
      if ! cmp -s "${driver}/Applications/.Karabiner-VirtualHIDDevice-Manager.app/Contents/Info.plist" \
                  "${managerApp}/Contents/Info.plist"; then
        echo "installing Karabiner VirtualHIDDevice driver ${driver.version}..." >&2
        rm -rf "${managerApp}" "${supportDir}"
        mkdir -p "$(dirname "${supportDir}")"
        cp -R "${driver}/Applications/.Karabiner-VirtualHIDDevice-Manager.app" "${managerApp}"
        cp -R "${driver}/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice" "${supportDir}"
        # Asks macOS to load the system extension (needs approval once)
        "${managerApp}/Contents/MacOS/Karabiner-VirtualHIDDevice-Manager" activate || true
      fi
    '';

    # The driver's user-space side; kanata talks to the keyboard through it
    launchd.daemons.karabiner-vhid-daemon.serviceConfig = {
      Label = "org.nixos.karabiner-vhid-daemon";
      ProgramArguments = [vhidDaemon];
      RunAtLoad = true;
      KeepAlive = true;
      ProcessType = "Interactive";
    };

    launchd.daemons.kanata.serviceConfig = {
      Label = "org.nixos.kanata";
      # At boot launchd runs this before the /nix volume is mounted; spawning a
      # store path directly then fails with EX_CONFIG and is never retried.
      # exec keeps kanata itself as the process Input Monitoring is granted to.
      ProgramArguments = [
        "/bin/sh"
        "-c"
        "/bin/wait4path /nix/store && exec ${cfg.package}/bin/kanata --cfg ${cfg.configFile}"
      ];
      RunAtLoad = true;
      # Restarts until the driver daemon is up and Input Monitoring is granted
      KeepAlive = true;
      ThrottleInterval = 5;
      ProcessType = "Interactive";
      StandardOutPath = "/Library/Logs/kanata.log";
      StandardErrorPath = "/Library/Logs/kanata.log";
    };
  };
}
