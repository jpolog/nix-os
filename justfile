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
    sudo nh os switch .

# Build this machine without activating, then show what would change.
test:
    sudo nh os build .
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

# Closure explorer for a host.
tree host="ares":
    nix-tree ".#nixosConfigurations.{{host}}.config.system.build.toplevel"

gc days="30":
    sudo nix-collect-garbage --delete-older-than {{days}}d
    nix-collect-garbage --delete-older-than {{days}}d
