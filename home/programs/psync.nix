{
  config,
  lib,
  pkgs,
  ...
}:
# psync: on-demand two-way sync of ~/Projects (and the Claude Code / omp
# conversations recorded in them) with the other machine. See psync.sh.
let
  cfg = config.programs.psync;

  psync = pkgs.writeShellApplication {
    name = "psync";
    runtimeInputs = with pkgs; [unison fzf openssh coreutils findutils gnused gawk];
    # $HOME in single quotes is meant for the remote shell, and the remote
    # commands are built locally on purpose
    excludeShellChecks = ["SC2016" "SC2029"];
    # Defaults the environment can override (PSYNC_REMOTE=other-host psync).
    # Non-interactive SSH may not have the Nix profile on PATH, hence the
    # full path to the remote unison.
    text =
      ''
        : "''${PSYNC_REMOTE:=${cfg.remote}}"
        : "''${PSYNC_SERVERCMD:=/etc/profiles/per-user/${config.home.username}/bin/unison}"
      ''
      + builtins.readFile ./psync.sh;
  };
in {
  options.programs.psync = {
    enable = lib.mkEnableOption "psync (sync ~/Projects with another machine on demand)";
    remote = lib.mkOption {
      type = lib.types.str;
      example = "ares";
      description = "SSH host of the other machine.";
    };
  };

  # unison itself too: the other machine runs it as the server
  config = lib.mkIf cfg.enable {
    home.packages = [psync pkgs.unison];
  };
}
