# Music without Spotify:
#
#   music.qwt.ch            Navidrome, plays what Lidarr on packardserver
#                           puts into Media/Music
#   stats.music.qwt.ch      Koito, Evelyn's listening stats
#   stats-gf.music.qwt.ch   Koito, Evelyn's girlfriend's
#
# All three are public, through nginx on packardserver, the only host that
# may reach the ports here.
#
# Koito knows one user, hence two of them, while Navidrome sends everyone's
# plays to one address. That is the nginx below, on this host only: it asks
# the first Koito, and if that one does not know the token (401), the
# second. So whose stats a play lands in depends only on the token set in
# the Navidrome account.
#
# The first login of all three is made on the first start, with passwords
# generated here, because a Navidrome without an account offers its admin
# account to the first visitor:
#   sudo cat /var/lib/music-logins/env
# They only count while there is no account: change them in the apps.
#
# For stats, once per person: in Koito, Settings, API Keys, copy the key; in
# Navidrome, Personal, turn on "Scrobble to ListenBrainz" and paste it.
#
# Old plays: a Spotify export named Streaming_History_Audio*.json in
# /var/lib/koito*/import, then restart that Koito.
{ config, lib, pkgs, ... }:
let
  music = "/mnt/Neocortex/Media/Music";
  logins = "/var/lib/music-logins";
  navidromePort = 4533;
  scrobblePort = 4112;
  koitos = {
    koito = 4110;
    koito-gf = 4111;
  };
  needsLogins = {
    requires = [ "music-logins.service" ];
    after = [ "music-logins.service" ];
  };
in {
  services.navidrome = {
    enable = true;
    environmentFile = "${logins}/env";
    settings = {
      Address = "0.0.0.0";
      Port = navidromePort;
      MusicFolder = music;
      BaseUrl = "https://music.qwt.ch";
      ListenBrainz.BaseURL = "http://127.0.0.1:${toString scrobblePort}/apis/listenbrainz/1/";
      # Lidarr writes through Samba; should the watcher miss something
      Scanner.Schedule = "@every 24h";
    };
  };
  # The module would create the music folder, on the NVMe if the pool is
  # not there.
  systemd.tmpfiles.settings.navidromeDirs.${music} = lib.mkForce { };

  systemd.services = {
    music-logins = {
      description = "Generate the first passwords of Navidrome and Koito";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        StateDirectory = "music-logins";
        StateDirectoryMode = "0700";
        UMask = "0077";
      };
      script = ''
        [ -s ${logins}/env ] && exit
        pw() { ${pkgs.openssl}/bin/openssl rand -hex 12; }
        cat > ${logins}/env.new <<EOF
        # Navidrome and both Koitos, user: admin
        ND_DEVAUTOCREATEADMINPASSWORD=$(pw)
        KOITO_DEFAULT_PASSWORD=$(pw)
        EOF
        mv ${logins}/env.new ${logins}/env
      '';
    };

    navidrome = needsLogins // {
      unitConfig.RequiresMountsFor = [ music ];
    };
  } // lib.mapAttrs (name: port: needsLogins // {
    description = "Koito, listening stats (${name})";
    wants = [ "network-online.target" ];
    after = needsLogins.after ++ [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    environment = {
      KOITO_BIND_ADDR = "0.0.0.0";
      KOITO_LISTEN_PORT = toString port;
      KOITO_CONFIG_DIR = "/var/lib/${name}";
      # otherwise the stats are public
      KOITO_LOGIN_GATE = "true";
    };
    serviceConfig = {
      ExecStart = lib.getExe pkgs.koito;
      EnvironmentFile = "${logins}/env";
      User = name;
      Group = name;
      StateDirectory = name;
      StateDirectoryMode = "0700";
      UMask = "0077";
      Restart = "on-failure";
      RestartSec = "10s";

      CapabilityBoundingSet = "";
      NoNewPrivileges = true;
      PrivateDevices = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
    };
  }) koitos;

  users.users = {
    # reads the music, as Jellyfin does (pool-access.nix)
    navidrome.extraGroups = [ "pools" "media" ];
  } // lib.mapAttrs (name: _: { isSystemUser = true; group = name; }) koitos;
  users.groups = lib.mapAttrs (_: _: { }) koitos;

  services.nginx = {
    enable = true;
    virtualHosts.scrobble = {
      listen = [{ addr = "127.0.0.1"; port = scrobblePort; }];
      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString koitos.koito}";
        extraConfig = ''
          proxy_intercept_errors on;
          error_page 401 = @second;
        '';
      };
      locations."@second".proxyPass = "http://127.0.0.1:${toString koitos.koito-gf}";
    };
  };

  environment.persistence."/persist".directories =
    [ { directory = logins; mode = "0700"; } ]
    ++ map (name: {
      directory = "/var/lib/${name}";
      user = name;
      group = name;
      mode = "0700";
    }) ([ "navidrome" ] ++ lib.attrNames koitos);

  networking.firewall.extraCommands = lib.concatMapStrings (port: ''
    iptables -A nixos-fw -p tcp -s packardserver.internal.qwt.ch --dport ${toString port} -j nixos-fw-accept
  '') ([ navidromePort ] ++ lib.attrValues koitos);
}
