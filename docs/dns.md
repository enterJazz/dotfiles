# DNS on frieda

frieda resolves everything through NextDNS using DNS-over-TLS (DoT), set in
`nixos/hosts/frieda.nix` (`services.resolved.settings.Resolve`):

- servers `45.90.28.0`, `45.90.30.0`, `2a07:a8c0::`, `2a07:a8c1::`, with TLS
  name `frieda--f5a219.dns.nextdns.io` (the `frieda--` prefix names this
  device in the NextDNS logs)
- `DNSOverTLS=yes`: strict, no fallback to plain DNS
- `Domains=~.`: all lookups go to NextDNS, not to DNS servers handed out by
  DHCP; more specific routing domains (the VPN's) still win

## Check that it works

```sh
resolvectl status                  # Global: the NextDNS servers, +DNSOverTLS
curl -s https://test.nextdns.io    # "status": "ok", "deviceName": "frieda"
```

## Switching resolvers temporarily: `dns-mode`

`dns-mode` (`pkgs/dns-mode.nix`, flake package `dns-mode`) swaps the
system-wide resolver without touching the NixOS config. It is not installed
system-wide; get it from this repo:

```sh
cd ~/dotfiles            # direnv loads the devshell, or: nix develop
nix shell .#dns-mode -c dns-mode dhcp   # without entering the devshell
```

(`nix run .#dns-mode` needs `--impure`, because the flake's apps read `$USER`.)

All of these work offline (tested with `--offline`), e.g. at a captive
portal, as long as the package was built before. Do not rely on
`nix run github:...` there: it needs the network you do not have yet.

```sh
dns-mode dhcp         # the current network's own DNS, unencrypted
dns-mode cloudflare   # Cloudflare over TLS (1.1.1.1, 1.0.0.1)
dns-mode quad9        # Quad9 over TLS (9.9.9.9, 149.112.112.112)
dns-mode google       # Google over TLS (8.8.8.8, 8.8.4.4)
dns-mode nextdns      # back to normal
dns-mode status       # active mode, servers, domains, DoT, test lookup (no sudo)
dns-mode --help
```

A reboot always returns to NextDNS, so forgetting to switch back is harmless.

How it works: each mode writes one drop-in,
`/run/systemd/resolved.conf.d/99-dns-mode.conf`, that systemd-resolved reads
after the NixOS-generated `/etc/systemd/resolved.conf`. It clears the NextDNS
servers (`DNS=`), drops the catch-all `Domains=~.`, sets the new servers (none
for `dhcp`) and `DNSOverTLS`. `dns-mode nextdns` deletes the file. Then it
reloads resolved (a reload, not a restart, so NetworkManager's and the VPN's
per-link settings survive), flushes the cache and resets what resolved
remembers about server capabilities. `/run` is in memory, hence the
reboot-proofing. The VPN's office domains keep working in every mode.

If `dns-mode` reports "NextDNS is still listed as a global server", the
override did not apply; check `cat /run/systemd/resolved.conf.d/99-dns-mode.conf`
and `journalctl -u systemd-resolved -b`.

## Captive portals (hotel / train / café Wi-Fi)

Login pages work by redirecting DNS. Strict DoT to NextDNS bypasses that, so
the portal page never shows up and nothing resolves.

```sh
dns-mode dhcp
```

Open any plain-http page (e.g. http://neverssl.com) to get the login page and
log in. Then go back:

```sh
dns-mode nextdns
```

If the portal still does not appear, check whether it is DNS at all:
`resolvectl query example.com` failing while `ping 1.1.1.1` works means DNS.
For the full checklist see `network.md`.

When to use which mode:

- `dhcp`: captive portals, or networks that only allow their own DNS server.
- `cloudflare` / `quad9` / `google`: NextDNS itself is the problem (outage,
  a profile setting blocking something you need), but the network is fine.
  These still need TCP port 853; if a network blocks DoT, only `dhcp` works.

Earlier this doc suggested per-link `resolvectl dnsovertls/domain` changes
instead. That did not work in practice; likely causes are NetworkManager
re-pushing its own per-link settings, stale cache entries, and the NextDNS
global scope staying in play.

## VPN (wg-scontain)

The tunnel's wg-quick config (`nixos/secrets/wg-scontain-conf`) sets, on the
tunnel link only, the office DNS server, the office routing domains and
`dnsovertls no` (the office resolver does not speak DoT). Check with:

```sh
resolvectl status wg-scontain     # office DNS server, office domains, -DNSOverTLS
```

For general "connected, but no internet" debugging (wired or Wi-Fi), see
`network.md`.
