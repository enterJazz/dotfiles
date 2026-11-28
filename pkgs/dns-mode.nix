# Temporarily switch the system-wide DNS resolver, e.g. for captive portals.
# Writes one runtime drop-in for systemd-resolved (in /run, so a reboot always
# returns to the configured NextDNS setup). See docs/dns.md.
# Available in the repo devshell (`nix develop`, or direnv), and as
# `nix run .#dns-mode -- <mode>`.
{ writeShellApplication, coreutils, gnugrep, gnused, systemd }:
writeShellApplication
{
  name = "dns-mode";
  runtimeInputs = [ coreutils gnugrep gnused systemd ];
  text =
  ''
    dropin=/run/systemd/resolved.conf.d/99-dns-mode.conf

    usage() {
      cat <<'EOF'
    Usage: dns-mode <mode>

    Temporarily switch the system-wide DNS resolver (systemd-resolved).
    The switch lives in /run and is undone by a reboot.

    Modes:
      nextdns      back to normal: NextDNS over TLS (removes the override)
      dhcp         the current network's own DNS, unencrypted
                   (for captive portals / login pages)
      cloudflare   Cloudflare (1.1.1.1, 1.0.0.1) over TLS
      quad9        Quad9 (9.9.9.9, 149.112.112.112) over TLS
      google       Google (8.8.8.8, 8.8.4.4) over TLS
      status       show the active mode and resolver state (no sudo)

    Options:
      -h, --help   show this help

    Override file: /run/systemd/resolved.conf.d/99-dns-mode.conf
    Docs: docs/dns.md in the dotfiles repo
    EOF
    }

    as_root() {
      if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi
    }

    current_mode() {
      if [ -e "$dropin" ]; then
        sed -n 's/^# dns-mode: //p' "$dropin"
      else
        echo nextdns
      fi
    }

    status() {
      echo "mode: $(current_mode)"
      echo
      echo "== DNS servers (Global = system-wide)"
      resolvectl dns
      echo
      echo "== routing domains"
      resolvectl domain
      echo
      echo "== DNS-over-TLS"
      resolvectl dnsovertls
      echo
      echo "== test lookup"
      resolvectl query --cache=no example.com || true
    }

    # $1 = mode name, $2 = servers ("" = none), $3 = DNSOverTLS value
    write_dropin() {
      local content
      content="# dns-mode: $1
    # written by dns-mode; delete (or run 'dns-mode nextdns') to undo
    [Resolve]
    DNS=
    ''${2:+DNS=$2
    }Domains=
    DNSOverTLS=$3
    "
      as_root mkdir -p "$(dirname "$dropin")"
      printf '%s' "$content" | as_root tee "$dropin" >/dev/null
    }

    apply() {
      as_root systemctl reload systemd-resolved
      as_root resolvectl flush-caches
      as_root resolvectl reset-server-features
      # give resolved a moment to settle before reporting
      sleep 1
      status
      global=$(resolvectl dns | grep '^Global:' || true)
      if [ "$(current_mode)" != nextdns ] && printf '%s' "$global" | grep -q nextdns; then
        echo
        echo "warning: NextDNS is still listed as a global server; the override did not take effect" >&2
        exit 1
      fi
    }

    case "''${1:-}" in
      -h|--help|help)
        usage
        ;;
      "")
        usage >&2
        exit 2
        ;;
      status)
        status
        ;;
      nextdns)
        as_root rm -f "$dropin"
        apply
        ;;
      dhcp)
        write_dropin dhcp "" no
        apply
        ;;
      cloudflare)
        write_dropin cloudflare "1.1.1.1#cloudflare-dns.com 1.0.0.1#cloudflare-dns.com 2606:4700:4700::1111#cloudflare-dns.com 2606:4700:4700::1001#cloudflare-dns.com" yes
        apply
        ;;
      quad9)
        write_dropin quad9 "9.9.9.9#dns.quad9.net 149.112.112.112#dns.quad9.net 2620:fe::fe#dns.quad9.net 2620:fe::9#dns.quad9.net" yes
        apply
        ;;
      google)
        write_dropin google "8.8.8.8#dns.google 8.8.4.4#dns.google 2001:4860:4860::8888#dns.google 2001:4860:4860::8844#dns.google" yes
        apply
        ;;
      *)
        echo "dns-mode: unknown mode '$1'" >&2
        echo >&2
        usage >&2
        exit 2
        ;;
    esac
  '';
}
