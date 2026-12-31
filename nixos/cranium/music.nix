# Music without Spotify:
#
#   music.qwt.ch            Navidrome, plays what Lidarr on packardserver
#                           puts into Media/Music. In the browser this is
#                           Nori (nixos/packardserver/nori.nix), Navidrome's
#                           own page is music.qwt.ch/app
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
# The first login of all three, `admin`, is made on the first start with a
# password from sops (music/ in secrets.yaml), because a Navidrome without an
# account offers its admin account to the first visitor. These passwords
# only count while there is no account; later changes are made in the apps.
#
# For stats, once per person: in Koito, Settings, API Keys, copy the key; in
# Navidrome, Personal, turn on "Scrobble to ListenBrainz" and paste it.
#
# Old plays: a Spotify export named Streaming_History_Audio*.json in
# /var/lib/koito*/import, then restart that Koito.
#
# Audiobooks are a second library in Navidrome, in Media/Audiobooks, where
# Lidarr does not reach. Navidrome keeps its list of libraries in its
# database: Settings, Libraries. Who sees one is set per user there.
#
# Playlists are private or public in Navidrome, nothing in between. Patched
# here: a private one whose description says @username is also seen and
# played, not edited, by that user. Admins see every playlist anyway.
#
# The Navidrome account `agent` is an admin and belongs to the agent
# (nixos/dellserver/agent.nix): only an admin can make playlists for others.
{ config, lib, pkgs, ... }:
let
  music = "/mnt/Neocortex/Media/Music";
  audiobooks = "/mnt/Neocortex/Media/Audiobooks";
  navidromePort = 4533;
  scrobblePort = 4112;
  koitos = {
    koito = 4110;
    koito-gf = 4111;
  };
  # what nginx on packardserver reaches here
  nginxPorts = [ navidromePort ] ++ lib.attrValues koitos;
  passwords = {
    navidrome = "music/navidrome_password";
    koito = "music/koito_password";
    koito-gf = "music/koito_gf_password";
  };
  envFile = name: config.sops.templates."${name}.env".path;
in {
  sops.secrets = lib.mapAttrs' (_: secret: lib.nameValuePair secret { }) passwords;
  sops.templates = lib.mapAttrs' (name: secret: lib.nameValuePair "${name}.env" {
    content = ''
      ${if name == "navidrome" then "ND_DEVAUTOCREATEADMINPASSWORD" else "KOITO_DEFAULT_PASSWORD"}='${config.sops.placeholder.${secret}}'
    '';
  }) passwords;

  services.navidrome = {
    enable = true;
    package = pkgs.navidrome.override {
      navidrome-unwrapped = pkgs.navidrome-unwrapped.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./navidrome-share-playlist.patch ];
      });
    };
    environmentFile = envFile "navidrome";
    settings = {
      Address = "0.0.0.0";
      Port = navidromePort;
      MusicFolder = music;
      BaseUrl = "https://music.qwt.ch";
      ListenBrainz.BaseURL = "http://127.0.0.1:${toString scrobblePort}/apis/listenbrainz/1/";
      # The song's own cover first: where the songs of an artist lie in one
      # folder, the folder.jpg next to them is a picture of the artist.
      CoverArtPriority = "embedded, cover.*, folder.*, front.*, external";
      # Lidarr writes through Samba; should the watcher miss something
      Scanner.Schedule = "@every 24h";
    };
  };
  # The module would create the music folder, on the NVMe if the pool is
  # not there.
  systemd.tmpfiles.settings.navidromeDirs.${music} = lib.mkForce { };

  systemd.services = {
    navidrome = {
      unitConfig.RequiresMountsFor = [ music ];
      # The module only lets Navidrome see MusicFolder. With the "-" it also
      # starts without this folder; one made later needs a restart.
      serviceConfig.BindReadOnlyPaths = [ "-${audiobooks}" ];
    };
  } // lib.mapAttrs (name: port: {
    description = "Koito, listening stats (${name})";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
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
      EnvironmentFile = envFile name;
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
    map (name: {
      directory = "/var/lib/${name}";
      user = name;
      group = name;
      mode = "0700";
    }) ([ "navidrome" ] ++ lib.attrNames koitos);

  overlay.accept.packardserver = nginxPorts;
}
