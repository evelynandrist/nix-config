# Actual Budget at budget.qwt.ch, on nixserver until 2026-12. At home for
# the same reason as Vaultwarden (vaultwarden.nix), and more so: Actual
# keeps the budget on the server unencrypted.
#
# The data is in /persist, so it is in the backup to cranium (backup.nix).
{ config, lib, pkgs, ... }: {
  services.actual = {
    enable = true;
    settings = {
      port = 31012;
      dataDir = "/persist/data/actual-budget";
    };
  };

  # In hardening.geoBlock.sites (nginx.nix).
  services.nginx.virtualHosts."budget.qwt.ch" = {
    enableACME = true;
    forceSSL = true;
    locations."/".proxyPass = "http://127.0.0.1:31012";
  };
}
