# Repo tasks. `just` with no argument lists them.
#
# Hosts are read from the flake rather than hardcoded, so adding a host to
# nixosConfigurations is enough - nothing here needs updating.

default:
    @just --list

# Every host in the flake, one per line.
hosts:
    @nix eval --raw --apply 'cs: builtins.concatStringsSep "\n" (builtins.attrNames cs) + "\n"' .#nixosConfigurations

# Rebuild and activate this machine.
switch:
    nh os switch .

# Build this machine without activating, then show what would change.
test:
    nh os build .
    nvd diff /run/current-system result

# Evaluate every host - catches a host breaking on a nixpkgs bump. CI runs this.
eval-all:
    #!/usr/bin/env bash
    set -uo pipefail
    fail=0
    # Enumerated inline rather than via `just hosts`, so the recipe does not
    # depend on just being on PATH inside its own subshell.
    hosts=$(nix eval --raw --apply 'cs: builtins.concatStringsSep " " (builtins.attrNames cs)' .#nixosConfigurations 2>/dev/null)
    for h in $hosts; do
      printf '%-12s ' "$h"
      if nix eval --raw ".#nixosConfigurations.$h.config.system.build.toplevel.drvPath" >/dev/null 2>&1; then
        echo OK
      else
        echo FAIL; fail=1
      fi
    done
    exit $fail

# Why did a host fail to evaluate? Full error for one host.
why host:
    nix eval --raw ".#nixosConfigurations.{{host}}.config.system.build.toplevel.drvPath"

# Nix linters. statix finds antipatterns, deadnix finds unused bindings.
lint:
    statix check .
    deadnix --fail .

# Apply the fixes statix can make automatically.
lint-fix:
    statix fix .

fmt:
    nix fmt

check: fmt-check lint eval-all
    nix flake check

fmt-check:
    alejandra --check .

update:
    nix flake update
    just eval-all

# hermes (Raspberry Pi): build the bootable image for the USB stick.
hermes-image:
    nix build .#nixosConfigurations.hermes.config.system.build.sdImage -o result-hermes
    @ls -lh result-hermes/sd-image/

# hermes: build on ares, copy and activate over SSH (the Pi can't evaluate).
hermes-deploy target="jpolo@172.20.0.53":
    nixos-rebuild switch --flake .#hermes --target-host {{target}} --sudo

# Closure explorer for a host.
tree host="ares":
    nix-tree ".#nixosConfigurations.{{host}}.config.system.build.toplevel"

# Pick the Ollama Cloud account omp uses (1, 2 or 3; keys in sops). No argument: show the current one.
omp-account n="":
    #!/usr/bin/env bash
    set -euo pipefail
    f="${XDG_STATE_HOME:-$HOME/.local/state}/omp/ollama-account"
    if [ -z "{{n}}" ]; then
        echo "omp Ollama account: $(tr -d '[:space:]' < "$f" 2>/dev/null || echo 1)"
        exit 0
    fi
    case "{{n}}" in 1|2|3) ;; *) echo "use 1, 2 or 3" >&2; exit 1 ;; esac
    mkdir -p "$(dirname "$f")"
    printf '%s\n' "{{n}}" > "$f"
    echo "omp will use Ollama account {{n}} from its next start (OMP_OLLAMA_ACCOUNT=N overrides per run)"

gc days="30":
    sudo nix-collect-garbage --delete-older-than {{days}}d
    nix-collect-garbage --delete-older-than {{days}}d

# Switch omp's model roles. No argument: pick interactively (fzf with a live preview); with a name (ollama|claude|hybrid): apply directly.
omp-profile name="":
    #!/usr/bin/env bash
    set -euo pipefail
    dir=/etc/nixos/pi-agent-data/agent
    cfg="$dir/config.yml"
    name="{{name}}"
    norm() { yq -o=json -I=0 'sort_keys(.)' "$1"; }
    # Which profile matches what config.yml currently holds ("custom" if none).
    current=custom
    cur_json="$(yq -o=json -I=0 '.modelRoles | sort_keys(.)' "$cfg")"
    for f in "$dir"/profiles/*.yml; do
        [ "$(norm "$f")" = "$cur_json" ] && current="$(basename "$f" .yml)"
    done
    if [ -z "$name" ]; then
        names=$(ls "$dir/profiles" | sed 's/\.yml$//')
        if [ -t 0 ] && [ -t 1 ] && command -v fzf >/dev/null; then
            name=$(echo "$names" | sed "s/^$current\$/& (current)/" | fzf \
                --prompt='omp profile > ' --height=~60% --border --reverse \
                --header="current: $current   enter=apply  esc=cancel" \
                --preview="cat $dir/profiles/{1}.yml" \
                --preview-window=right,60% \
                --preview-label=' roles ' \
                | sed 's/ (current)$//') || { echo "cancelled"; exit 0; }
        elif [ -t 0 ]; then
            echo "current: $current"
            PS3="profile> "
            select name in $names; do [ -n "$name" ] && break; done
        else
            echo "current: $current   (profiles: $(echo $names))"
            exit 0
        fi
    fi
    p="$dir/profiles/$name.yml"
    [ -f "$p" ] || { echo "unknown profile '$name'" >&2; exit 1; }
    yq -i '.modelRoles = load("'"$p"'")' "$cfg"
    echo "omp profile: $current -> $name (applies to the next omp start)"
    yq '.modelRoles' "$cfg" | grep -v '^ *#' | column -t -s:

