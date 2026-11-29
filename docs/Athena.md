# Athena

MacBook Pro (Apple Silicon), work and PhD. nix-darwin + Home Manager from the
same flake as the NixOS hosts.

| | |
|---|---|
| Config | `hosts/athena/configuration.nix` (system, apps), `hosts/athena/home.nix` (jpolo) |
| Shared macOS modules | `modules/darwin/` |
| Repo location on the Mac | `~/nixos` (not `/etc/nixos`) |
| Rebuild | `nos` (= `nh darwin switch`) |
| Window manager | AeroSpace (auto-tiling, instant); `athena.windowManager` |
| Keyboard | kanata, same layout as ares (`modules/keyboard/kanata-layout.nix`) |

## What lives where

- **CLI tools, shell, editor**: Nix (Home Manager). Same zsh/starship/tmux/
  LazyVim config as ares.
- **GUI apps**: Homebrew casks declared in `homebrew.casks`, plus App Store
  apps in `homebrew.masApps`. `cleanup = "zap"`: anything installed by hand
  through Homebrew is removed on the next switch, so add it to the config.
- **Project toolchains** (Python, Node, Rust, kubectl, terraform...): per
  project dev-shells via direnv, never global.

## First install

1. **Xcode Command Line Tools** (clang for treesitter, git):
   `xcode-select --install`
2. **Nix** (upstream installer; nix-darwin manages the daemon):
   `curl -L https://nixos.org/nix/install | sh -s -- --daemon`
   then open a new terminal.
3. **Clone the repo**:
   `nix shell nixpkgs#git -c git clone <repo-url> ~/nixos`
4. **First switch** (afterwards just `nos`):
   `sudo nix --extra-experimental-features 'nix-command flakes' run nix-darwin -- switch --flake ~/nixos#athena`
   - nix-darwin moves `/etc/zshrc`, `/etc/bashrc` and `/etc/nix/nix.conf`
     aside as `*.before-nix-darwin` the first time; if it refuses, rename
     them by hand and run again.
   - AutoFirma's and Office's installers ask for your password once.
5. **App Store apps** (`homebrew.masApps`, empty for now): `mas` can only
   install apps your Apple ID already obtained once, so click *Get* in the
   App Store first, then add the id and `nos`.
6. **Log out and back in** so Dock, Finder and keyboard settings apply.

## One-time approvals (macOS asks for these, nix cannot)

| What | Where |
|---|---|
| Karabiner driver (for kanata) | System Settings > General > Login Items & Extensions > Driver Extensions: enable *Karabiner-VirtualHIDDevice-Manager* |
| kanata | Privacy & Security > Input Monitoring **and** Accessibility: add the kanata store binary (`readlink -f /run/current-system/sw/bin/kanata`; *+*, then Cmd+Shift+G to paste the path). Not the Karabiner entry. Again after kanata updates. Progress in `/Library/Logs/kanata.log` |
| Window manager | Privacy & Security > Accessibility: allow *AeroSpace* (or *paneru* if you switch, then `launchctl kickstart -k gui/$(id -u)/com.github.karinushka.paneru`) |
| Homerow | Allow Accessibility and finish its onboarding. Shortcuts come from nix (`hosts/athena/home.nix`): Caps+F = click hints, Caps+/ = search, Caps+G = scroll (kanata sends Hyper+F/S/G). Restart Homerow after a switch that changes them. If it freezes: menu bar icon > Quit, or `ssh athena pkill Homerow` |
| Bitwarden SSH agent | Bitwarden > Settings > SSH agent: enable (keys live in the vault) |
| Syncthing vault | http://127.0.0.1:8384: add the ares device, accept the *Knowledge Base* folder into `~/Vault` |
| Spotlight clipboard | System Settings > Spotlight: enable clipboard history |

## Keyboard

kanata with the layout shared with ares (`modules/keyboard/kanata-layout.nix`,
documented at the top of that file). Hold: Caps = control layer (Esc on
tap), `a`/`;` = Ctrl, `s`/`l` = Cmd, `d` = tmux layer, `k` = numpad
(held alone it repeats `k`), `.` = symbols.

