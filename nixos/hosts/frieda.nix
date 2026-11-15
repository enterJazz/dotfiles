# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running `nixos-help`).

{
  config
  , pkgs
  , ...
}:

{
  imports =
  [
    # ../modules/fuse.nix
    # ../modules/passwordstore.nix
    # ../modules/protonmail.nix
     ../modules/wireguard.nix
    ../hardware/hardware-configuration.nix
    # ../modules/borgbackup.nix # TODO
    ../modules/bluetooth.nix
    ../modules/docker.nix
    ../modules/fonts.nix
    ../modules/fwupd.nix
    ../modules/greetd.nix
    ../modules/lanzaboote.nix
    ../modules/networking.nix
    ../modules/nix-ld.nix
    ../modules/pipewire.nix
    ../modules/remote-builder.nix
    ../modules/sops.nix
    ../modules/ssh.nix
    ../modules/virt-manager.nix
    ../modules/xournalpp.nix
    ../modules/zsh.nix
  ];

  nix =
  {
    package = pkgs.nixVersions.stable;
    settings.experimental-features = [ "nix-command" "flakes" ];
  };


  networking.hostName = "frieda";

  # NextDNS over DNS-over-TLS; the name after `#` is the TLS server name and
  # identifies this device in the NextDNS profile.
  services.resolved =
  {
    enable = true;
    settings.Resolve =
    {
      DNS =
      [
        "45.90.28.0#frieda--f5a219.dns.nextdns.io"
        "2a07:a8c0::#frieda--f5a219.dns.nextdns.io"
        "45.90.30.0#frieda--f5a219.dns.nextdns.io"
        "2a07:a8c1::#frieda--f5a219.dns.nextdns.io"
      ];
      DNSOverTLS = true;
      # route all lookups to NextDNS, not to DNS servers handed out by DHCP
      # (more specific routing domains, e.g. the VPN's, still win)
      Domains = [ "~." ];
    };
  };
  # NextDNS Root CA (https://nextdns.io/ca), so its block page loads over HTTPS
  # sha256 99:68:AE:DF:68:37:63:A6:60:96:78:4B:8B:A7:F4:DC:EE:F8:67:99:4F:AE:15:4D:47:F6:89:DB:FB:66:17:D8
  security.pki.certificateFiles = [ ../certs/nextdns-root-ca.pem ];

  # Set your time zone.
  time.timeZone = "Europe/Berlin";

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Select internationalisation properties.
  # i18n.defaultLocale = "en_US.UTF-8";
  # console = {
  #   font = "Lat2-Terminus16";
  #   # keyMap = "us";
  #   useXkbConfig = true; # use xkbOptions in tty.
  # };

  # Enable the X11 windowing system.
  # services.xserver.enable = true;

  # Configure keymap in X11
  # services.xserver.layout = "us";
  # services.xserver.xkbOptions = "eurosign:e,caps:escape";

  # Enable CUPS to print documents.
  # services.printing.enable = true;

  # Enable sound.
  # sound.enable = true;
  # hardware.pulseaudio.enable = true;

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  users =
  {
    defaultUserShell = pkgs.zsh;
    users.robert =
    {
      uid = 1000;
      isNormalUser = true;
      extraGroups = [
        "wheel"
        "video"
        "audio"
        "networkmanager" # manage connections (nmtui/nmcli) without sudo
        # config.users.groups.keys.age
      ]; # Enable ‘sudo’ for the user.
    };
  };
  
  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs;
  [
    vim
    wget
    openvpn
  ];
  environment =
  {
    shells = [ pkgs.zsh ];
    variables.EDITOR = "nvim";
  };

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # programs that have to be enabled in config
  programs =
  {
    zsh.enable = true;
  };

  # List services that you want to enable:
  services =
  {
    pipewire.enable = true;
  };

  xdg =
  {
    portal =
    {
      enable = true;
      extraPortals = with pkgs;
      [
        xdg-desktop-portal-wlr
        xdg-desktop-portal-gtk
      ];
      # I don't really care about this, I just want nixos to stop complaining
      config.common.default = "*";
    };
  };


  # Enable the OpenSSH daemon.
  # services.openssh.enable = true;

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  system.stateVersion = "23.11";
  
  # bootloader: see ../modules/lanzaboote.nix
  boot.loader.efi.efiSysMountPoint = "/boot";

  security =
  {
    polkit.enable = true;
    pam.services.swaylock.fprintAuth = false;
  };
  

  systemd = 
  { 
    # from nixos.wiki/wiki/Sway
    user.services.kanshi =
    {
      description = "kanshi daemon";
      serviceConfig =
      {
        type = "simple";
        ExecStart = ''${pkgs.kanshi}/bin/kanshi -c kanshi_config_file'';
      };
    };
  };

  # from drakerossman.com/blog/wayland-on-nixos-confusion-conquest-triumph
  # audio
  # sound.enable = true; -> removed in 24.11
  # hardware.pulseaudio.enable = true;
  hardware.graphics.enable = true;
}
