{
  config,
  lib,
  pkgs,
  ...
}:
# VPNs on macOS hosts.
#
# - UMU (vpn.um.es): IKEv2 + EAP (user/password), the same parameters as the
#   strongSwan connection on ares (modules/system/university-vpn.nix). macOS
#   speaks IKEv2 natively, so it is a configuration profile, not an app. The
#   profile is opened once (macOS requires a click to install profiles:
#   System Settings > General > Device Management); afterwards "UMU" sits in
#   System Settings > VPN and the menu bar, and asks for the password when
#   connecting. Rebuilding with changed settings opens the new profile.
# - Citadel (cdel.c-lab.ee, Cisco AnyConnect): openconnect from Nix, as on
#   ares: `citadel-vpn` (sudo, Ctrl+C to disconnect). vpn-slice keeps it split
#   (only the routes the server pushes), like ipv4.never-default on ares.
let
  cfg = config.athena.vpn;
  user = config.system.primaryUser;

  certDer = pkgs.runCommand "harica-tls-root-2021.der" {} ''
    ${pkgs.openssl}/bin/openssl x509 -in ${../../certs/harica-tls-root-2021.pem} -outform der -out $out
  '';

  profile = pkgs.runCommand "umu-vpn.mobileconfig" {} ''
    cert=$(${pkgs.coreutils}/bin/base64 -w0 ${certDer})
    cat > $out <<EOF
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>PayloadDisplayName</key><string>UMU VPN</string>
      <key>PayloadIdentifier</key><string>es.um.vpn.profile</string>
      <key>PayloadUUID</key><string>6C1E8F0A-3B7D-4F2C-9A51-2E4D8B7C0A11</string>
      <key>PayloadType</key><string>Configuration</string>
      <key>PayloadVersion</key><integer>1</integer>
      <key>PayloadContent</key>
      <array>
        <dict>
          <key>PayloadType</key><string>com.apple.security.root</string>
          <key>PayloadIdentifier</key><string>es.um.vpn.harica-root</string>
          <key>PayloadUUID</key><string>0B5D2A7E-91C4-4E3F-8D26-7A1F3C9E5B22</string>
          <key>PayloadVersion</key><integer>1</integer>
          <key>PayloadDisplayName</key><string>HARICA TLS Root CA 2021</string>
          <key>PayloadContent</key><data>$cert</data>
        </dict>
        <dict>
          <key>PayloadType</key><string>com.apple.vpn.managed</string>
          <key>PayloadIdentifier</key><string>es.um.vpn.ikev2</string>
          <key>PayloadUUID</key><string>9F3A6C1D-5E28-4B7A-A0C4-3D8E2F6B1C33</string>
          <key>PayloadVersion</key><integer>1</integer>
          <key>PayloadDisplayName</key><string>UMU</string>
          <key>UserDefinedName</key><string>UMU</string>
          <key>VPNType</key><string>IKEv2</string>
          <key>IKEv2</key>
          <dict>
            <key>RemoteAddress</key><string>${cfg.umu.gateway}</string>
            <key>RemoteIdentifier</key><string>${cfg.umu.gateway}</string>
            <key>LocalIdentifier</key><string>${cfg.umu.username}</string>
            <key>AuthenticationMethod</key><string>None</string>
            <key>ExtendedAuthEnabled</key><integer>1</integer>
            <key>AuthName</key><string>${cfg.umu.username}</string>
            <!-- No fixed IKE/Child SA parameters: ares pins
                 aes256-sha256-modp1024, but macOS refuses to create the
                 service with DH group 2 ("could not create the VPN
                 service"); its default proposals (AES, SHA2, DH 14/19/20)
                 are negotiated with the server instead. -->
            <key>DisconnectOnIdle</key><integer>0</integer>
          </dict>
        </dict>
      </array>
    </dict>
    </plist>
    EOF
    ${pkgs.libplist}/bin/plistutil -i $out -o /dev/null
  '';

  # `umu-vpn on|off|toggle|status`. A profile-managed VPN is invisible to
  # `scutil --nc`, so connecting goes through two Shortcuts (the "Set VPN"
  # action), made once by hand in the Shortcuts app; status reads the IPsec
  # interface, which gets a UMU address (155.54.x.x) while connected.
  umu-vpn = pkgs.writeShellScriptBin "umu-vpn" ''
    on="UMU VPN conectar"
    off="UMU VPN desconectar"
    connected() { /sbin/ifconfig | /usr/bin/grep -q "inet 155\.54\."; }
    run() {
      if ! /usr/bin/shortcuts list | /usr/bin/grep -qxF "$1"; then
        echo "umu-vpn: falta el atajo \"$1\" en la app Atajos" >&2
        echo "  Nuevo atajo > acción \"Establecer VPN\" > UMU > $2" >&2
        exit 1
      fi
      /usr/bin/shortcuts run "$1"
    }
    wait_for() { # 1 = connected, 0 = disconnected; up to 15 s
      for _ in $(seq 30); do
        if connected; then [ "$1" = 1 ] && return 0; else [ "$1" = 0 ] && return 0; fi
        sleep 0.5
      done
      return 1
    }
    case "''${1:-status}" in
      on) run "$on" Conectar && wait_for 1 && echo "UMU VPN: conectada" || { echo "UMU VPN: no ha conectado" >&2; exit 1; } ;;
      off) run "$off" Desconectar && wait_for 0 && echo "UMU VPN: desconectada" ;;
      toggle) if connected; then exec "$0" off; else exec "$0" on; fi ;;
      status) if connected; then echo "UMU VPN: conectada"; else echo "UMU VPN: desconectada"; fi ;;
      *) echo "uso: umu-vpn {on|off|toggle|status}" >&2; exit 2 ;;
    esac
  '';

  citadel = pkgs.writeShellScriptBin "citadel-vpn" ''
    # Cisco AnyConnect to ${cfg.citadel.server}; Ctrl+C disconnects
    exec sudo ${pkgs.openconnect}/bin/openconnect --protocol=anyconnect \
      --script "${pkgs.vpn-slice}/bin/vpn-slice" \
      ${cfg.citadel.server} "$@"
  '';
in {
  options.athena.vpn = {
    umu = {
      gateway = lib.mkOption {
        type = lib.types.str;
        default = "vpn.um.es";
      };
      username = lib.mkOption {
        type = lib.types.str;
        description = "UMU account (user@um.es).";
      };
    };
    citadel.server = lib.mkOption {
      type = lib.types.str;
      default = "cdel.c-lab.ee";
    };
  };

  config = {
    environment.systemPackages = [umu-vpn citadel pkgs.openconnect];

    system.activationScripts.postActivation.text = lib.mkAfter ''
      # --- UMU VPN profile: open it for installation when it changes ---
      marker=/var/db/.umu-vpn-profile
      if [ "$(cat "$marker" 2>/dev/null)" != "${profile}" ]; then
        dest="/Users/${user}/Downloads/UMU-VPN.mobileconfig"
        install -m 0644 -o ${user} "${profile}" "$dest"
        sudo -u ${user} /usr/bin/open "$dest" || true
        echo "${profile}" > "$marker"
        echo >&2 "UMU VPN: approve it in System Settings > General > Device Management"
      fi
    '';
  };
}