- `l`+`w` closes, `k`+`l`+`e` = Cmd+8 (workspace 8 with AeroSpace)
- `d`+`k` = tmux window 5 (`d` + `u i o / j k l / m , .` = windows 7-9/4-6/1-3)
- `k` + left hand = digits (`w e r / s d f / x c v` = 7 8 9 / 4 5 6 / 1 2 3,
  `z` = 0): press and release the first digit within 300 ms of `k`

US and Spanish input sources; switch with the Globe key or Caps+Space
(kanata sends Ctrl+Option+Space, macOS's "next input source"; works on
keyboards without a Globe key). Ctrl+Space is left to LazyVim: hold `a`/`;`
+ Space.

## Window manager: Hyprland keys with Cmd as Super

athena runs AeroSpace (`athena.windowManager = "aerospace"`; `"none"` leaves
macOS's own window management and none of the keys below). New windows
tile automatically: two side by side, closing one gives the other the full
screen.

On ares `altwin:swap_alt_win` puts Super next to the space bar; on the Mac
that key is Cmd, so the thumb does the same thing. Binds that would take an
everyday macOS shortcut move to **Cmd+Ctrl+same key**, except a few kept as
on ares by choice (Cmd+B, Cmd+=/-, Cmd+,/.). Cmd+C/V/X/W/Q/Space keep their
macOS meaning (copy, paste, cut, close, quit, Spotlight).

Keys are by position on the US layout: with the Spanish input source `-`
is the key right of `.`, `=` the `¡` key and `/` the `-` key.

| Hyprland (ares) | athena (AeroSpace) | Action |
|---|---|---|
| Super+Return | Cmd+Return | Terminal (Ghostty) |
| Super+Y | Cmd+Y | tmux-sessionizer (floating) |
| Super+D | Cmd+D | lazydocker (floating) |
| Super+Shift+T | Cmd+Ctrl+T | btop (floating) |
| Super+Alt+Space | Cmd+Alt+Space | nix-search (floating) |
| Super+Space | Cmd+Space | Launcher (Spotlight) |
| Super+B | Cmd+B | Safari |
| Super+O | Cmd+Ctrl+O | Obsidian |
| Super+Shift+E | Cmd+Shift+E | Outlook |
| Super+Shift+F | Cmd+Shift+F | Finder (home) |
| Super+Ctrl+Shift+L | Cmd+Ctrl+Shift+L | Lock |
| Super+H/J/K/L | Cmd+H/J/K/L | Focus left/down/up/right |
| Super+, / Super+. | Cmd+, / Cmd+. | Previous / next window (wraps) |
| Super+Shift+H/J/K/L | Cmd+Shift+H/J/K/L | Move window |
| Super+1..0 | Cmd+1..0 | Workspace 1-10 |
| Super+Shift+1..0 | Cmd+Shift+1..0 | Move window to workspace |
| Super+Tab | Cmd+Ctrl+Tab | Previous workspace |
| Super+= / Super+- | Cmd+= / Cmd+- | Wider / narrower (not with a single window) |
| Super+KP_Next | Cmd+Ctrl+0 | Balance sizes |
| Super+F | `l`+F (Cmd+Ctrl+F) | Fullscreen; Cmd+F stays Find |
| Super+T | Cmd+Shift+Space | Float / tile |
| (none) | Cmd+Ctrl+R | Tiles / accordion |
| (none) | Cmd+Ctrl+Shift+R | Horizontal / vertical |
| Super+S / Super+Shift+S | Cmd+Ctrl+S / Cmd+Ctrl+Shift+S | Scratchpad workspace S: go / send window |
| Super+Ctrl+H/L | Cmd+Ctrl+H/L | Workspace to other monitor |
| Super+Alt+H/L | Cmd+Alt+H/L | Window to other monitor |
| Super+W | Cmd+W | Close (native) |

AeroSpace has no dwindle: new windows join the current container. A focused
window's border (JankyBorders, soft white) shows which one has focus.

Menu shortcuts moved to Ctrl, as on ares: Ctrl+L = Safari's address bar
("Open Location…"), Ctrl+=/-/0 = zoom in/out/actual size in apps with those
menu items, and text size in Ghostty. Word/Outlook have no such menu items.
Ghostty: Cmd+Shift+O toggles background opacity; it has no title bar
(`macos-titlebar-style = "hidden"`, tabs come from tmux).

What macOS loses in exchange: Cmd+H (hide app), Cmd+M (minimise),
Cmd+1..9 (Safari tab N; use Ctrl+Tab), Cmd+, (app settings, still in the
app menu), Cmd+. (= Esc), Cmd+B (bold) and Cmd+=/- (zoom; use Ctrl).

With `athena.windowManager = "paneru"` the keys are mostly the same, plus
Paneru-only ones (Cmd+M centre, Cmd+Ctrl+J/K workspace, Cmd+Ctrl+W tabbed,
Cmd+Esc overview; list in `modules/darwin/window-manager.nix`). Trackpad
(Paneru): **3 fingers** sideways scroll the strip, up/down change
workspace; **4 fingers up** = overview.

**OmniWM** (niri-style scrolling, and Hyprland-style dwindle: each new
window halves the focused one along its longer side): set
`athena.windowManager = "omniwm";` and `nos`. It replaces AeroSpace (which is
then removed) and installs only then; grant it Accessibility and Input
Monitoring. Its keys and settings are its own for now (GUI).

**AeroSpace (recommended first).** No macOS window manager can animate like Hyprland:
they can't touch the compositor and move each window through the
Accessibility API, one request per frame, and every app answers at its own
speed (Electron apps such as Teams and Outlook lag). AeroSpace skips
animation, so switching workspaces and focus is instant. It has its own
workspaces, independent of macOS Spaces, and accordion layout as the nearest
thing to scrolling.

**Trying Paneru** (niri-like scrolling strip, young): set
`athena.windowManager = "paneru";` in `hosts/athena/configuration.nix` and
`nos`. The keys are the same; the Paneru-only binds and the trackpad gestures
above apply only then. Windows parked off-screen show as a thin sliver at the
edge, because macOS won't let a window go fully off-screen.

## Server mode

`server-mode on` keeps the Mac awake, lid closed included, so an agent can
run overnight in tmux and be watched with `ssh athena` + `tmux attach`.
`off` restores normal sleep; `status`, `toggle`, `blank`, `on --no-blank`
as on ares. It uses `pmset disablesleep` (passwordless via sudoers for just
those two commands) and persists across reboots. Unlike ares it also blocks
the low-battery sleep, so keep it plugged in.

## Building Linux things

- `nix.distributedBuilds = true;` offloads Linux builds to ares. Needs root's
  key on the Mac: `sudo ssh-keygen -t ed25519 -f /var/root/.ssh/id_ed25519`,
  add the `.pub` to jpolo's `authorized_keys` on ares, then
  `sudo ssh jpolo@ares true` once to accept the host key.
- `nix.linux-builder.enable = true;` runs a local Linux VM instead (about 30 GB
  disk, works offline).

## Containers

`athena.containers.backend` in `hosts/athena/configuration.nix` picks the
runtime (`modules/darwin/containers.nix`); either way `docker`,
`docker compose`, `docker-compose` and lazydocker (Cmd+D) work as on ares.

- **podman** (default): `docker` is a shim to podman and `DOCKER_HOST`
  points at the machine's API socket. Once:
  `podman machine init --disk-size 40`. Then `podman machine start` before
  working with containers and `podman machine stop` after (the VM does not
  start at login, so it costs nothing while stopped).
- **orbstack**: set the option and `nos`; the cask brings its own docker CLI
  and socket. Lighter and faster, stops itself when idle; free for personal
  use, paid for commercial use.

## Headroom

Off (`programs.ai-tools.headroom.enable = false` in `hosts/athena/home.nix`).
To turn it on: set it to `true`, `nos`, then
`uv tool install --python 3.13 "headroom-ai[proxy,code]"`; the launchd agent
starts the proxy on 127.0.0.1:8787 once the binary exists
(log: `~/Library/Logs/headroom-proxy.log`).
