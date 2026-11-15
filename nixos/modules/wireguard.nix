{ config, pkgs, ... }:
let
  wgInterface = "wg-scontain";
in
{
  environment.systemPackages = with pkgs; [ wireguard-tools ];

  # Endpoint, peer, addresses, routes and DNS all live sops-encrypted in
  # ../secrets/wg-scontain-conf: a wg-quick config; it loads the private key
  # and PSK from /run/secrets/wg-scontain-{privkey,psk} and sets the VPN's DNS
  # server and routing domains on the tunnel link with resolvectl in PostUp.
  # Edit: sops --input-type binary --output-type binary nixos/secrets/wg-scontain-conf
  sops.secrets.wg-scontain-conf =
  {
    sopsFile = ../secrets/wg-scontain-conf;
    format = "binary";
  };

  # PostUp's resolvectl needs systemd-resolved
  services.resolved.enable = true;

  networking.wg-quick.interfaces.${wgInterface} =
  {
    configFile = config.sops.secrets.wg-scontain-conf.path;
    autostart = config.networking.hostName == "klamm";
  };
}
