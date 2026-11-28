# Debugging "connected, but no internet"

Work bottom-up: link → address → gateway → raw internet → DNS. The first step
that fails tells you where the problem is.

Set the interface you are testing first (`ip -br link` lists them). On frieda:

| Interface          | What                       |
|--------------------|----------------------------|
| `enp0s13f0u1u4c2`  | wired, via USB dock/dongle |
| `wlp0s20f3`        | Wi-Fi                      |
| `wg-scontain`      | VPN (see `dns.md`)         |

```sh
IF=enp0s13f0u1u4c2
```

To be sure which interface you are testing, take the others out of the
picture first: `nmcli radio wifi off`, and
`sudo systemctl stop wg-quick-wg-scontain`. (The VPN only routes office
subnets, so it rarely matters.)

## 1. Link and address

```sh
ip -br addr show $IF        # UP, with an inet (IPv4) address?
nmcli device status         # connected / connecting (getting IP config) / disconnected
```

- No IPv4 address, or only `169.254.x.x`: DHCP failed.
  - Retry: `sudo nmcli device reapply $IF`, or unplug and replug.
  - Logs: `journalctl -u NetworkManager -b | grep -i dhcp`
  - Some networks only admit registered MAC addresses. Check whether
    NetworkManager sends a randomised one:
    `nmcli -f GENERAL.HWADDR device show $IF` and
    `nmcli -f 802-3-ethernet.cloned-mac-address connection show <profile>`
- Interface DOWN, or NO-CARRIER: cable, port or dock.

## 2. Route and gateway

```sh
ip route show default       # a default route via $IF?
ip route get 1.1.1.1        # which interface traffic actually leaves through
ping -c3 <gateway>          # the "via" address from above
```

- No default route via `$IF`: the network's DHCP did not hand one out, or
  another interface (Wi-Fi) has a lower metric and wins.
- Gateway does not answer: likely the network (though some routers ignore
  ping; carry on to step 3 anyway).

## 3. Raw internet, without DNS

```sh
ping -c3 1.1.1.1
curl -sI --max-time 5 http://1.1.1.1    # tests TCP, not just ICMP
```

- Fails although the gateway answered: the network gives no internet access
  (captive portal, MAC registration, firewall). Not a config problem here.

## 4. DNS

frieda uses strict DNS-over-TLS to NextDNS on TCP port 853 (see `dns.md`).
A network that blocks port 853, or a captive portal, looks exactly like
"connected but no internet": addresses and pings work, names do not.

```sh
resolvectl query example.com            # via systemd-resolved -> NextDNS over TLS
resolvectl status                       # current DNS server, per-link settings
nc -zv -w3 45.90.28.0 853               # is DoT reachable at all?
resolvectl dns $IF                      # DNS server(s) the network handed out
dig @<that server> example.com          # does the network's own DNS work?
```

- Step 3 works, `resolvectl query` fails or hangs, port 853 is blocked,
  but the network's DNS answers: the network blocks DoT.
- Every name resolves to the same local address: captive portal.

Workaround for both: switch DNS temporarily with `dns-mode` (see `dns.md`):

```sh
dns-mode dhcp        # the network's own DNS, unencrypted (portals, DoT blocked)
dns-mode cloudflare  # or: a public resolver over TLS, if only NextDNS is the problem
# ...log in to the portal / do what you need, then:
dns-mode nextdns     # back to strict NextDNS (a reboot also does this)
```

## 5. Isolate

- Another device on the same cable/port fails too: it is the network.
- Same network works over Wi-Fi but not wired: cable, dock or the wired
  port's VLAN / MAC registration.

## Summary

| Symptom                              | Problem is                                     |
|--------------------------------------|------------------------------------------------|
| DOWN / NO-CARRIER                    | cable, port, dock                              |
| No IP, or `169.254.x.x`              | DHCP, MAC registration                         |
| IP but no default route via `$IF`    | network's DHCP, or route metric conflict       |
| Gateway answers, `1.1.1.1` does not  | network blocks you (portal, firewall)          |
| `1.1.1.1` works, names do not        | DNS: on frieda most likely port 853 blocked or a portal |

## Appendix: why "gateway does not answer" points at the network

### What the gateway is

