{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.programs.ai-tools;
  omp = pkgs.callPackage ./omp-wrapper.nix { };

  headroomEnv = {
    # Cache-first coding posture: preserve stable provider prefixes while
    # compressing only the newest waste-heavy observation delta.
    # `headroom wrap` restarts a proxy whose profile differs from this, so
    # the shell and the systemd proxy must agree.
    HEADROOM_SAVINGS_PROFILE = "coding";
    # uv-managed Python does not discover NixOS's CA bundle automatically.
    # Headroom needs this for its upstream Codex WebSocket transport.
    SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    NIX_SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
  };
in

{
  options.programs.ai-tools = {
    enable = mkEnableOption "AI development tools";
    headroom.enable = mkEnableOption "Headroom proxy wrappers for AI CLIs";

    tools = {
      antigravity-cli.enable = mkEnableOption "Antigravity CLI";
      github-copilot-cli.enable = mkEnableOption "GitHub Copilot CLI";
      claude-code.enable = mkEnableOption "Claude Code";
      pi-coding-agent.enable = mkEnableOption "Pi Coding Agent (omp)";
      codex.enable = mkEnableOption "Codex CLI";
    };
  };

  config = mkIf cfg.enable {
    home.sessionVariables = mkIf cfg.headroom.enable headroomEnv;

    # Persistent proxy on 127.0.0.1:8787. `headroom wrap` reuses a healthy
    # proxy on that port and only stops proxies it started itself, so
    # clients whose config still points at 8787 (e.g. omp's managed
    # models.yml) keep working after a wrapped session exits.
    systemd.user.services.headroom-proxy = mkIf (cfg.headroom.enable && pkgs.stdenv.hostPlatform.isLinux) {
      Unit = {
        Description = "Headroom LLM optimization proxy";
        After = [ "network-online.target" ];
        # Headroom is installed with `uv tool`, not packaged in Nix.
        ConditionPathExists = "%h/.local/bin/headroom";
      };

      Service = {
        ExecStart = "%h/.local/bin/headroom proxy --host 127.0.0.1 --port 8787";
        Environment = mapAttrsToList (name: value: "${name}=${value}") headroomEnv;
        Restart = "on-failure";
        RestartSec = 5;
      };

      Install = {
        WantedBy = [ "default.target" ];
      };
    };

    # Same proxy on macOS, as a launchd agent. The script waits for the
    # `uv tool` install instead of failing in a restart loop before it exists.
    launchd.agents.headroom-proxy = mkIf (cfg.headroom.enable && pkgs.stdenv.hostPlatform.isDarwin) {
      enable = true;
      config = {
        ProgramArguments = [
          "/bin/sh"
          "-c"
          ''/bin/wait4path "$HOME/.local/bin/headroom" && exec "$HOME/.local/bin/headroom" proxy --host 127.0.0.1 --port 8787''
        ];
        EnvironmentVariables = headroomEnv;
        RunAtLoad = true;
        KeepAlive = true;
        ThrottleInterval = 5;
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/headroom-proxy.log";
      };
    };

    home.packages = with pkgs; [
    ] ++ (lib.optionals cfg.headroom.enable [
      uv
      python313
    ]) ++ (lib.optionals cfg.tools.antigravity-cli.enable [
      antigravity-cli
    ]) ++ (lib.optionals cfg.tools.github-copilot-cli.enable [
      github-copilot-cli
    ]) ++ (lib.optionals cfg.tools.claude-code.enable [
      claude-code
    ]) ++ (lib.optionals cfg.tools.pi-coding-agent.enable [
      omp.omp
      omp.omp-sandbox
    ]) ++ (lib.optionals cfg.tools.codex.enable [
      codex
    ]);

    # Codex's agents command looks for the daemon executable at this fixed path.
    # Keep it managed by Nix instead of installing a second Codex copy.
    home.file.".codex/packages/standalone/current/codex" = mkIf cfg.tools.codex.enable {
      source = "${pkgs.codex}/bin/codex";
    };

    home.file.".pi/agent" = mkIf cfg.tools.pi-coding-agent.enable {
      source = config.lib.file.mkOutOfStoreSymlink "/etc/nixos/pi-agent-data";
    };

    home.file.".omp" = mkIf cfg.tools.pi-coding-agent.enable {
      source = config.lib.file.mkOutOfStoreSymlink "/etc/nixos/pi-agent-data";
    };

    home.shellAliases = mkMerge [
      (mkIf cfg.tools.antigravity-cli.enable { 
        gemini = "agy"; 
        antigravity-cli = "agy";
      })
      (mkIf cfg.tools.pi-coding-agent.enable { 
        pi = "omp"; 
        pp = "OMP_SANDBOX=1 omp";
      })
    ];

    programs.zsh.initContent = mkIf cfg.headroom.enable (builtins.readFile ./headroom.zsh);
  };
}
