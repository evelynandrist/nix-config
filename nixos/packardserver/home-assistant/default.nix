{ config, lib, pkgs, ... }: 
let
  configDir = "/persist/data/hass";
in {
  imports = [
    ./briefing.nix
  ];

  services.home-assistant = {
    enable = true;
    configDir = "${configDir}";
    # not using the module default (overrideAttrs doInstallCheck = false), that misses
    # the binary cache and rebuilds home-assistant locally. the plain package is cached.
    package = pkgs.home-assistant.override {
      # TEMP(flake-update): aiopyarr's tests (sonarr, radarr) do not run
      # with the pytest-asyncio of home-assistant's Python set, which is
      # too old for pytest 9.2. The library itself is fine. Put back
      # `package = pkgs.home-assistant;` once aiopyarr builds without
      # this. home-assistant itself still comes from the cache.
      packageOverrides = _: prev: {
        aiopyarr = prev.aiopyarr.overridePythonAttrs { doCheck = false; };
      };
    };
    extraPackages = ps: with ps; [
      openai
      pysabnzbd
    ];
    extraComponents = [
      # Components required to complete the onboarding
      "analytics"
      "google_translate"
      "met"
      "radio_browser"
      "shopping_list"
      # Recommended for fast zlib compression
      # https://www.home-assistant.io/integrations/isal
      "isal"

      "samsungtv"
      "spotify"
      "hue"
      "mystrom"
      "tuya"
      "webostv"
      "wiz"
      "mqtt"

      "ollama"
      "remote_calendar"

      "sabnzbd"
      "sonarr"
      "radarr"
      "jellyfin"

      "piper"
      "wyoming"
    ];
    customComponents = with pkgs; [
      # extended-openai-conversation
    ];
    config = {
      # Includes dependencies for a basic setup
      # https://www.home-assistant.io/integrations/default_config/
      default_config = {};
      "automation ui" = "!include automations.yaml";
      "scene ui"      = "!include scenes.yaml";
      "script ui"     = "!include scripts.yaml";
      http = {
	server_host = "127.0.0.1";
	trusted_proxies = [ "127.0.0.1" ];
	use_x_forwarded_for = true;
      };
    };
  };

  services.nginx.virtualHosts."home.qwt.ch" = {
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://127.0.0.1:8123";
      proxyWebsockets = true;
    };
    extraConfig = ''
      proxy_buffering off;
    '';
  };

  systemd.tmpfiles.rules = [
    "d '${configDir}' 0700 hass hass - -"
    "f '${configDir}/automations.yaml' 0600 hass hass - -"
    "f '${configDir}/scenes.yaml'      0600 hass hass - -"
    "f '${configDir}/scripts.yaml'     0600 hass hass - -"
  ];
}
