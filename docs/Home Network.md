# Home network

| | |
|---|---|
| Subnet | `172.20.0.0/24` |
| Router | `172.20.0.1` (MAC `4c:1b:86:b6:ca:ff`): gateway and DHCP server |
| Wi-Fi mesh | TP-Link Deco M4R, `172.20.0.164` (MAC `40:ae:30:bf:6f:d9`) |
| DHCP pool | `.100`-`.250`; `.2`-`.99` are for fixed hosts |
| DNS | hermes `172.20.0.53` (AdGuard Home), handed out by the router's DHCP |

## Fixed addresses

Set on the hosts themselves, below the DHCP pool, so the router never hands
them out. (The router only lets you reserve addresses it has already leased,
so reservations are not used.)

| Host | IP | MAC | Where it is set | Why fixed |
|---|---|---|---|---|
| apollo | `172.20.0.43` | `e8:ff:1e:d6:83:a2` | `/etc/netplan/01-netcfg.yaml` (Ubuntu) | hermes wakes and checks it by this address; `apollo.lan` |
| hermes | `172.20.0.53` | `b8:27:eb:00:ea:69` | `hosts/hermes/configuration.nix` | the LAN's DNS |

apollo's netplan file overrides `00-installer-config.yaml` (DHCP) with:

```yaml
network:
  version: 2
  ethernets:
    enp1s0:
      dhcp4: false
      addresses: [172.20.0.43/24]
      routes:
        - to: default
          via: 172.20.0.1
      nameservers:
        addresses: [172.20.0.53, 172.20.0.1]  # hermes, router as fallback
```

The previous files are backed up in `/root/`. Change it with
`sudo netplan try --timeout 120` (reverts by itself unless confirmed). The
extra `169.254.x.x` address comes from `link-local: [ ipv4 ]` in the
installer file and is harmless.

## Router admin page

Its web UI only works over **HTTPS**. Through the tunnel, plain HTTP (port 80)
opens but does not load the UI: it redirects to `https://<host you typed>`,
which over a tunnel points at the wrong port.

### From anywhere (always works): tunnel through apollo

```bash
ssh -L 8443:172.20.0.1:443 apollo
```

Leave it open, browse to **https://localhost:8443** and accept the
self-signed certificate warning. apollo is reachable over Tailscale, so this
works from home, the office or the phone hotspot.

### Directly, from a device at home

`https://172.20.0.1`. It fails when:

- the device is behind the **Deco** in router mode (its IP starts with
  `192.168.`, not `172.20.0.`): use the tunnel, or put the Decos in access
  point mode;
- the device kept a lease from before a router reboot or pool change:
  reconnect Wi-Fi/cable;
- the browser was given `http://`: type `https://` explicitly.

Check the device's address first: `ipconfig getifaddr en0` on a Mac,
`ip -br addr` on Linux, Wi-Fi details on a phone.

## DNS settings on the router

- DHCP DNS server: **`172.20.0.53` only**. No public secondary: clients use
  both at random, so half the lookups would skip the blocklists. If the
  router insists on a second field, repeat `172.20.0.53`.
- The router's own (WAN) DNS can stay on the ISP's; it is only used by the
  router itself.
- If the Deco has its DNS set by hand, point it to `172.20.0.53`
  too (if it just relays what the main router hands out, nothing to do).
- If hermes is down, the house has no DNS: set the DHCP DNS back to the
  ISP's (or `9.9.9.9`) until it is fixed.

## AdGuard Home dashboard

http://hermes:3000 over Tailscale (phone, laptop, anywhere). It is not
exposed on the plain LAN or the internet.
