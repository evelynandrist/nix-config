# The T3 window: T3 on dellserver (nixos/dellserver/agent.nix) in a Zen
# profile of its own, alone on workspace 1, see-through. `t3` has no
# client-only mode, so the client is this browser window; nixpad runs no
# T3 server. The profile is paired with dellserver once, by hand.
#
# Its window is named t3 (--name after the wrapper's own --name wins),
# so the rules below never hit the normal browser. The page area has no
# background of its own: T3's theme sets how much of the wallpaper shows.
# Tabs and toolbar are in Zen's compact mode, so links T3 opens as tabs are
# still reachable at the left edge.
{ config, lib, ... }:
let
  url = "https://t3.internal.qwt.ch";
  start = "zen-beta -P t3 --name=t3 --class=t3 ${url}";
  transparentContent = import ./zen-transparent-content.nix;
in {
  programs.zen-browser.profiles.t3 = {
    id = 1;
    settings = {
      "zen.welcome-screen.seen" = true;
      "zen.view.window.scheme" = 0; # dark
      "zen.view.compact.enable-at-startup" = true;
      "zen.view.compact.hide-tabbar" = true;
      "zen.view.compact.hide-toolbar" = true;
      # no margin and rounding around the page
      "zen.theme.content-element-separation" = 0;
      "zen.widget.linux.transparency" = true;
      "browser.tabs.allow_transparent_browser" = true;
    };
    userChrome = transparentContent;
  };

  wayland.windowManager.hyprland = {
    extraConfig = ''
      hl.on("hyprland.start", function()
        hl.exec_cmd(${lib.generators.toLua { } start})
      end)
    '';
    settings = {
      window_rule = [
        { match.class = "^t3$"; workspace = "1"; border_size = 0; no_shadow = true; }
      ];
      workspace_rule = [
        { workspace = "1"; gaps_out = 10; }
      ];
    };
  };
}
