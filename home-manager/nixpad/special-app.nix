# An app that lives on a special workspace of its own (Spotify, Teams): the
# script starts it if it is not running, and otherwise shows or hides its
# workspace. A window rule puts the window there and keeps it there.
{ config, lib, pkgs }:
{ workspace, class, command }:
pkgs.writeShellApplication {
  name = "special-${workspace}";
  runtimeInputs = [ pkgs.jq config.wayland.windowManager.hyprland.package ];
  text = ''
    if hyprctl clients -j | jq -e --arg c ${lib.escapeShellArg class} 'any(.[]; .class == $c)' >/dev/null; then
      hyprctl dispatch ${lib.escapeShellArg "hl.dsp.workspace.toggle_special(${lib.generators.toLua { } workspace})"} >/dev/null
    else
      hyprctl dispatch ${lib.escapeShellArg "hl.dsp.exec_cmd(${lib.generators.toLua { } command})"} >/dev/null
    fi
  '';
}
