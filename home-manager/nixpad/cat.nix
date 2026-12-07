# The cat in the middle of the bar: wayland-bongocat, playing along with
# the keyboard. Its keyboard access is the wrapper in
# nixos/nixpad/bongocat.nix and nothing else.
#
# Besides typing it reacts to:
#   - a notification: surprised; a finished T3 thread: cheering
#     (swaync runs the first of its scripts that matches)
#   - do-not-disturb: hidden while it is on
#   - a wallpaper switch: sparkles (theme.nix)
#   - five minutes without typing: asleep
# and on its own it blinks, twitches an ear, yawns, sweats when typing
# fast, and hides under fullscreen windows. Original colours: tinting only
# the paws and blush did little, and the sprite is what Evelyn liked.
{ lib, pkgs, ... }:
let
  # Control commands go to the running cat over a socket of Evelyn's; they
  # need no group, so not the wrapper.
  bongocat = "${pkgs.wayland-bongocat}/bin/bongocat";

  cat-react = pkgs.writeShellScript "cat-react" ''
    ${bongocat} --emote "$1" >/dev/null 2>&1 || true
  '';

  # Hidden while do-not-disturb is on, from swaync's state.
  cat-dnd = pkgs.writeShellApplication {
    name = "cat-dnd";
    runtimeInputs = [ pkgs.swaynotificationcenter pkgs.jq ];
    text = ''
      swaync-client -s | jq --unbuffered -r '.dnd' | while read -r dnd; do
        if [ "$dnd" = true ]; then
          ${bongocat} --hide >/dev/null 2>&1 || true
        else
          ${bongocat} --show >/dev/null 2>&1 || true
        fi
      done
    '';
  };

  session = {
    PartOf = [ "graphical-session.target" ];
    After = [ "graphical-session.target" ];
  };
in {
  home.packages = [ pkgs.wayland-bongocat ];

  # The bar is 30 px high with 10 px around it; the cat sits in that
  # 50 px strip, over the bar's empty middle, clicks pass through it. The
  # strip centres the sprite, which has room around the cat: at 57 (the
  # default is 40) and 4 px down, its ears touch the bar's top edge and
  # its outline ends on the bottom edge, and the paws reach out below the bar
  # while it taps. 50 px right of the middle: with ten workspaces in use
  # and a title playing the left half reaches the middle, and with Teams
  # in the tray and a notification count the right half comes to about
  # 30 px of the cat; this keeps the two gaps even.
  xdg.configFile."bongocat/bongocat.conf".text = lib.generators.toKeyValue { } {
    cat_height = 57;
    cat_align = "center";
    cat_x_offset = 50;
    cat_y_offset = 4;
    overlay_height = 50;
    overlay_opacity = 0;
    overlay_position = "top";
    layer = "overlay";
    input_sources = "keyboard";
    idle_sleep_timeout = 300;
  };

  systemd.user.services.bongocat = {
    Unit = session // { Description = "The cat in the bar"; };
    Service = {
      ExecStart = "/run/wrappers/bin/bongocat --watch-config";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.bongocat-dnd = {
    Unit = session // {
      Description = "The cat hides under do-not-disturb";
      After = [ "graphical-session.target" "bongocat.service" "swaync.service" ];
    };
    Service = {
      ExecStart = lib.getExe cat-dnd;
      Restart = "always";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # The keys sort before each other in the generated JSON, and swaync runs
  # only the first script that matches.
  services.swaync.settings.scripts = {
    "1-t3-done" = { summary = "^Thread completed$"; exec = "${cat-react} cheer"; };
    "2-any" = { summary = ".*"; exec = "${cat-react} surprise"; };
  };
}