The gateway is the router on your own local network segment: the `via`
address in `ip route show default`. Talking to it involves no routing, no
DNS and no internet. frieda finds the router's hardware address with ARP
("who has 172.16.0.1?") and sends the packet straight to it over the cable
or Wi-Fi.

Your own side of that is small: an IP address and a route, and both came
from the network's DHCP server. If DHCP gave you an address but the router
it named does not answer, the problem usually sits between the cable and the
router:

- the router is down or overloaded
- the port is on a different VLAN than the one DHCP served (e.g. a guest or
  quarantine VLAN), or the switch isolates clients from each other
- the network only forwards traffic for registered MAC addresses; DHCP may
  still answer, the router then ignores you

None of these is something frieda's config can fix.

### Telling "ignores ping" from "not there"

Many routers deliberately ignore ping, so a failed ping alone proves
little. ARP tells the two cases apart, because a device has to answer ARP
to be reachable at all:

```sh
ping -c3 <gateway>
ip neigh show dev $IF
```

- `<gateway> lladdr xx:xx:... REACHABLE` (or `STALE` / `DELAY`): the router
  is there and answers ARP, it just ignores ping. Continue with step 3; a
  `curl http://1.1.1.1` is the real test.
- `<gateway> FAILED` or `INCOMPLETE`, no `lladdr`: nothing answered ARP. The
  router is not reachable on this segment: the network side as above, or a
  cable/dock problem.

### When it *is* your end

Before blaming the network, rule these out:

- A static address or a stale profile: `nmcli -f ipv4.method,ipv4.addresses,ipv4.gateway connection show <profile>`.
  `ipv4.method` should be `auto` (DHCP) unless you deliberately set one.
- Testing through the wrong interface: `ping -I $IF 1.1.1.1` while Wi-Fi is
  up. frieda's firewall uses strict reverse-path filtering
  (`networking.firewall.checkReversePath = true`): a reply that arrives on
  the wired interface while the best route back to its sender is Wi-Fi gets
  dropped. Turn Wi-Fi off (`nmcli radio wifi off`) before testing wired, and
  this cannot happen.
- An IP address conflict, rare with DHCP: `journalctl -u NetworkManager -b | grep -i conflict`.

The firewall only filters *incoming* connections, and replies to traffic
frieda started are allowed, so it does not block pinging or browsing.

### About "no default route via $IF"

`ip route show default` can list several default routes, one per interface,
each with a `metric`. The lowest metric wins. NetworkManager gives wired
links metric 100 and Wi-Fi 600, so wired normally wins when both are up.

- No default route via `$IF` at all: the network's DHCP gave you an address
  but no router (`ip route` shows only the local subnet). That is the
  network's configuration, or a profile with `ipv4.never-default yes`
  (check with `nmcli -f ipv4.never-default connection show <profile>`).
- A default route via `$IF` exists but another interface wins: check the
  metrics. `ip route get 1.1.1.1` shows which interface is actually used.

The VPN (`wg-scontain`) adds routes only for the office subnets, never a
default route, so it does not compete here.

## Appendix: MAC addresses

Each network interface has its own MAC address. Networks that only admit
registered devices need the MAC of the interface you actually connect with.

```sh
ip -br link                                  # MAC is the third column
nmcli -f GENERAL.HWADDR device show $IF      # the MAC NetworkManager uses now
ip link show $IF                             # prints "permaddr ..." only if the
                                             # current MAC differs from the hardware one
```

On frieda (as of 2026-11-19):

| Interface          | What                       | MAC                 |
|--------------------|----------------------------|---------------------|
| `wlp0s20f3`        | built-in Wi-Fi             | `d4:94:a9:de:33:93` |
| `enp0s13f0u1u4c2`  | wired, via USB dock/dongle | `6c:1f:f7:19:0c:46` |

- The wired MAC belongs to the dock/dongle, not the laptop: a different
  dongle means a different MAC.
- Wi-Fi and wired are separate addresses; registering one does not cover
  the other.
- NetworkManager is left at its default `macAddress = "preserve"` for Wi-Fi
  and Ethernet, so connections use the hardware MAC. Only Wi-Fi *scans* use
  random MACs (`wifi.scanRandMacAddress = true`), which networks never see
  as a connection.
