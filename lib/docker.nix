# Reusable OCI image builders.
#
# Everything here goes through `dockerTools.buildLayeredImage` /
# `streamLayeredImage` rather than the older `buildImage`:
#
#   * no Docker daemon and no `FROM` base image are involved -- the closure of
#     the packages you list *is* the image, so nothing unreferenced ships;
#   * each store path becomes its own layer, so rebuilding after a source
#     change re-uploads only the layers that actually differ;
#   * `created` defaults to the Unix epoch, which keeps the image hash
#     reproducible. Pass `created = "now"` only when you genuinely want the
#     build timestamp (it makes the output non-reproducible).
#
# `streamLayeredImage` writes a script that pipes the tarball straight into
# `docker load`, so a multi-GB image never has to be materialised in the Nix
# store. Prefer it for anything large.
{ pkgs, lib ? pkgs.lib }:

let
  inherit (pkgs) dockerTools;

  # Args shared by both the built and the streamed variant.
  mkArgs =
    { name
    , tag ? "latest"
    , packages ? [ ]
    , # Extra store paths to add verbatim (config files, `dockerTools.*` helpers).
      extraContents ? [ ]
    , entrypoint ? [ ]
    , cmd ? [ ]
    , env ? { }
    , workdir ? "/workspace"
    , ports ? [ ]
    , # Run as an unprivileged user. `fakeNss` provides the matching
      # /etc/passwd, /etc/group and /etc/nsswitch.conf entries.
      user ? "65534:65534"
    , labels ? { }
    , maxLayers ? 100
    , created ? "1970-01-01T00:00:01Z"
    , includeShell ? true
    , extraCommands ? ""
    }:
    let
      base =
        [
          dockerTools.caCertificates # /etc/ssl/certs -> real TLS verification
          dockerTools.fakeNss # /etc/passwd + /etc/group for the nobody user
        ]
        ++ lib.optionals includeShell [
          pkgs.bashInteractive
          pkgs.coreutils
          dockerTools.usrBinEnv # /usr/bin/env, for `#!/usr/bin/env` scripts
          dockerTools.binSh
        ];

      contents = base ++ packages ++ extraContents;

      defaultEnv = {
        PATH = "/bin:/usr/bin";
        SSL_CERT_FILE = "/etc/ssl/certs/ca-bundle.crt";
        NIX_SSL_CERT_FILE = "/etc/ssl/certs/ca-bundle.crt";
        LANG = "C.UTF-8";
      };

      envList = lib.mapAttrsToList (k: v: "${k}=${toString v}") (defaultEnv // env);
    in
    {
      inherit name tag contents maxLayers created;

      # `buildLayeredImage` runs this in the image root before packing.
      fakeRootCommands = ''
        mkdir -p .${workdir} ./tmp
        chmod 1777 ./tmp
      ''
      + extraCommands;
      enableFakechroot = true;

      config = {
        Env = envList;
        WorkingDir = workdir;
        Labels = {
          "org.opencontainers.image.title" = name;
        }
        // labels;
      }
      // lib.optionalAttrs (entrypoint != [ ]) { Entrypoint = entrypoint; }
      // lib.optionalAttrs (cmd != [ ]) { Cmd = cmd; }
      // lib.optionalAttrs (user != null) { User = user; }
      // lib.optionalAttrs (ports != [ ]) {
        ExposedPorts = lib.listToAttrs (map (p: lib.nameValuePair "${toString p}/tcp" { }) ports);
      };
    };
in
rec {
  # Produces an image tarball in the store: `docker load < result`.
  mkImage = args: dockerTools.buildLayeredImage (mkArgs args);

  # Produces a script that streams the image: `./result | docker load`.
  # Cheaper for large closures -- the tarball is never written to /nix/store.
  mkStreamedImage = args: dockerTools.streamLayeredImage (mkArgs args);

  # Turn a mkShell-style dev environment into a container with the same tools.
  # `devShell.buildInputs`/`nativeBuildInputs` are reused directly (mkShell puts
  # `packages = [...]` into nativeBuildInputs and `buildInputs = [...]` into
  # buildInputs, so both have to be read), which is what stops the shell and the
  # image from drifting apart.
  devArgs =
    { devShell, ... }@args:
    (removeAttrs args [ "devShell" ])
    // {
      packages =
        (args.packages or [ ])
        ++ (devShell.buildInputs or [ ])
        ++ (devShell.nativeBuildInputs or [ ]);
      cmd = args.cmd or [ "/bin/bash" ];
    };

  mkDevImage = args: mkImage (devArgs args);
  mkDevStreamedImage = args: mkStreamedImage (devArgs args);
}
