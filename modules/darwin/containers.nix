{
  config,
  lib,
  pkgs,
  ...
}:
# Containers on macOS: every runtime runs a Linux VM underneath.
#
#   athena.containers.backend = "podman";    # default: open source
#   athena.containers.backend = "orbstack";  # fastest, least battery; free
#                                             # for personal use, paid for
#                                             # commercial use
#
# Either way `docker`, `docker compose`, `docker-compose` and lazydocker
# work as on ares:
#   - podman: `docker` is a shim to podman, and DOCKER_HOST points at the
#     podman machine's API socket (in $TMPDIR, stable per user) for the tools
#     that talk to the Docker API directly. Once: `podman machine init
#     --disk-size 40`; then `podman machine start` / `stop` (the VM is not
#     started at login, so it costs nothing while unused).
#   - orbstack: the cask brings its own docker CLI, compose and socket; open
#     OrbStack once, it starts on demand and idles itself.
let
  cfg = config.athena.containers;

  docker = pkgs.writeShellScriptBin "docker" ''exec ${pkgs.podman}/bin/podman "$@"'';
in {
  options.athena.containers.backend = lib.mkOption {
    type = lib.types.enum ["podman" "orbstack"];
    default = "podman";
    description = "Container runtime: podman (open source) or orbstack.";
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.backend == "podman") {
      environment.systemPackages = [pkgs.podman pkgs.docker-compose docker];
      environment.extraInit = ''
        export DOCKER_HOST="unix://''${TMPDIR%/}/podman/podman-machine-default-api.sock"
      '';
    })
    (lib.mkIf (cfg.backend == "orbstack") {
      homebrew.casks = ["orbstack"];
    })
  ];
}
