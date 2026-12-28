{ config, lib, pkgs, ... }: 
let
  dataDir = "/persist/data/media-stack";
  group = "mediastack";

  # Tubifarry, a Lidarr plugin: Soulseek (through slskd below) and YouTube as
  # sources for what usenet does not have. Someone else's program, not from
  # nixpkgs, running inside Lidarr, so it is pinned here. It has to be built
  # for the .NET of nixpkgs' Lidarr (net8.0). To update it, change it here:
  # it downloads its newest release at every start of Lidarr, but the next
  # start puts this one back before anything is loaded (preStart below).
  tubifarry = pkgs.fetchzip {
    url = "https://github.com/TypNull/Tubifarry/releases/download/v2.4.0/Tubifarry-v2.4.0.net8.0.zip";
    hash = "sha256-x/oRAfrCb++mS3kbIe/eRzgHRIk43U9taoxQykL5aJ8=";
    stripRoot = false;
  };
  tubifarryDir = "${dataDir}/lidarr/plugins/TypNull/Tubifarry";

  # Lidarr moves finished music from here into Media/Music
  soulseekDir = "${dataDir}/soulseek";
  youtubeDir = "${dataDir}/youtube";
in {
  # imports = [ ./bitthief.nix ];

  fileSystems."/mnt/neocortexmedia" = {
    device = "//cranium.internal.qwt.ch/Media";
    fsType = "cifs";
    options = let
      # this line prevents hanging on network split
      automount_opts = "x-systemd.automount,noauto,x-systemd.idle-timeout=60,x-systemd.device-timeout=5s,x-systemd.mount-timeout=5s";
      performance_opts = "vers=3.0,cache=none,rsize=1048576,wsize=1048576,actimeo=30,soft";
      credentials = "username=media-stack,password=thisisnotsecurebutitdoesnotmatter";

    in ["${automount_opts},${credentials},${performance_opts},uid=1000,gid=992,noperm"];
  };

  users.groups."${group}".gid = 992;

  # jellyfin runs on cranium (jellyfin.qwt.ch in nginx.nix proxies there)

  services.sonarr = {
    enable = true;
    dataDir = "${dataDir}/sonarr";
    group = "${group}";
  };

  services.radarr = {
    enable = true;
    dataDir = "${dataDir}/radarr";
    group = "${group}";
  };

  # music, into Media/Music
  services.lidarr = {
    enable = true;
    dataDir = "${dataDir}/lidarr";
    group = "${group}";
  };
  systemd.services.lidarr = {
    # For YouTube. The plugin would download its own ffmpeg. With Node.js it
    # makes a visitor id; without, it sends an empty one, and YouTube answers
    # "Sign in to confirm you're not a bot".
    path = [ pkgs.ffmpeg-headless pkgs.nodejs-slim ];
    # Copied, not linked: the plugin keeps its settings next to itself.
    preStart = ''
      mkdir -p ${tubifarryDir}
      rm -f ${tubifarryDir}/Lidarr.Plugin.*
      install -m 0644 ${tubifarry}/Lidarr.Plugin.Tubifarry.* ${tubifarryDir}/
    '';
  };

  # Soulseek. It shares nothing: uploading copyrighted music is what is not
  # allowed here, downloading it is. Some users refuse those who share
  # nothing; music that may be shared (Evelyn's dad's own, Creative Commons)
  # would go into shares.directories, never the folders of this file.
  services.slskd = {
    enable = true;
    domain = null; # the site is in nginx.nix
    group = "${group}";
    environmentFile = config.sops.templates."slskd.env".path;
    settings = {
      directories.downloads = soulseekDir;
      shares.directories = [ ];
    };
  };
  systemd.services.slskd = {
    # Lidarr, in the same group, moves the files away
    serviceConfig.UMask = "0002";
  };

  # A Soulseek account is made by logging in with a name nobody has, so there
  # is nothing to register. The API key is the one Lidarr gets.
  sops.secrets = lib.genAttrs [
    "music/soulseek_username"
    "music/soulseek_password"
    "music/slskd_password"
    "music/slskd_api_key"
  ] (_: { });
  sops.templates."slskd.env".content = ''
    SLSKD_SLSK_USERNAME='${config.sops.placeholder."music/soulseek_username"}'
    SLSKD_SLSK_PASSWORD='${config.sops.placeholder."music/soulseek_password"}'
    SLSKD_USERNAME=admin
    SLSKD_PASSWORD='${config.sops.placeholder."music/slskd_password"}'
    SLSKD_API_KEY='${config.sops.placeholder."music/slskd_api_key"}'
  '';
  environment.persistence."/persist".directories = [
    { directory = "/var/lib/slskd"; user = "slskd"; inherit group; mode = "0750"; }
  ];

  services.seerr = {
    enable = true;
    configDir = "${dataDir}/jellyseerr";
  };
  # # we need to override some options to use /persist as a data dir since the module doesn't support it
  # systemd.services.seerr.serviceConfig.BindPaths = lib.mkForce [
  #   "${dataDir}/jellyseerr/:${config.services.seerr.package}/share/config/"
  # ];
  systemd.services.seerr.serviceConfig.ReadWritePaths = [ "${dataDir}/jellyseerr/" ];
  systemd.services.seerr.serviceConfig.Group = "${group}";

  services.sabnzbd = {
    enable = true;
    # The module wants the settings in Nix; here sabnzbd keeps its own file
    # and is configured in its web interface. The configFile option is
    # deprecated, so the file is passed to the service directly below.
    configFile = null;
    group = "${group}";
  };
  # Started right at boot, sabnzbd hangs before it writes its first log line
  # and runs into the start timeout; started later it is up within a second.
  # Presumably it waits on the network, so order it after that, and retry in
  # case that is not the whole story.
  systemd.services.sabnzbd = {
    preStart = lib.mkForce "";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    serviceConfig = {
      ExecStart = lib.mkForce
        "${lib.getExe config.services.sabnzbd.package} -d -f ${dataDir}/sabnzbd/sabnzbd.ini";
      Restart = "on-failure";
      RestartSec = "30s";
    };
  };

  systemd.tmpfiles.rules = [
      "d '${dataDir}/jellyseerr' 0770 root ${group} - -"
      "d '${dataDir}/sabnzbd' 0700 sabnzbd ${group} - -"
      "d '${soulseekDir}' 2770 slskd ${group} - -"
      "d '${youtubeDir}' 2770 lidarr ${group} - -"
  ];
}
