# Spotify: spotify-player in a kitty on the special workspace "music". In
# the bar, left after the workspaces (the right half has no room): the
# title, short so that ten workspaces still fit, the artist in its tooltip,
# and just the Spotify icon while nothing plays. Clicking it (or mod+M)
# starts the player or shows and hides it, right-click is play/pause,
# scrolling skips tracks. The media keys work for any player.
#
# spotify-player and not the official client: it fits in a terminal next
# to the other TUIs and takes kitty's colours, so it follows the
# wallpaper. It needs Spotify Premium; the first start opens the browser
# to log in (twice: once for playback, once for the Web API). Its own
# notification per track is off: the bar shows the track.
{ config, lib, pkgs, ... }:
let
  player = "spotify_player"; # its MPRIS name, for playerctl
  class = "spotify-player";
  music = import ./special-app.nix { inherit config lib pkgs; } {
    workspace = "music";
    inherit class;
    command = "kitty --class ${class} spotify_player";
  };
  execStr = cmd: "hl.dsp.exec_cmd(${lib.generators.toLua { } cmd})";
  exec = cmd: lib.generators.mkLuaInline (execStr cmd);
  playerctl = "${pkgs.playerctl}/bin/playerctl";

  # The title, one JSON line per change.
  music-status = pkgs.writeShellApplication {
    name = "music-status";
    runtimeInputs = [ pkgs.playerctl pkgs.jq ];
    text = ''
      idle() { echo '{"text":"󰓇","class":"stopped","tooltip":"Spotify"}'; }
      idle
      while true; do
        playerctl -p ${player} --follow metadata \
            --format $'{{status}}\t{{artist}}\t{{title}}' 2>/dev/null |
          while IFS=$'\t' read -r status artist title; do
            if [ -z "$title" ] || { [ "$status" != Playing ] && [ "$status" != Paused ]; }; then
              idle
            else
              jq -nc --arg text "󰓇 $title" --arg class "''${status,,}" \
                --arg tooltip "$title"$'\n'"$artist" \
                '{text: $text, class: $class, tooltip: $tooltip}'
            fi
          done
        idle
        sleep 2
      done
    '';
  };
in {
  home.packages = [ music music-status ];

  programs.spotify-player = {
    enable = true;
    # Without a client ID of its own, spotify-player logs in to the Web API
    # as ncspot with the redirect .../login, which Spotify rejects ("redirect_uri:
    # Not matching configuration"): ncspot's app now allows only
    # .../ncspot_login. The fallback client already uses that one, the
    # default path not yet (0.25.2, upstream issue #1107). login_redirect_uri
    # cannot simply be changed: the playback login uses it too, as Spotify's
    # own client, which wants /login. Drop this once nixpkgs has the fix.
    package = pkgs.spotify-player.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace spotify_player/src/client/mod.rs --replace-fail \
          'build_oauth(configs.app_config.login_redirect_uri.clone()),
                    config,' \
          'build_oauth(auth::NCSPOT_REDIRECT_URI.to_string()),
                    config,'
      '';
    });
    settings.enable_notify = false;
  };

  keymap.binds = [
    { mods = [ "mod" ]; key = "M"; raw.hyprland = execStr "special-music"; }
  ];

  wayland.windowManager.hyprland.settings = {
    window_rule = [
      { match.class = "^${class}$"; workspace = "special:music"; }
    ];
    workspace_rule = [
      { workspace = "special:music"; animation = "slidevert top"; }
    ];
    bind = [
      { _args = [ "XF86AudioPlay" (exec "${playerctl} play-pause") ]; }
      { _args = [ "XF86AudioPause" (exec "${playerctl} pause") ]; }
      { _args = [ "XF86AudioNext" (exec "${playerctl} next") ]; }
      { _args = [ "XF86AudioPrev" (exec "${playerctl} previous") ]; }
    ];
  };

  programs.waybar.settings.mainBar."custom/music" = {
    exec = "music-status";
    return-type = "json";
    escape = true;
    max-length = 16;
    on-click = "special-music";
    on-click-right = "${playerctl} -p ${player} play-pause";
    # A touchpad sends many small scroll events: one track per swipe.
    smooth-scrolling-threshold = 10;
    on-scroll-up = "${playerctl} -p ${player} next";
    on-scroll-down = "${playerctl} -p ${player} previous";
  };
}
