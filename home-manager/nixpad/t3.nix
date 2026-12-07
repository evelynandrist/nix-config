# The T3 window: T3 on dellserver (nixos/dellserver/agent.nix) in a Zen
# profile of its own, alone on workspace 1. Workspace 1 moves to the
# monitor above the laptop (DP-1 or the work monitor, see hyprland.nix)
# whenever one is connected, also at login, and Hyprland hands it back to
# the laptop when it is unplugged. A workspace rule can name only one
# monitor, hence the hook. `t3` has no
# client-only mode, so the client is this browser window; nixpad runs no
# T3 server. The profile is paired with dellserver once, by hand.
#
# Its window is named t3 (--name after the wrapper's own --name wins),
# so the rules below never hit the normal browser. The page area has no
# background of its own: the theme (theme/t3.nix) paints it.
# Tabs and toolbar are in Zen's compact mode, so links T3 opens as tabs are
# still reachable at the left edge.
#
# mod+shift+O brings it back after it was closed (or goes to it), and
# theme-switch restarts it through the same command when the colours
# change.
{ config, lib, pkgs, ... }:
let
  url = "https://t3.internal.qwt.ch";
  # No URL: T3 is the profile's homepage (below). Since Zen 1.25 a URL on
  # the command line counts as a link from another app and opens in a
  # "Little Zen" window of its own, next to the normal window.
  start = "zen-beta -P t3 --name=t3 --class=t3";
  # Starting it a second time would only show "Zen is already running".
  t3-window = pkgs.writeShellApplication {
    name = "t3-window";
    runtimeInputs = [ pkgs.jq config.wayland.windowManager.hyprland.package ];
    text = ''
      focus() { hyprctl dispatch 'hl.dsp.focus({ workspace = "1" })' >/dev/null; }
      if hyprctl clients -j | jq -e 'any(.[]; .class == "t3")' >/dev/null; then
        focus
        exit
      fi
      # --stay: theme-switch, which leaves you where you are.
      [ "''${1:-}" = --stay ] || focus
      exec ${start}
    '';
  };
in {
  home.packages = [ t3-window ];
  keymap.apps.t3 = "t3-window";
  keymap.binds = [
    { mods = [ "mod" "shift" ]; key = "O"; app = "t3"; }
  ];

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
      # Each start opens only T3, as the homepage. Zen's default (3)
      # restores the last session instead, with whatever tabs T3 opened.
      # Without it Zen restores only pinned tabs, unless the last
      # run crashed; theme-switch's kill can count as one, so not then
      # either. After a Zen update it still restores everything once.
      "browser.startup.page" = 1;
      "browser.startup.homepage" = url;
      "browser.sessionstore.resume_from_crash" = false;
    };
    # userChrome.css and userContent.css come from theme.nix.
  };

  wayland.windowManager.hyprland = {
    extraConfig = ''
      local function t3_to_external(mon)
        if mon.name ~= "DP-1" and not mon.description:find("HP E242", 1, true) then return end
        if not hl.get_workspace("1") then return end
        hl.dispatch(hl.dsp.workspace.move({ workspace = "1", monitor = mon.name }))
      end
      hl.on("monitor.added", t3_to_external)
      hl.on("hyprland.start", function()
        hl.exec_cmd(${lib.generators.toLua { } start})
        for _, mon in ipairs(hl.get_monitors()) do t3_to_external(mon) end
      end)
    '';
    settings = {
      window_rule = [
        { match.class = "^t3$"; workspace = "1 silent"; border_size = 0; no_shadow = true; }
      ];
      workspace_rule = [
        { workspace = "1"; gaps_out = 10; }
      ];
    };
  };
}
