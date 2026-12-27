# The Minecraft archive on cranium.
#
# Every night, the snapshots of the local hourly repository (./default.nix)
# that cranium does not have yet are copied over, as snapshots: the archive
# ends up with one per hour, without pausing the world a second time. The
# local repository only keeps two weeks; the archive keeps everything, which
# is what a timelapse gets rendered from later. A day of play adds ~200 MB, a
# quiet day a few MB (measured 2026-11).
#
# Bring the world back, also after a reinstall (the server does not start
# without it, and `chown` because the user's number differs between hosts):
#   sudo systemctl stop minecraft-server-obstgarten
#   sudo restic-minecraft-archive restore latest --target /
#   sudo chown -R minecraft:minecraft /persist/data/minecraft-servers
#   sudo systemctl start minecraft-server-obstgarten
{ config, lib, pkgs, ... }:
let
  local = config.services.restic.backups.minecraft;
  cranium = config.services.restic.backups.cranium;
  dataDir = config.services.minecraft-servers.dataDir;

  # Second repository of this host on the rest-server, next to the general
  # one, with the same login, but nothing is ever forgotten in it. It was
  # started on nixserver and moved here with the server (2026-12), so it is
  # still encrypted with nixserver's password.
  archivePassword = "backup/nixserver/repo_password";
  archiveEnv = {
    RESTIC_REPOSITORY = "rest:https://backup.qwt.ch/${config.networking.hostName}/minecraft/";
    RESTIC_PASSWORD_FILE = config.sops.secrets.${archivePassword}.path;
  };

  # sudo restic-minecraft-archive snapshots / mount / restore ...
  archiveWrapper = pkgs.writeShellScriptBin "restic-minecraft-archive" ''
    set -a
    . ${cranium.environmentFile}
    set +a
    ${lib.concatStrings (lib.mapAttrsToList (k: v: "export ${k}=${lib.escapeShellArg v}\n") archiveEnv)}
    exec ${pkgs.restic}/bin/restic "$@"
  '';

  # Without the world there is nothing to back up, and an empty snapshot
  # would be the newest one.
  onlyWithWorld.ConditionPathExists = "${dataDir}/obstgarten/world/level.dat";
in {
  sops.secrets.${archivePassword} = { };

  # Not in the general backup: neither the live world (it would be copied
  # while the server writes to it), nor the local restic repository as files.
  services.restic.backups.cranium.exclude = [
    dataDir
    local.repository
  ];

  systemd.services.restic-minecraft-archive = {
    description = "Copy the local minecraft snapshots to cranium";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    unitConfig = onlyWithWorld // { OnFailure = [ "restic-cranium-failed.service" ]; };
    environment = archiveEnv // {
      RESTIC_FROM_REPOSITORY = local.repository;
      RESTIC_FROM_PASSWORD_FILE = local.passwordFile;
      RESTIC_CACHE_DIR = "/var/cache/restic-minecraft-archive";
    };
    path = [ pkgs.restic ];
    serviceConfig = {
      Type = "oneshot";
      EnvironmentFile = cranium.environmentFile;
      CacheDirectory = "restic-minecraft-archive";
    };
    script = ''
      # --retry-lock: the local repository is locked while its own prune runs
      restic copy --retry-lock 15m
      restic check --retry-lock 15m
    '';
  };
  systemd.timers.restic-minecraft-archive = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      # after the 03:00 snapshot, before the 04:30 restart
      OnCalendar = "*-*-* 03:10:00 Europe/Zurich";
      Persistent = true;
    };
  };

  # The hourly backup waits while the copy runs (the first one takes a
  # while), its prune could not lock the repository anyway. A running oneshot
  # unit holds back units that are ordered after it.
  systemd.services.restic-backups-minecraft = {
    after = [ "restic-minecraft-archive.service" ];
    unitConfig = onlyWithWorld;
  };

  environment.systemPackages = [ archiveWrapper ];
}
