# Teams: teams-for-linux on the special workspace "teams". mod+C starts it
# if it is not running, and otherwise shows or hides it. It does not start
# at login: nixpad is also a private machine, and Teams would show Evelyn
# online at every login.
#
# The colours come from the wallpaper (theme/teams.css, written by
# theme-switch), but Teams reads them only when it starts: a new palette
# shows after quitting it from the tray and starting it again.
#
# config.json comes from here, so Teams' own Settings menu cannot save to
# it: settings go here instead.
{ config, lib, pkgs, ... }:
let
  class = "teams-for-linux";
  teams = import ./special-app.nix { inherit config lib pkgs; } {
    workspace = "teams";
    inherit class;
    command = "teams-for-linux";
  };
in {
  home.packages = [ pkgs.teams-for-linux teams ];

  xdg.configFile."teams-for-linux/config.json".text = builtins.toJSON {
    appearance = {
      cssLocation = "${config.xdg.stateHome}/theme/teams.css";
      followSystemTheme = true;
    };
  };

  keymap.binds = [
    { mods = [ "mod" ]; key = "C"; raw.hyprland = "hl.dsp.exec_cmd(${lib.generators.toLua { } "special-teams"})"; }
  ];

  wayland.windowManager.hyprland.settings = {
    window_rule = [
      { match.class = "^${class}$"; workspace = "special:teams"; }
    ];
    workspace_rule = [
      { workspace = "special:teams"; animation = "slidevert top"; }
    ];
  };
}
