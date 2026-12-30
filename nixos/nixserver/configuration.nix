{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: {
  imports = [
    ../common/configuration.nix
    ../common/hardening.nix
    ../common/agent-access.nix

    ./hardware-configuration.nix

    ./fakeroute.nix
    ./nginx.nix
    ./searx.nix
    # ./archisteamfarm.nix
    ./mailserver.nix
    # ./mediawiki-legends.nix
    ./backup.nix

    ./userconfig.nix
  ];
  
  # # backup can be triggered with sudo systemctl start restic-backups-pcloud.service
  # services.restic.backups.pcloud = {
  #   repository = "rclone:pcloud:/nixpad-backups";
  #   initialize = true;
  #   rcloneConfigFile = "${config.sops.templates."rclone.conf".path}";
  #   passwordFile = "${config.sops.secrets."pcloud/password".path}";
  #   paths = [ "/home/${config.userConfig.username}/nixserver_backup" ];
  # };

  boot.loader = {
    grub = {
      enable = true;
      device = "nodev";
      efiSupport = true;
    };
    efi.canTouchEfiVariables = true;
  };

  home-manager = {
    extraSpecialArgs = { inherit inputs outputs; };
    users = {
      # Import your home-manager configuration
      ${config.userConfig.username} = import ../../home-manager/nixserver/home.nix;
    };
  };

  networking = {
    hostName = "nixserver";
    # The address is written out: netcup has a DHCP server on this network,
    # but dhcpcd got no answer from it (2026-12, the installer's
    # NetworkManager did).
    useDHCP = false;
    interfaces = {
      ens3.ipv4.addresses = [
        {
          address = "62.83.203.23";
          prefixLength = 22;
        }
      ];
      # netcup routes the whole /64 here and hands out no address by itself.
      # Each address has its reverse DNS name in the netcup panel.
      ens3.ipv6 = {
        addresses = [
          # nixserver.qwt.ch
          {
            address = "2a03:4000:2a:117f::";
            prefixLength = 64;
          }
          # mail.andrist.dev, also the address mail leaves from
          # (mailserver.nix)
          {
            address = "2a03:4000:2a:117f::25";
            prefixLength = 64;
          }
          # the last hop of the traceroute story (fakeroute.py)
          {
            address = "2a03:4000:2a:117f:dead:beef:cafe:2d";
            prefixLength = 64;
          }
        ];
      };
    };
    defaultGateway = {
      address = "62.83.200.1";
      interface = "ens3";
    };
    defaultGateway6 = {
      address = "fe80::1";
      interface = "ens3";
    };
  };

  # 4 GB of RAM: the services take 1 GB and evaluating this config during
  # an upgrade another 1.7 GB (2026-12). Builds get what is left: one at a
  # time, and past 1.2 GB their own memory goes to swap, not the mail
  # server's. A soft limit on purpose: a hard one would kill a large build,
  # and the server would stop upgrading.
  nix.settings.max-jobs = 1;
  systemd.services.nix-daemon.serviceConfig.MemoryHigh = "1200M";

  users.users.${config.userConfig.username}.extraGroups = [ "network" "rfkill" "power" "wheel" ];

  virtualisation.docker.enable = true;
  virtualisation.docker.storageDriver = "btrfs";
  virtualisation.oci-containers.backend = "docker";

  networking.firewall = {
    allowedTCPPorts = [ 22 80 81 443 ];
    allowedUDPPorts = [ 2757 2759 43001 ];
  };
}
