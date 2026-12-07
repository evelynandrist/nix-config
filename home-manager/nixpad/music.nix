# Spotify: the official app on the special workspace "music". In
# the bar, left after the workspaces (the right half has no room): the
# title, short so that ten workspaces still fit, the artist in its tooltip,
# and just the Spotify icon while nothing plays. Clicking it (or mod+M)
# starts the player or shows and hides it, right-click is play/pause,
# scrolling skips tracks. The media keys work for any player.
#
# The official app and not spotify-player, which fitted in a kitty and
# took the wallpaper's colours: spotify-player plays through librespot,
# and Spotify now refuses librespot the keys to decrypt the audio for
# most accounts, so it played silence (librespot issue #1649, no fix
# known). The app's own notification per track can be turned off in its
# settings: the bar shows the track.
{ config, lib, pkgs, ... }:
let
  player = "spotify"; # its MPRIS name, for playerctl
  class = "spotify";
  music = import ./special-app.nix { inherit config lib pkgs; } {
    workspace = "music";
    inherit class;
    # Native Wayland: under XWayland it is "Spotify", sets its class only
    # after the window appears, and so misses the window rule. nixpkgs'
    # wrapper would do this for NIXOS_OZONE_WL, which Hyprland's
    # environment does not have.
    command = "spotify --enable-features=UseOzonePlatform --ozone-platform=wayland";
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
  home.packages = [ pkgs.spotify music music-status ];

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
