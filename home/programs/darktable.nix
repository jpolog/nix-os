{ config, pkgs, lib, ... }:

with lib;

# darktable on the workstation, wired to the homelab's darktable-web server (apollo:8110):
#   - darktable pinned to the server's version (5.6.2) so XMP history is read the same way on both sides
#   - `dtw`: CLI to check a project out, edit it locally and push the XMPs back as new versions
#   - a lighttable Lua module ("darktable-web") with the same two actions
#   - darktablerc defaults kept in place by `dtw configure` (darktablerc stays a normal mutable file)
# The API token is NOT in the repo: create a device in the web UI (Ajustes -> Equipos de edicion) and run `dtw login`.
let
  cfg = config.programs.darktable-web;

  # nixpkgs-unstable (locked 2026-11) ships 5.6.0; the server's darktable-cli is 5.6.2. Same minor, so history/XMP are
  # compatible either way; this overrides only version+src so the two match exactly. Checked against the locked
  # package.nix: no patches, postPatch only touches tools/generate_styles_string.sh (present in 5.6.2), the release
  # tarball bundles rawspeed/LibRaw/lua-scripts like 5.6.0's, and 5.6.0 -> 5.6.2 changes no CMake option or dependency
  # (only a Windows manifest). versionCheckHook picks up the overridden version. Hash = sha256 of the official tarball.
  # Set exactVersion = false to use the binary-cached nixpkgs build instead (no local compile).
  darktable =
    if cfg.exactVersion then
      pkgs.darktable.overrideAttrs (old: rec {
        version = "5.6.2";
        src = pkgs.fetchurl {
          url = "https://github.com/darktable-org/darktable/releases/download/release-${version}/darktable-${version}.tar.xz";
          hash = "sha256-0tqSxnBAHTULV2Qx8h5YvuQDSOH1B4IBqKG4wnBYWDQ=";
        };
      })
    else
      pkgs.darktable;

  dtw = pkgs.writers.writePython3Bin "dtw" { doCheck = false; } (builtins.readFile ./darktable-web/dtw.py);

  luaPlugin =
    builtins.replaceStrings [ "@DTW@" ] [ "${dtw}/bin/dtw" ] (builtins.readFile ./darktable-web/dtweb.lua);

  dtwConfig = {
    servers = cfg.servers;
    library = "${config.home.homeDirectory}/${cfg.libraryDir}";
    luts = "${config.xdg.dataHome}/darktable-web/luts";
    darktable = "${darktable}/bin/darktable";
    darktable_cli = "${darktable}/bin/darktable-cli";
    token_file = "${config.xdg.configHome}/dtw/token";
  };
in
{
  options.programs.darktable-web = {
    enable = mkEnableOption "darktable + dtw client for the homelab darktable-web server";

    exactVersion = mkOption {
      type = types.bool;
      default = true;
      description = "Build darktable 5.6.2 (the server's version) instead of the nixpkgs one (5.6.0, cached).";
    };

    servers = mkOption {
      type = types.listOf types.str;
      # Tailscale only. The server speaks plain HTTP and every request carries the
      # Bearer token, so it must only ever travel inside the WireGuard tunnel.
      # The full MagicDNS name resolves only through Tailscale's resolver: with
      # Tailscale down it fails closed. No LAN IP (172.20.0.43) or bare "apollo":
      # on a foreign network those could reach another host and leak the token.
      default = [ "http://apollo.hippo-pentatonic.ts.net:8110" ];
      description = "darktable-web base URLs, tried in order (first that answers wins). Keep them Tailscale-only.";
    };

    libraryDir = mkOption {
      type = types.str;
      default = "Pictures/darktable-web";
      description = "Where projects are checked out, relative to $HOME.";
    };
  };

  config = mkIf cfg.enable {
    # Lua support is on in the nixpkgs build (lua5_4 in buildInputs, USE_LUA defaults to ON)
    home.packages = [ darktable dtw ];

    xdg.configFile."dtw/config.json".text = builtins.toJSON dtwConfig;
    xdg.configFile."darktable/lua/dtweb.lua".text = luaPlugin;

    # darktablerc / luarc are rewritten by darktable itself, so they are not symlinks: `dtw configure` sets only the keys
    # it cares about (write_sidecar_files, run_crawler_on_start, lut3d def_path) and the `require "dtweb"` line, and skips
    # everything while darktable is running (it would overwrite the file on exit).
    # offline (never contacts the server) and never fails the activation
    home.activation.dtwConfigure = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${dtw}/bin/dtw configure --quiet </dev/null || true
    '';
  };
}
