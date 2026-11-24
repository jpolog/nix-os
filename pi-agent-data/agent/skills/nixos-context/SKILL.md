---
name: nixos-context
description: Provides global context to all agents that they are running in NixOS, allowing them to execute tools via temporal shells.
globs:
  - "**/*"
alwaysApply: true
---

# Environment Context: NixOS

You are running on **NixOS**. This is a purely functional Linux distribution where standard global paths (like `/bin/bash` or `/usr/bin/node`) do not exist.

## Executing Tools & Commands
Because standard tools might not be globally installed, you have the superpower to spawn **temporal shells** with any package you need using `nix-shell`.

If you need a tool (like `python`, `nmap`, `jq`, `ffmpeg`, `gcc`, etc.) and it is not in the path, **do not fail**. Instead, execute it temporarily using:

```bash
nix-shell -p <package_name> --run "<command>"
```

**Examples:**
- Running a python script: `nix-shell -p python3 --run "python3 script.py"`
- Using jq: `nix-shell -p jq --run "cat file.json | jq ."`
- Compiling C: `nix-shell -p gcc --run "gcc -o out main.c"`

## Nix Development Environments
If the workspace has a `flake.nix` or `shell.nix`, you can execute commands within that project's specific environment by running:
```bash
nix develop -c <command>
```

Always leverage these capabilities to execute code, test scripts, and debug issues autonomously.
