{ config, lib, pkgs, ... }: {
  services.nginx =
  let
    cloudflareIPv4s = builtins.fetchurl {
      url = "https://www.cloudflare.com/ips-v4";
      sha256 = "0ywy9sg7spafi3gm9q5wb59lbiq0swvf0q3iazl0maq1pj1nsb7h";
    };
    cloudflareIPv6s = builtins.fetchurl {
      url = "https://www.cloudflare.com/ips-v6";
      sha256 = "1ad09hijignj6zlqvdjxv7rjj8567z357zfavv201b9vx3ikk7cy";
    };
    allowCloudflareIPv4s =
      lib.concatMapStrings (ip: "allow ${ip};\n")
	(lib.strings.splitString "\n" (builtins.readFile "${cloudflareIPv4s}"));
    allowCloudflareIPv6s =
      lib.concatMapStrings (ip: "allow ${ip};\n")
	(lib.strings.splitString "\n" (builtins.readFile "${cloudflareIPv6s}"));

    # Sites under internal.qwt.ch: only through the WireGuard overlay
    # (../common/overlay.nix). nginx also answers on the home network and on
    # the public address, so without the allow/deny anyone who guesses a name
    # gets in. Names without a site here end up at the catch-all below (the
    # wildcard record sends all of *.internal.qwt.ch to this host).
    overlayRange = (import ../common/machines.nix).overlay.range;
    internalSite = { upstream, websockets ? false, extraConfig ? "" }: {
      useACMEHost = "internal.qwt.ch";
      forceSSL = true;
      locations."/" = {
        proxyPass = upstream;
        proxyWebsockets = websockets;
      };
      extraConfig = ''
        allow ${overlayRange};
        deny all;
        ${extraConfig}
      '';
    };
  in {
    enable = true;
    recommendedProxySettings = true;
    recommendedTlsSettings = true;
    virtualHosts = {
      "_" = {
	globalRedirect = "rr.qwt.ch";
	default = true;
      };
      "photos.qwt.ch" = {
	enableACME = true;
	forceSSL = true;
	locations."/" = {
	  proxyPass = "http://cranium.internal.qwt.ch:30041";
	  proxyWebsockets = true;
	};
	extraConfig = ''
	  # allow large file uploads
	  client_max_body_size 50000M;

	  # set timeout
	  proxy_read_timeout 600s;
	  proxy_send_timeout 600s;
	  send_timeout       600s;
	'';
      };
 #      "jellyfin.qwt.ch" = {
	# enableACME = true;
	# forceSSL = true;
	# locations."/" = {
	#   proxyPass = "http://127.0.0.1:8096";
	#   proxyWebsockets = true;
	# };
 #      };
      "jellyfin.qwt.ch" = {
	enableACME = true;
	forceSSL = true;
	locations."/" = {
	  proxyPass = "http://cranium.internal.qwt.ch:30013";
	  proxyWebsockets = true;
	};
      };
      # TEMP(flake-update): the Yule Cat, a Christmas game. Remove it on or
      # after 2027-01-10, not before: this site, the tmpfiles rule for
      # /persist/miau and the geoBlock entry, all in this file.
      "miau.qwt.ch" = {
        enableACME = true;
        forceSSL = true;
        root = "/persist/miau";
      };
      # Navidrome, with Nori as its page in the browser (nori.nix), and the
      # two Koitos (nixos/cranium/music.nix). What the apps call goes straight
      # to Navidrome, so they play on without Nori. Navidrome's own page is
      # /app.
      "music.qwt.ch" = {
	enableACME = true;
	forceSSL = true;
	locations."/".proxyPass = "http://127.0.0.1:4534";
	# without the slash its page looks for its scripts at Nori: blank
	locations."= /app".return = "301 /app/";
	locations."~ ^/(app|api|auth|rest|share|ping)(/|$)" = {
	  proxyPass = "http://cranium.internal.qwt.ch:4533";
	  proxyWebsockets = true;
	};
      };
      "stats.music.qwt.ch" = {
	enableACME = true;
	forceSSL = true;
	locations."/" = {
	  proxyPass = "http://cranium.internal.qwt.ch:4110";
	  proxyWebsockets = true;
	};
      };
      "stats-gf.music.qwt.ch" = {
	enableACME = true;
	forceSSL = true;
	locations."/" = {
	  proxyPass = "http://cranium.internal.qwt.ch:4111";
	  proxyWebsockets = true;
	};
      };
      "sonarr.internal.qwt.ch" = internalSite { upstream = "http://127.0.0.1:8989"; };
      "radarr.internal.qwt.ch" = internalSite { upstream = "http://127.0.0.1:7878"; };
      "lidarr.internal.qwt.ch" = internalSite { upstream = "http://127.0.0.1:8686"; };
      "slskd.internal.qwt.ch" = internalSite { upstream = "http://127.0.0.1:5030"; websockets = true; };
      "jellyseerr.qwt.ch" = {
	enableACME = true;
	forceSSL = true;
	locations."/" = {
	  proxyPass = "http://127.0.0.1:5055";
	};
      };
      "sabnzbd.internal.qwt.ch" = internalSite { upstream = "http://127.0.0.1:8080"; };
      "radicale.internal.qwt.ch" = internalSite {
        upstream = "http://127.0.0.1:5232";
        # imports of whole calendars or address books
        extraConfig = "client_max_body_size 100M;";
      };
      "paperless.internal.qwt.ch" = internalSite {
        upstream = "http://dellserver.internal.qwt.ch:28981";
        websockets = true;
        # uploads of large scans through the web UI
        extraConfig = "client_max_body_size 0;";
      };
      # Obsidian's sync (nixos/cranium/livesync.nix). No body limit: photos
      # are uploaded in batches. No buffering: the plugin keeps a request open
      # and waits for changes on it, and its first download stalls with it.
      "livesync.internal.qwt.ch" = internalSite {
        upstream = "http://cranium.internal.qwt.ch:5984";
        extraConfig = ''
          client_max_body_size 0;
          proxy_buffering off;
          proxy_read_timeout 600s;
        '';
      };
      # T3 Code on dellserver (nixos/dellserver/agent.nix). The credential
      # endpoint for T3 Connect is always mounted; it is only for T3's own
      # tunnel, which is not used (publish-only), so nobody may reach it.
      "t3.internal.qwt.ch" = lib.recursiveUpdate
        (internalSite {
          upstream = "http://dellserver.internal.qwt.ch:3773";
          websockets = true;
        })
        { locations."= /api/t3-connect/mint-credential".return = "404"; };
      "mainsail.internal.qwt.ch" = internalSite {
        upstream = "http://anycubic.internal.qwt.ch";
        websockets = true;
        # gcode uploads
        extraConfig = "client_max_body_size 0;";
      };
      # Dev servers the agent runs on dellserver, for a front-end whose
      # sign-in and API only accept a page under a known https address, so
      # that it can be opened on a phone, where the page cannot be localhost.
      # The names are registered there one by one, hence three fixed ones,
      # for three dev servers side by side. Ports 3000 to 3002: that
      # front-end's default and the two after it, and not in the tunnel's
      # range (nixos/dellserver/t3-tunnel-ports.nix), where any project's dev
      # server may sit. dellserver opens them for this host (agent.nix).
      # websockets: hot reload.
      "rimon.internal.qwt.ch" = internalSite { upstream = "http://dellserver.internal.qwt.ch:3000"; websockets = true; };
      "rimon2.internal.qwt.ch" = internalSite { upstream = "http://dellserver.internal.qwt.ch:3001"; websockets = true; };
      "rimon3.internal.qwt.ch" = internalSite { upstream = "http://dellserver.internal.qwt.ch:3002"; websockets = true; };
      # The back-ends of those three, when the agent runs them too instead
      # of pointing the front-end at the deployed test ones: the API on
      # 3010 to 3012 and the document chat on 3020 to 3022, one of each per
      # front-end. The page calls them from the browser, so they need https
      # names of their own. websockets: the API's live connections. No body
      # limit: uploads. No buffering and a long read timeout: both stream
      # answers that pause for longer than nginx's 60 seconds.
    } // lib.listToAttrs (lib.concatMap
      (n:
        let
          name = "rimon${lib.optionalString (n > 0) (toString (n + 1))}";
          backend = suffix: port: lib.nameValuePair "${name}-${suffix}.internal.qwt.ch" (internalSite {
            upstream = "http://dellserver.internal.qwt.ch:${toString (port + n)}";
            websockets = true;
            extraConfig = ''
              client_max_body_size 0;
              proxy_buffering off;
              proxy_read_timeout 600s;
            '';
          });
        in [ (backend "api" 3010) (backend "walter" 3020) ])
      [ 0 1 2 ]);
  };

  # The agent copies the game in here.
  systemd.tmpfiles.rules = [ "d /persist/miau 0755 agent agent -" ];

  # Everything public on this host. home, backup, vault and budget are
  # defined in home-assistant/, backup.nix, vaultwarden.nix and
  # actual-budget.nix.
  hardening.geoBlock.sites = [
    "photos.qwt.ch"
    "jellyfin.qwt.ch"
    "jellyseerr.qwt.ch"
    "music.qwt.ch"
    "stats.music.qwt.ch"
    "stats-gf.music.qwt.ch"
    "home.qwt.ch"
    "backup.qwt.ch"
    "vault.qwt.ch"
    "budget.qwt.ch"
    "miau.qwt.ch"
  ];

  security.acme = {
    acceptTerms = true;
    defaults.email = "evelyn@andrist.dev";

    # One wildcard certificate for all internal sites. The names resolve to
    # private addresses, so Let's Encrypt cannot reach them over HTTP; the
    # proof goes through a DNS record at Cloudflare instead.
    certs."internal.qwt.ch" = {
      domain = "*.internal.qwt.ch";
      dnsProvider = "cloudflare";
      credentialFiles."CLOUDFLARE_DNS_API_TOKEN_FILE" =
        config.sops.secrets."cloudflare/dns_api_token".path;
      group = config.services.nginx.group;
      # Before asking Let's Encrypt, lego waits until it can see the record
      # itself. Through the router's DNS that timed out (an old "no such
      # record" answer is kept for 30 minutes), so only ask Cloudflare's own
      # name servers.
      extraLegoFlags = [ "--dns.propagation.disable-rns" ];
    };
  };

  # Can edit DNS for all of qwt.ch, so it is kept out of secrets.yaml, which
  # every host can read.
  sops.secrets."cloudflare/dns_api_token".sopsFile = ../../secrets/internal.yaml;
}
