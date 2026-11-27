# Hermes

Raspberry Pi 3 B+ on mains power, wired to the same switch as apollo.

| | |
|---|---|
| Config | `hosts/hermes/configuration.nix` (standalone, no shared modules) |
| Address | `172.20.0.53` (static), Tailscale name `hermes` |
| DNS | AdGuard Home on :53, web UI on :3000 over Tailscale only |
| Canary | apollo's powerguard pings it; after a power cut it wakes apollo |
| Update | `just hermes-deploy` from ares (the Pi can't evaluate the flake) |

## What it does

- **DNS for the whole LAN.** AdGuard Home blocks ads, trackers and malware
  with three lists (AdGuard DNS filter, OISD big, HaGeZi threat feeds). The
  lists refresh themselves every 24 h; nothing to schedule. Upstreams are
  Quad9 and Cloudflare over DNS-over-HTTPS. `apollo.lan` and `hermes.lan`
  resolve locally.
- **Mains canary.** When power returns the Pi boots, waits 30 min for the
  UPS to recharge, then sends Wake-on-LAN to apollo (up to 5 tries, 2 min
  apart). It stops as soon as apollo answers pings, so a Pi reboot with
  apollo running is harmless. A Pi reboot with apollo deliberately off
  *will* wake it.
- Settings are owned by Nix (`mutableSettings = false`): changes made in the
  web UI are lost on restart. Change lists and rewrites in the config.

## First install

1. **Enable ARM emulation on ares** (already in `hosts/ares/configuration.nix`):
   `sudo nh os switch`
2. **Build the image**: `just hermes-image`
   (`result-hermes/sd-image/*.img`, ~3 GB)
3. **Write it to the USB stick.** Check the device first with `lsblk`; this
   erases it:
   `sudo dd if=$(echo result-hermes/sd-image/*.img) of=/dev/sdX bs=4M conv=fsync status=progress`
4. **Boot the Pi** from the stick (no SD card inserted; the 3 B+ boots from
   USB out of the box), with ethernet plugged in. The first boot grows the
   root partition to fill the stick.
5. **Log in**: `ssh jpolo@172.20.0.53` (key only).
6. **Join Tailscale** once: `sudo tailscale up`, open the printed URL.
7. **Router**:
   - make sure `172.20.0.53` is outside the DHCP pool (or reserve it);
   - set the DHCP DNS server to `172.20.0.53` only. No secondary public
     resolver: clients use both at random and half the queries would skip
     the blocklists.
8. **apollo**: deploy it so powerguard uses hermes as a second canary.

## Day to day

| Task | Command |
|---|---|
| Update after changing the config | `just hermes-deploy` |
| Web UI (stats, query log) | http://hermes:3000 (Tailscale) |
| Test blocking | `dig @172.20.0.53 doubleclick.net` (answers `0.0.0.0`) |
| Canary log after a power cut | `ssh jpolo@hermes journalctl -u wake-apollo` |
| AdGuard log | `ssh jpolo@hermes journalctl -u adguardhome` |

If hermes is down, the LAN has no DNS. Quick fix while you repair it: set
the router's DNS back to the ISP's or to `9.9.9.9`.
