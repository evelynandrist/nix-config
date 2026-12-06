# Spotify: spotify-player in a kitty on the special workspace "music". In
# the bar, left after the workspaces (the right half has no room): back,
# play/pause and next while the player runs, then the title, short so that
# eight workspaces still fit; the artist is in its tooltip. Clicking the
# title, or the Spotify icon while nothing runs, or mod+M starts the player
# or shows and hides it. The media keys work for any player.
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

  controlSignal = 7;

  # The title, one JSON line per change. Just the Spotify icon while
  # nothing plays, so there is always something to click. Each change
  # also tells the three buttons to look again.
  music-status = pkgs.writeShellApplication {
    name = "music-status";
    runtimeInputs = [ pkgs.playerctl pkgs.jq pkgs.procps ];
    text = ''
      idle() { echo '{"text":"󰓇","class":"stopped","tooltip":"Spotify"}'; }
      buttons() { pkill -RTMIN+${toString controlSignal} waybar || true; }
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
            buttons
          done
        idle
        buttons
        sleep 2
      done
    '';
  };

  # One button: nothing (hidden) while the player is not running.
  music-button = pkgs.writeShellApplication {
    name = "music-button";
    runtimeInputs = [ pkgs.playerctl ];
    text = ''
      status=$(playerctl -p ${player} status 2>/dev/null) || exit 0
      case "$1" in
        previous) echo '{"text":"󰒮","tooltip":"Previous"}' ;;
        next) echo '{"text":"󰒭","tooltip":"Next"}' ;;
        play-pause)
          if [ "$status" = Playing ]; then
            echo '{"text":"󰏤","tooltip":"Pause"}'
          else
            echo '{"text":"󰐊","tooltip":"Play"}'
          fi ;;
      esac
    '';
  };
  button = action: {
    exec = "music-button ${action}";
    return-type = "json";
    interval = "once";
    signal = controlSignal;
    on-click = "${playerctl} -p ${player} ${action}";
  };
in {
  home.packages = [ music music-status music-button ];

  programs.spotify-player = {
    enable = true;
    settings.enable_notify = false;
  };

  keymap.binds = [
    { mods = [ "mod" ]; key = "M"; raw.hyprland = execStr "special-music"; }
  ];

  wayland.windowManager.hyprland.settings = {
    window_rule = [
      { match.class = "^${class}$"; workspace = "special:music"; }
    ];
    bind = [
      { _args = [ "XF86AudioPlay" (exec "${playerctl} play-pause") ]; }
      { _args = [ "XF86AudioPause" (exec "${playerctl} pause") ]; }
      { _args = [ "XF86AudioNext" (exec "${playerctl} next") ]; }
      { _args = [ "XF86AudioPrev" (exec "${playerctl} previous") ]; }
    ];
  };

  programs.waybar.settings.mainBar = {
    "custom/music-previous" = button "previous";
    "custom/music-play-pause" = button "play-pause";
    "custom/music-next" = button "next";
    "custom/music" = {
      exec = "music-status";
      return-type = "json";
      escape = true;
      max-length = 22;
      on-click = "special-music";
    };
  };
}
