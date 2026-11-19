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

## Captive portals (hotel / train / café Wi-Fi)

Login pages work by redirecting DNS. Strict DoT blocks that, so the portal
page never shows up and nothing resolves.

Temporarily allow plain DNS on the Wi-Fi link:

```sh
sudo resolvectl dnsovertls wlp0s20f3 opportunistic
sudo resolvectl domain wlp0s20f3 '~.'     # also use the portal's DNS server
```

Open any plain-http page (e.g. http://neverssl.com) to get the login page and
log in. Then go back to strict NextDNS:

```sh
sudo resolvectl revert wlp0s20f3
```

Reconnecting to the network (or rebooting) also reverts these settings.

The interface name is `wlp0s20f3` on frieda; check with `ip -br link` or
`nmcli device`.

If the portal still does not appear, check whether it is DNS at all:
`resolvectl query example.com` failing while `ping 1.1.1.1` works means DNS.

## VPN (wg-scontain)

The tunnel's wg-quick config (`nixos/secrets/wg-scontain-conf`) sets, on the
tunnel link only, the office DNS server, the office routing domains and
`dnsovertls no` (the office resolver does not speak DoT). Check with:

```sh
resolvectl status wg-scontain     # office DNS server, office domains, -DNSOverTLS
```

For general "connected, but no internet" debugging (wired or Wi-Fi), see
`network.md`.
