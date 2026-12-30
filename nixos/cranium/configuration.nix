# cranium, the NAS: the laptop that ran TrueNAS 25.10, now on NixOS. Built,
# not yet installed; the cutover is planned without a rehearsal.
#
# NixOS is on the internal NVMe (it held an old Linux, wiped at the
# install), with the same btrfs layout and impermanence as the other hosts
# (README, pre-install.sh). The TrueNAS boot SSD, itself one of the USB
# disks, is left untouched: choosing it in the firmware's boot menu is the
# way back, until Evelyn decides to stay. The internal SATA disk (NTFS,
# contents unknown) is not used.
#
# The host keeps the TrueNAS's address, 192.168.1.56, which the CO2 sensor
# has built in (../common/fixed-address.nix), and its ports (Immich 30041,
# Jellyfin 30013, rest-server 30080). They are open in the WireGuard overlay
# only; the home network gets ssh and the sensor's port. This host is also
# the overlay's way in from outside (../common/overlay.nix).
#
#   pools.nix           the two ZFS pools: import, mounts, scrubs, snapshots
#   pool-access.nix     who may read and write what on the pools, and why
#                       nothing here changes owners or modes there
#   immich.nix, jellyfin.nix, music.nix, livesync.nix, rest-server.nix,
#   mosquitto.nix, samba.nix
#                       one file per service, each says what it needs from
#                       the TrueNAS at the cutover
#
# App state lives in /persist on the NVMe, copied from the TrueNAS's
# Thalamus/Apps at the cutover. Copied, not moved: the TrueNAS's own data
# stays as it was, for the way back.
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
    ../common/fixed-address.nix
    ../common/overlay.nix
    ../common/cranium-backup.nix
    ../common/agent-access.nix
    ../common/performance-profile.nix

    ./hardware-configuration.nix
    ./userconfig.nix

    ./pools.nix
    ./pool-access.nix
    ./immich.nix
    ./jellyfin.nix
    ./music.nix
    ./livesync.nix
    ./rest-server.nix
    ./mosquitto.nix
    ./samba.nix
  ];

  networking.hostName = "cranium";

  boot.loader = {
    grub = {
      enable = true;
      device = "nodev";
      efiSupport = true;
    };
    efi.canTouchEfiVariables = true;
  };

  # Stock kernel instead of zen (set in the common config): ZFS and the
  # nvidia module are built and cached for it.
  boot.kernelPackages = lib.mkForce pkgs.linuxPackages;

  # A laptop used as a server: closing the lid does nothing, so it runs open
  # or closed, and the screen goes dark after a minute when nobody uses it.
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
  };
  boot.kernelParams = [ "consoleblank=60" ];

  # GTX 1060 Mobile (Pascal), for Jellyfin (NVENC) and Immich (NVENC, and
  # machine learning in its container, immich.nix). Pascal is not
  # supported by the open kernel module nor by the current driver branch;
  # 580 is the last branch that has it. There is no X server; this option is
  # still what turns the driver on. The Intel GPU stays unused.
  # A flake bump that changes the driver is switched to at night but the old
  # kernel module stays loaded: NVENC and CUDA fail until the next reboot.
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.graphics.enable = true;
  hardware.nvidia = {
    open = false;
    package = config.boot.kernelPackages.nvidiaPackages.legacy_580;
  };

  # uid 3000, her uid on the TrueNAS: what is hers on the pools stays hers
  # (pool-access.nix).
  users.users.${config.userConfig.username} = {
    uid = 3000;
    extraGroups = [ "network" "rfkill" "power" "wheel" ];
  };

  # The agent's uid as it is on this host, which ../common/agent-access.nix
  # needs for the memory ceiling on the agent's logins. 50% instead of its
  # 75%: the pools' cache, Immich and Jellyfin need the rest.
  users.users.agent.uid = 1000;
  systemd.slices."user-1000".sliceConfig.MemoryMax = "50%";

  # All state lives in /persist (impermanence). The database is left out:
  # copying the files of a running PostgreSQL does not give a usable copy.
  # Immich dumps it every night into its own folder on the pool instead
  # (immich.nix).
  services.restic.backups.cranium = {
    paths = [ "/persist" ];
    exclude = [
      "/persist/var/lib/postgresql"
      # downloaded again
      "/persist/var/cache/immich"
      # images, pulled again
      "/persist/var/lib/containers"
    ];
  };

  home-manager = {
    extraSpecialArgs = { inherit inputs outputs; };
    users.${config.userConfig.username} = import ../../home-manager/cranium/home.nix;
  };

  # allow deploying from other machines (nh os switch --target-host), wheel can sudo anyway
  nix.settings.trusted-users = [ "root" "@wheel" ];

  networking.firewall.allowedTCPPorts = [ 22 ];

  # What the phone reaches behind this host. Its backup comes here over ssh.
  # ssh to the others is for repairs on the go.
  # nixpad reaches everything (../common/machines.nix), the iPad
  # only the shares here (samba.nix).
  overlay.forward.phone = [
    { to = "packardserver"; ports = [ 22 80 443 ]; }
    { to = "dellserver"; ports = [ 22 ]; }
    { to = "precisionserver"; ports = [ 22 ]; }
  ];
}
