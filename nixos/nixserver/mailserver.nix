{ config, lib, pkgs, inputs, ... }: {
  imports = [ inputs.simple-nixos-mailserver.nixosModules.mailserver ];

  sops.secrets = {
    "mailserver/logins/evelyn" = { };
  };

  mailserver.stateVersion = 3;

  # The mailserver needs a local DNSSEC-validating resolver. Until 26.11 it
  # switched on Knot Resolver 5 (services.kresd) itself; this is version 6.
  services.knot-resolver.enable = true;

  mailserver = {
    enable = true;
    fqdn = "mail.andrist.dev";
    domains = [ "andrist.dev" ];
    storage.path = "/persist/data/mailserver/vmail";
    dkim.keyDirectory = "/persist/data/mailserver/dkim";
    x509.useACMEHost = config.mailserver.fqdn;
    enableImap = true;

    accounts = {
      "evelyn@andrist.dev" = {
	hashedPasswordFile = config.sops.secrets."mailserver/logins/evelyn".path;
	aliases = [ "postmaster@andrist.dev" "felix@andrist.dev" ];
      };
    };
  };

  # Over IPv4, mail leaves from 62.83.203.23. netcup's range is on
  # Spamhaus's PBL, and receivers that use that list reject mail from it.
  # Spamhaus took this address off on 2026-12-30 and says such an exclusion
  # is valid for one year. If mail bounces with a Spamhaus reason, send the
  # removal form again: check.spamhaus.org, "I am running my own mail
  # server".
  #
  # The host has three IPv6 addresses (configuration.nix). Receivers look up
  # the reverse name of the one a mail comes from, and only this one is
  # called mail.andrist.dev.
  services.postfix.settings.main.smtp_bind_address6 = "2a03:4000:2a:117f::25";

  services.roundcube = {
    enable = true;
    # this is the url of the vhost, not necessarily the same as the fqdn of
    # the mailserver
    hostName = config.mailserver.fqdn;
    extraConfig = ''
      $config['smtp_host'] = "ssl://${config.mailserver.fqdn}:465";
      $config['smtp_user'] = "%u";
      $config['smtp_pass'] = "%p";
    '';
  };

  # increase greylist threshold to let mails from openai.com through
  services.rspamd.extraConfig = ''
    actions {
      reject = 15; # Reject message when reaching this score
      greylist = 9; # Apply greylisting when reaching this score, default is 4
      add_header = 6; # Add header when reaching this score
    }
  '';
}
