{ ... }: {
  imports = [ ../common/cranium-backup.nix ];

  # All state lives in /persist (impermanence).
  services.restic.backups.cranium = {
    paths = [ "/persist" ];
    exclude = [
      # What is left of the Minecraft server, which moved home in 2026-12
      # (../precisionserver/minecraft). Its archive on cranium moved too.
      "/persist/data/minecraft-servers"
      "/persist/backups/minecraft"
    ];
  };

  # vaultwarden: services.vaultwarden.backupDir already writes a consistent
  # sqlite dump to /persist/data/vaultwarden every night at 23:00.
}
