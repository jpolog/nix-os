{ pkgs, ... }:

let
  ompImageName = "omp-sandbox";
  ompImageTag = "${pkgs.omp.version}-browser1";
  ompImage = pkgs.dockerTools.streamLayeredImage {
    name = ompImageName;
    tag = ompImageTag;
    created = "1970-01-01T00:00:01Z";
    maxLayers = 120;

    contents = with pkgs; [
      omp
      bashInteractive
      coreutils
      dockerTools.caCertificates
      dockerTools.fakeNss
      dockerTools.binSh
      dockerTools.usrBinEnv
      git
      gh
      curl
      wget
      jq
      ripgrep
      fd
      findutils
      gnugrep
      gnused
      gawk
      diffutils
      patch
      which
      file
      less
      tree
      unzip
      zip
      gnutar
      gzip
      xz
      zstd
      nodejs
      bun
      python3
      uv
      go
      rustc
      cargo
      gcc
      gnumake
      cmake
      pkg-config
      chromium
      fontconfig
      dejavu_fonts
      noto-fonts
      noto-fonts-color-emoji
    ];

    fakeRootCommands = ''
      mkdir -p ./workspace ./home/omp ./tmp ./etc/nixos/pi-agent-data/library
      chmod 1777 ./workspace ./home/omp ./tmp
    '';

    config = {
      Entrypoint = [ "${pkgs.omp}/bin/omp" ];
      WorkingDir = "/workspace";
      Env = [
        "HOME=/home/omp"
        "LANG=C.UTF-8"
        "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
        "PI_CODING_AGENT_DIR=/home/omp/.omp/agent"
        "PI_LIBRARY_DIR=/etc/nixos/pi-agent-data/library"
        "PUPPETEER_EXECUTABLE_PATH=${pkgs.chromium}/bin/chromium"
        "SUPERPOWERS_DISABLE_TELEMETRY=1"
      ];
      Labels = {
        "org.opencontainers.image.title" = ompImageName;
        "org.opencontainers.image.version" = ompImageTag;
        "org.opencontainers.image.description" = "Nix-built Oh My Pi power-user sandbox";
      };
    };
  };
in

