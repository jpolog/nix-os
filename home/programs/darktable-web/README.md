# darktable-web client (`dtw`) for ares

Edit projects of the homelab darktable-web server (apollo, `:8110`) in a local darktable 5.6.x.
Traffic goes over Tailscale only (`apollo.hippo-pentatonic.ts.net`): the API is plain HTTP with a Bearer token.
Enabled with `programs.darktable-web.enable = true;` (see `home/programs/darktable.nix`, on in `home/users/jpolo.nix`).

## One-time setup

1. In the web UI: Ajustes -> Equipos de edicion -> add a device (e.g. `ares`). The token is shown once.
2. On ares: `dtw login` and paste it (stored in `~/.config/dtw/token`, mode 600; not in the repo).
3. `dtw sync-luts` (HaldCLUT folder, incremental; also sets the darktablerc key below).
4. Open darktable once, close it, then `dtw sync-styles` (writes the server's styles into `~/.config/darktable/data.db`,
   only while darktable is closed, after a backup `data.db.dtw-bak-*`; it only ever replaces/removes styles that it
   imported itself: a style of yours with the same name is skipped with a warning unless `--replace-own`).

## Daily use

    dtw list                      # projects on the server (lock state included)
    dtw open <pid>                # check out the newest version (locks it) + launch darktable on the folder
    dtw pull <pid> [vid..|--orig|--all] [--no-lock]
    dtw status                    # local XMPs changed since the pull
    dtw push [<pid>|<folder>|--all] [--export] [--keep] [--label NAME]
                                  # each changed XMP -> a NEW server version; --export renders locally with
                                  # darktable-cli and uploads that JPEG instead of re-rendering on the server

Projects live in `~/Pictures/darktable-web/<name>__<pid>/` with a `.dtw.json` state file. Local edits are never
overwritten: `dtw pull` refuses to replace a modified XMP unless `--force` (which backs it up first).
Inside darktable, the lighttable right panel has a "darktable-web" module (list / bring project / send to server). It is
loaded from `luarc` with `pcall(require, "dtweb")` (added by `dtw configure`), does nothing at startup and runs `dtw`
through `darktable.control.execute`, so a missing `dtw` or an unreachable server never blocks or breaks darktable.

## darktablerc keys (kept by `dtw configure`, run on every home-manager activation while darktable is closed)

    plugins/darkroom/lut3d/def_path=~/.local/share/darktable-web/luts   # HaldCLUT styles store paths relative to this
    write_sidecar_files=after edit
    run_crawler_on_start=TRUE

The `lut3d` module params hold the LUT path *relative* to `plugins/darkroom/lut3d/def_path` (e.g. `Color/Fuji/Fuji Velvia 50.png`);
the server uses `/luts` for the same key, so styles behave identically on both sides.
