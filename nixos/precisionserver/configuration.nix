# precisionserver: a used Dell Precision 5760 (i7-11850H, 32 GB, RTX A2000
# Mobile) for the homelab. Runs the Minecraft server (./minecraft), closed
# off from the rest; T3 Code and related work will probably move here later.
#
# Firmware password unknown and Secure Boot on: how it boots anyway is in
# secureboot.nix.
#
# NixOS is on the Kioxia NVMe (the faster of the two), with the same btrfs
# layout and impermanence as the other hosts (README, pre-install.sh). It
# was installed on the Samsung NVMe first, while the previous owner's
# Windows on the Kioxia was still the way back, then moved over with
# `btrfs replace`. The Samsung is now the agent's ~/bulk (below).
#
# No Ethernet port: Wi-Fi through NetworkManager, its connections persisted
# (../common/impermanence.nix). A USB adapter (RTL8156, r8152) needs nothing.
#
# At home the host is 192.168.1.128 (../common/lan-hosts.nix), set on the
# host itself, not by the router: a reservation added while the laptop
# still had a dynamic lease didn't take. The address is in the profile for
# any cable (below) and in the home Wi-Fi profiles, which live in /persist
# because they hold the passwords. The router keeps .128 out of its pool
# with a reservation (Static DHCP) for the Wi-Fi card. Other networks get
# their address by DHCP. Cable and Wi-Fi are never up together
# (../common/wifi-fallback.nix).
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
    ../common/lan-hosts.nix
    ../common/hardening.nix
    ../common/agent-access.nix
    ../common/wifi-fallback.nix
    ../common/performance-profile.nix
    ../common/cranium-backup.nix

    ./hardware-configuration.nix
    ./userconfig.nix
    ./secureboot.nix
    ./wifi-roam.nix
    ./minecraft
  ];

  networking.hostName = "precisionserver";

  networking.networkmanager.enable = true;

  # Any cable; there is only ever one, at home.
  networking.networkmanager.ensureProfiles.profiles.cable = {
    connection = {
      id = "cable";
      type = "ethernet";
    };
    ipv4 = {
      method = "manual";
      address1 = "192.168.1.128/24,192.168.1.1";
      dns = "192.168.1.1;";
    };
    ipv6.method = "auto";
  };

  # The Samsung NVMe, measured slightly slower than the Kioxia: room for
  # the agent's large files that aren't used much. Anything that runs stays
  # on the Kioxia (the agent's CLAUDE.md says so,
  # ../../home-manager/dellserver/agent.nix). Its own file system, outside
  # /persist, so impermanence leaves it alone and the backup skips it.
  # nofail: without the disk the host still boots. Made once with
  #   mkfs.btrfs -L bulk /dev/disk/by-id/nvme-SAMSUNG_MZVKV512HAJH-000L1_S2CYNX0H709301
  fileSystems."/home/agent/bulk" = {
    device = "/dev/disk/by-label/bulk";
    fsType = "btrfs";
    options = [ "compress=zstd" "noatime" "nofail" ];
  };
  systemd.tmpfiles.rules = [ "d /home/agent/bulk 0700 agent agent -" ];

  # The agent's uid as it is on this host, which ../common/agent-access.nix
  # needs for the memory ceiling on the agent's logins. 85% instead of its
  # 75%: this host is there for the agent's heavy jobs and runs little else.
  users.users.agent.uid = 1000;
  systemd.slices."user-1000".sliceConfig.MemoryMax = "85%";

  # All state lives in /persist (impermanence), including
  # /persist/secureboot: without that key, a lost disk means enrolling a
  # new one at the laptop. The repository is encrypted.
  services.restic.backups.cranium.paths = [ "/persist" ];

  # Stock kernel instead of zen (set in the common config): the nvidia
  # module is built and cached for it.
  boot.kernelPackages = lib.mkForce pkgs.linuxPackages;

  # A laptop used as a server: closing the lid does nothing, so it runs open
  # or closed, and the screen goes dark after a minute when nobody uses it.
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
  };
  boot.kernelParams = [ "consoleblank=60" ];

  # RTX A2000 Mobile (Ampere), used without a display; the Intel GPU drives
  # the panel. No PRIME offload for now, so the card doesn't power down
  # when idle. There is no X server; this option is still what turns the
  # driver on.
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.graphics.enable = true;
  hardware.nvidia.open = true;
  # Lets the card take 70 W instead of 60 when the CPU leaves room.
  hardware.nvidia.dynamicBoost.enable = true;

  # The firmware starts the CPU at a long-term limit of 20 W (i7-11850H,
  # rated 45 W), and the performance profile doesn't lift it: under full
  # load that is 1.9 GHz. Dell expects a Windows driver to raise it. 45 W
  # is the most the firmware allows here; with it, 3.1 GHz with the GPU at
  # full load too.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="powercap", KERNEL=="intel-rapl-mmio:0", ATTR{constraint_0_power_limit_uw}="45000000"
  '';

  home-manager = {
    extraSpecialArgs = { inherit inputs outputs; };
    users.${config.userConfig.username} = import ../../home-manager/precisionserver/home.nix;
  };

  users.users.${config.userConfig.username}.extraGroups = [ "networkmanager" "wheel" ];

  # allow deploying from other machines (nh os switch --target-host), wheel can sudo anyway
  nix.settings.trusted-users = [ "root" "@wheel" ];

  networking.firewall = {
    allowedTCPPorts = [ 22 ];
    allowedUDPPorts = [ ];
  };
}
