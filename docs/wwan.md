# Using a SIM card (WWAN / GSM module) on Linux with nmcli / nmtui

A short guide for laptops with a built-in cellular modem (M.2 / mini-PCIe, e.g. Quectel, Fibocom, Sierra, Intel XMM). On Linux, **ModemManager** talks to the modem and **NetworkManager** handles the connection. `nmcli` is the front end used here.

## 1. Prerequisites

Check that the modem is visible to the system:

```bash
lsusb          # most M.2 modems show up as USB devices
lspci -nn      # PCIe-attached modems (e.g. Intel XMM7360)
ls /dev/cdc-wdm* /dev/wwan* 2>/dev/null
rfkill list    # WWAN must not be soft- or hard-blocked
```

Install and start the required services (Debian/Ubuntu names; Fedora uses `dnf install ModemManager NetworkManager-wwan`):

```bash
sudo apt install modemmanager network-manager libqmi-utils libmbim-utils usb-modeswitch
sudo systemctl enable --now ModemManager NetworkManager
```

## 2. Check that ModemManager sees the modem and SIM

```bash
mmcli -L                 # list modems -> /org/freedesktop/ModemManager1/Modem/0
mmcli -m 0               # details: state, SIM, operator, signal, ports
mmcli -i 0               # SIM details (IMSI, operator, lock state)
```

Typical states: `failed` (no SIM / unsupported), `locked` (SIM PIN needed), `enabled`, `registered`, `connected`.

If the modem is `locked`, either unlock once manually:

```bash
mmcli -i 0 --pin=1234
```

or store the PIN in the NetworkManager connection (see below).

## 3. Enable WWAN in NetworkManager

```bash
nmcli radio                 # shows WIFI / WWAN state
nmcli radio wwan on         # enable the WWAN radio
nmcli device status         # the modem appears as e.g. cdc-wdm0 / ttyUSB2, type "gsm"
```

## 4. Create and activate a connection (nmcli)

You need the APN of your provider (look it up on the provider's site; the `mobile-broadband-provider-info` package contains many of them).

```bash
nmcli connection add type gsm ifname '*' con-name mobile \
    gsm.apn internet \
    gsm.pin 1234                # optional: only if the SIM has a PIN
```

Optional settings:

```bash
nmcli connection modify mobile gsm.username "user" gsm.password "pass"   # if the APN requires login
nmcli connection modify mobile gsm.home-only no                          # allow roaming
nmcli connection modify mobile connection.autoconnect yes                # connect at boot/login
nmcli connection modify mobile ipv4.method auto ipv6.method auto
```

Bring it up (and down):

```bash
nmcli connection up mobile
nmcli connection down mobile
```

Verify:

```bash
nmcli device status
nmcli -p connection show mobile
ip addr show wwan0            # interface name may differ (wwp0s..., wwan0, ...)
ping -c3 1.1.1.1
mmcli -m 0                    # state should be "connected"
```

Use `ifname cdc-wdm0` instead of `'*'` if you want to pin the connection to one specific modem.

## 5. Using nmtui

`nmtui` can **activate / deactivate** an existing connection (*Activate a connection*), so once the profile `mobile` exists from step 4 you can toggle it there. In my understanding, `nmtui` has no "Mobile Broadband" entry in *Edit a connection → Add*, so it can't create a GSM profile (check your version; this may change). Alternatives for creating the profile graphically: `nm-connection-editor` (Mobile Broadband → GSM) or the desktop network applet.

## 6. Troubleshooting

| Symptom | Things to try |
|---|---|
| No modem in `mmcli -L` | `journalctl -u ModemManager -b`; check `lsusb`/`lspci`; modem may need a firmware or kernel driver (e.g. Intel XMM7360 needs an out-of-tree driver); make sure it is not disabled in BIOS/UEFI |
| Modem found but stuck `disabled` / blocked | `rfkill unblock wwan`; `sudo mmcli -m 0 --enable`; `mmcli -m 0 --set-power-state-on` |
| `locked`, SIM PIN required | `mmcli -i 0 --pin=XXXX` or set `gsm.pin` in the connection. Avoid guessing: 3 wrong tries lock the SIM (PUK required) |
| `failed` / "sim-missing" | Re-seat the SIM, check the tray orientation; eSIM-only modems need a profile first |
| Lenovo/Dell/HP modem stays locked in a "FCC-locked" state | ModemManager ships FCC unlock scripts: `ls /usr/share/ModemManager/fcc-unlock.available.d/`, then symlink the matching script (named by `vid:pid`) into `/etc/ModemManager/fcc-unlock.d/` and restart ModemManager |
| Registered but no data | Wrong APN: try `nmcli connection modify mobile gsm.apn <other>`; check `gsm.username`/`gsm.password`; allow roaming (`gsm.home-only no`) |
| Connection drops or flaps | `mmcli -m 0` for signal quality; try `gsm.network-id` to pin an operator; for debug logs: `sudo systemctl stop ModemManager && sudo ModemManager --debug` |
| Works with `nmcli` but no DNS | `nmcli connection modify mobile ipv4.ignore-auto-dns no`; check `resolvectl status` |

Manual fallback (bypasses NetworkManager; useful to tell modem problems from NM problems):

```bash
sudo mmcli -m 0 --simple-connect="apn=internet"
mmcli -b 0                    # bearer details: IP, gateway, DNS
```

## 7. Quick cheat sheet

```bash
mmcli -L && mmcli -m 0                       # is the modem alive?
mmcli -i 0 --pin=XXXX                        # unlock SIM
nmcli radio wwan on                          # radio on
nmcli c add type gsm ifname '*' con-name mobile gsm.apn <APN>
nmcli c up mobile                            # connect
nmcli c down mobile                          # disconnect
```
