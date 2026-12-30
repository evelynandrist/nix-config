# Vaultwarden at vault.qwt.ch, on nixserver until 2026-12. At home because
# the VPS is the most exposed machine (the mail stack runs there) and its
# disk is readable for the provider.
#
# The backup to cranium (backup.nix) takes /persist, so both the live
# database and the nightly dump below are in it.
{ config, lib, pkgs, ... }: {
  environment.persistence."/persist".directories = [
    {
      directory = "/var/lib/bitwarden_rs";
    }
  ];

  services.vaultwarden = {
    enable = true;
    # a consistent sqlite dump, every night at 23:00
    backupDir = "/persist/data/vaultwarden";
    config = {
      DOMAIN = "https://vault.qwt.ch";
      SIGNUPS_ALLOWED = false;
      ROCKET_ADDRESS = "127.0.0.1";
      ROCKET_PORT = 8002;
      ROCKET_LOG = "critical";
    };
  };

  # In hardening.geoBlock.sites (nginx.nix); failed logins are counted by
  # the vaultwarden-login jail (../common/hardening.nix).
  services.nginx.virtualHosts."vault.qwt.ch" = {
    enableACME = true;
    forceSSL = true;
    locations."/".proxyPass = "http://127.0.0.1:8002";
    extraConfig = ''
      client_max_body_size 500M;
    '';
  };
}