rec {
  # Standard OMP (runs directly on host - no sandboxing)
  omp = pkgs.writeShellApplication {
    name = "omp";
    runtimeInputs = with pkgs; [ bun nodejs curl coreutils gnugrep yq-go ];

    text = ''
      # Headroom 0.38 only redirects OMP's Anthropic provider. Extend its
      # managed models.yml with the matching OpenAI Codex endpoint. Headroom
      # has already backed up the original file, so `headroom unwrap omp`
      # restores this change together with its own override.
      models_file="''${PI_CODING_AGENT_DIR:-$HOME/.omp/agent}/models.yml"
      # shellcheck disable=SC2016
      if [ -f "$models_file" ] && grep -qF '# managed by `headroom wrap omp`' "$models_file"; then
        anthropic_proxy="$(yq -r '.providers.anthropic.baseUrl // ""' "$models_file")"
        if [ -n "$anthropic_proxy" ]; then
          export OMP_HEADROOM_CODEX_BASE_URL="''${anthropic_proxy%/}/v1"
          yq -i '.providers."openai-codex".baseUrl = strenv(OMP_HEADROOM_CODEX_BASE_URL)' "$models_file"
          unset OMP_HEADROOM_CODEX_BASE_URL
        fi
      fi

      if [ "''${OMP_SANDBOX:-0}" = "1" ]; then
        exec "${omp-sandbox}/bin/omp-sandbox" "$@"
      fi

      # ── Provider credentials ───────────────────────────────────────────
      # Rendered by sops-nix (sops.templates."omp-env") into a tmpfs-backed
      # file. Sourced here rather than from the login shell so the keys exist
      # only in omp's process.
      if [ -r "$HOME/.config/omp/env" ]; then
        # shellcheck disable=SC1091
        . "$HOME/.config/omp/env"
      fi

      # ── Ollama Cloud account selector ──────────────────────────────────
      # Account 1, 2 or 3 from $OMP_OLLAMA_ACCOUNT, else the state file
      # ''${XDG_STATE_HOME:-~/.local/state}/omp/ollama-account (written by
      # `just omp-account N` in /etc/nixos; ~/.config/omp is root-owned by
      # sops-nix), else 1. Switching accounts needs no rebuild; the keys stay in sops.
      ollama_account_file="''${XDG_STATE_HOME:-$HOME/.local/state}/omp/ollama-account"
      ollama_account="''${OMP_OLLAMA_ACCOUNT:-}"
      if [ -z "$ollama_account" ] && [ -r "$ollama_account_file" ]; then
        ollama_account="$(tr -d '[:space:]' < "$ollama_account_file")"
      fi
      case "''${ollama_account:-1}" in
        2) ollama_key="''${OLLAMA_KEY_2:-}" ;;
        3) ollama_key="''${OLLAMA_KEY_3:-}" ;;
        *) ollama_key="''${OLLAMA_KEY_1:-}" ;;
      esac
      if [ -n "$ollama_key" ]; then
        export OLLAMA_API_KEY="$ollama_key"
        export OLLAMA_CLOUD_API_KEY="$ollama_key"
      fi
      unset OLLAMA_KEY_1 OLLAMA_KEY_2 OLLAMA_KEY_3 ollama_key ollama_account ollama_account_file

      export SUPERPOWERS_DISABLE_TELEMETRY=1
      export PI_LIBRARY_DIR=/etc/nixos/pi-agent-data/library

      # ── Power-user update & tag handling ───────────────────────────────
      # Fast launches by default (~1s cached). When running `omp update` or
      # with OMP_LATEST=1, fetch the latest package from npm to refresh the cache.
      TARGET_PKG="@oh-my-pi/pi-coding-agent"
      if [ "''${OMP_LATEST:-0}" = "1" ] || [ "''${1:-}" = "update" ]; then
        TARGET_PKG="@oh-my-pi/pi-coding-agent@latest"
        for arg in "$@"; do
          if [ "$arg" = "--canary" ]; then
            TARGET_PKG="@oh-my-pi/pi-coding-agent@canary"
            break
          fi
        done
      fi

      exec bunx --bun "$TARGET_PKG" "$@"
    '';
  };

  # Sandboxed OMP - runs in Docker with current directory mounted
  omp-sandbox = pkgs.writeShellApplication {
    name = "omp-sandbox";
    runtimeInputs = with pkgs; [ docker coreutils ];

    text = ''
      set -euo pipefail

      WORKSPACE="$(pwd)"
      if [ "''${1:-}" = "--workspace" ]; then
        if [ "$#" -lt 2 ]; then
          echo "Error: --workspace requires a directory" >&2
          exit 2
        fi
        WORKSPACE="$2"
        shift 2
      elif [ "$#" -gt 0 ] && [ -d "$1" ]; then
        WORKSPACE="$1"
        shift
      fi

      WORKSPACE="$(cd "$WORKSPACE" 2>/dev/null && pwd)" || {
        echo "Error: Directory '$WORKSPACE' does not exist" >&2
        exit 1
      }

      # Provider credentials, same source as the unsandboxed wrapper.
      if [ -r "$HOME/.config/omp/env" ]; then
        # shellcheck disable=SC1091
        . "$HOME/.config/omp/env"
      fi

      # ── Ollama Cloud account selector ──────────────────────────────────
      # Account 1, 2 or 3 from $OMP_OLLAMA_ACCOUNT, else the state file
      # ''${XDG_STATE_HOME:-~/.local/state}/omp/ollama-account (written by
      # `just omp-account N` in /etc/nixos; ~/.config/omp is root-owned by
      # sops-nix), else 1. Switching accounts needs no rebuild; the keys stay in sops.
      ollama_account_file="''${XDG_STATE_HOME:-$HOME/.local/state}/omp/ollama-account"
      ollama_account="''${OMP_OLLAMA_ACCOUNT:-}"
      if [ -z "$ollama_account" ] && [ -r "$ollama_account_file" ]; then
        ollama_account="$(tr -d '[:space:]' < "$ollama_account_file")"
      fi
      case "''${ollama_account:-1}" in
        2) ollama_key="''${OLLAMA_KEY_2:-}" ;;
        3) ollama_key="''${OLLAMA_KEY_3:-}" ;;
        *) ollama_key="''${OLLAMA_KEY_1:-}" ;;
      esac
      if [ -n "$ollama_key" ]; then
        export OLLAMA_API_KEY="$ollama_key"
        export OLLAMA_CLOUD_API_KEY="$ollama_key"
      fi
      unset OLLAMA_KEY_1 OLLAMA_KEY_2 OLLAMA_KEY_3 ollama_key ollama_account ollama_account_file

      # Check Docker is available
      if ! docker info >/dev/null 2>&1; then
        echo "Error: Docker daemon is not running" >&2
        exit 1
      fi

      IMAGE="''${PI_SANDBOX_IMAGE:-${ompImageName}:${ompImageTag}}"
      if [ -z "''${PI_SANDBOX_IMAGE:-}" ] && ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
        echo "Loading Nix-built OMP sandbox image $IMAGE..." >&2
        ${ompImage} | docker load >/dev/null
      fi

      mount_args=(
        --mount "type=bind,src=$WORKSPACE,dst=/workspace"
        --mount "type=bind,src=$HOME/.omp,dst=/home/omp/.omp"
        --mount "type=bind,src=$HOME/.omp/library,dst=/etc/nixos/pi-agent-data/library,readonly"
      )

      # Pass through API keys
      env_args=(
        -e "OLLAMA_CLOUD_API_KEY=''${OLLAMA_CLOUD_API_KEY:-}"
      )

      # Dynamic TTY allocation
      tty_args=()
      if [ -t 0 ]; then
        tty_args+=(-it)
      else
        tty_args+=(-i)
      fi

      exec docker run --rm \
        "''${tty_args[@]}" \
        "''${mount_args[@]}" \
        "''${env_args[@]}" \
        --user "$(id -u):$(id -g)" \
        --cap-drop ALL \
        --security-opt no-new-privileges:true \
        --pids-limit "''${PI_SANDBOX_PIDS_LIMIT:-1024}" \
        --memory "''${PI_SANDBOX_MEMORY:-8g}" \
        --shm-size "''${PI_SANDBOX_SHM_SIZE:-1g}" \
        --network host \
        --name "omp-$$" \
        "$IMAGE" \
        "$@"
    '';
  };
}
