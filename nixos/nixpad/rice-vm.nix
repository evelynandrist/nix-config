# nixpad as a QEMU VM, for working on its look (Hyprland, waybar, wofi,
# hyprlock, the greeter) without touching the laptop. Built as the flake
# package `nixpad-vm`, never imported by nixpad itself: nixpad's own
# system does not change, and no host can switch to a package. The agent
# on dellserver runs it with `rice-vm` (home-manager/dellserver/agent.nix);
# how to use it is in the skill .claude/skills/rice-vm.
#
# Why a VM: Hyprland does not start as a user without a seat and a GPU,
# and nested in a headless compositor it fails on protocol versions. The
# agent gets no access to the real nixpad (Evelyn's GitHub login is there),
# so this is the place to look at a change before she deploys it herself.
#
# What differs from nixpad:
#   - Evelyn's user has the throwaway password `vm` and the agent's ssh
#     key. That is fine in a public repo: the VM has no secrets (no sops
#     key, so every secret is missing) and its ports are only on
#     dellserver's localhost.
#   - Off: the nightly upgrade, the pcloud backup, hypridle (it locks and
#     turns the display off after 15 and 20 minutes, and screenshots then
#     hang), the Secfix agent (it reports as the laptop: the VM must not
#     show up as a device), ClamAV (a GB of RAM and a download on every
#     boot), Docker and the root wipe (both fail in the VM and only add
#     noise to `systemctl --failed`).
#   - Hyprland gets a rule for QEMU's output Virtual-1 at the laptop
#     panel's mode. Without it the catch-all rule picks QEMU's largest
#     mode, 5120x2160. `rice-vm screen` changes it at runtime.
#
# The VM shares dellserver's /nix/store, so a file built on the host can be
# used in the VM at once. `files.<dir>` below is what `rice-vm apply`
# builds: the xdg.configFile entries of Evelyn's home-manager under
# ~/.config/<dir>, as the VM sees them (with the changes above). One set
# per directory, because building all of them takes 11 s and one 3 s.
{ config, lib, pkgs, ... }:
let
  user = config.userConfig.username;
  hm = config.home-manager.users.${user};
  configFiles = lib.filter (f: f.enable) (lib.attrValues hm.xdg.configFile);
in {
  users.users.${user} = {
    hashedPasswordFile = lib.mkForce null;
    password = "vm";
    # agent@dellserver, as in ../common/agent-access.nix
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID4Bn41L9SvJwW6xRdnysYEwDuhd9gG/5YD1WOGyuAvU agent@dellserver"
    ];
  };

  system.autoUpgrade.enable = lib.mkForce false;
  services.restic.backups = lib.mkForce { };
  services.kolide-launcher.enable = lib.mkForce false;
  services.clamav.daemon.enable = lib.mkForce false;
  services.clamav.updater.enable = lib.mkForce false;
  virtualisation.docker.enable = lib.mkForce false;
  boot.initrd.systemd.services.rollback-root.enable = false;

  home-manager.users.${user} = {
    services.hypridle.enable = lib.mkForce false;
    wayland.windowManager.hyprland.settings.monitor = [
      { output = "Virtual-1"; mode = "3840x2400@60"; position = "0x0"; scale = 2.5; }
    ];
  };

  virtualisation.vmVariant.virtualisation = {
    memorySize = 4096;
    cores = 4;
    # The display, VNC and the forwarded ssh port are set by rice-vm when
    # it starts QEMU: they belong to dellserver, not to the VM.
  };

  system.build.riceVm = config.system.build.vm // {
    files = lib.mapAttrs
      (dir: fs: pkgs.linkFarm "nixpad-vm-${dir}"
        (map (f: { name = f.target; path = f.source; }) fs))
      (lib.groupBy (f: lib.head (lib.splitString "/" (lib.removePrefix ".config/" f.target))) configFiles);
  };
}
