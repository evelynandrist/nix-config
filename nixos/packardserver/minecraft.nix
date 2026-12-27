# The web pages of the Minecraft server (../precisionserver/minecraft): the
# map, the voice chat page and the resource pack. The game itself does not
# come through here, the router sends it straight to precisionserver.
#
# Cloudflare: mc.qwt.ch is a CNAME to orchard.qwt.ch (home), voice.mc a CNAME
# to mc.qwt.ch, both "DNS only": the game and the audio cannot go through the
# proxy. Open to every country on purpose, so not in hardening.geoBlock.
{ config, pkgs, ... }:
let
  server = "precisionserver.internal.qwt.ch";
  homeIpDir = "/run/nginx-home-ip";

  # The same store path as on precisionserver, which puts its name into
  # server.properties
  javaPack = pkgs.callPackage ../precisionserver/minecraft/java-pack {
    icons = pkgs.callPackage ../precisionserver/minecraft/sidebar-icons { };
  };
  # Only the name (an attribute name can't refer to a store path); `alias`
  # below keeps the pack itself in the system.
  javaPackPath = "/pack/${builtins.unsafeDiscardStringContext (baseNameOf javaPack)}";
in {
  # BlueMap. From home the map opens directly, from anywhere else it asks for
  # a login.
  # Add a login: `htpasswd -nB <name>` and append the line to
  # obstgarten/bluemap/htpasswd in secrets/secrets.yaml.
  sops.secrets."obstgarten/bluemap/htpasswd" = {
    owner = config.services.nginx.user;
    reloadUnits = [ "nginx.service" ];
  };

  services.nginx.virtualHosts."mc.qwt.ch" = {
    enableACME = true;
    forceSSL = true;
    basicAuthFile = config.sops.secrets."obstgarten/bluemap/htpasswd".path;
    locations."/" = {
      proxyPass = "http://${server}:8100";
      # Glob, so nginx still starts while the file doesn't exist yet
      # (then everyone just gets the login)
      extraConfig = ''
        satisfy any;
        include ${homeIpDir}/*.conf;
        deny all;
      '';
    };
    # The Java resource pack: the game downloads it without a login
    locations."= ${javaPackPath}" = {
      alias = javaPack;
      extraConfig = "auth_basic off;";
    };
  };

  # Voice chat web page (SimpleVoice-Geyser). No basic auth: players log in
  # with a one-time code / QR link from the game (or name + voice password).
  # The plugin reads X-Real-IP (recommendedProxySettings) to rate-limit codes.
  services.nginx.virtualHosts."voice.mc.qwt.ch" = {
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://${server}:8110";
      proxyWebsockets = true; # the audio runs over a websocket
      # The server only sends while someone talks. With nginx's default 60s
      # it cut the websocket after a minute of silence (code 1006, the page
      # reconnected every minute).
      extraConfig = ''
        proxy_read_timeout 1h;
        proxy_send_timeout 1h;
      '';
    };
  };

  # A device at home that opens mc.qwt.ch goes through the router's public
  # address and arrives here with that one, not with its own 192.168.1.x.
  # nginx `allow` only takes addresses, so resolve the DDNS name regularly.
  systemd.services.nginx-home-ip = {
    description = "Allow the home IP (orchard.qwt.ch) on mc.qwt.ch without login";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig.Type = "oneshot";
    path = with pkgs; [ getent gawk gnugrep coreutils systemd ];
    script = ''
      ip="$(getent ahostsv4 orchard.qwt.ch | awk 'NR == 1 { print $1 }')"
      if ! grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$' <<<"$ip"; then
        echo "could not resolve orchard.qwt.ch, keeping the previous address" >&2
        exit 0
      fi

      mkdir -p ${homeIpDir}
      new="allow $ip;"
      if [ "$(cat ${homeIpDir}/home.conf 2>/dev/null)" != "$new" ]; then
        echo "$new" > ${homeIpDir}/home.conf
        echo "home IP is now $ip"
        systemctl try-reload-or-restart nginx.service
      fi
    '';
  };
  systemd.timers.nginx-home-ip = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnActiveSec = "10s";
      OnUnitActiveSec = "5min";
    };
  };
}
