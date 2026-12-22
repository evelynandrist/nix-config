# The T3 window: T3's desktop app, connected to T3 on dellserver
# (nixos/dellserver/agent.nix), alone on workspace 1. Workspace 1 moves to
# the monitor above the laptop (DP-1 or the work monitor, see hyprland.nix)
# whenever one is connected, also at login, and Hyprland hands it back to
# the laptop when it is unplugged. A workspace rule can name only one
# monitor, hence the hook.
#
# The app runs no T3 server here: `localEnvironmentEnabled` below is what
# "Run agents on this computer" in its settings switches. It is paired with
# dellserver once, by hand. Links open in the normal browser, localhost
# links through the app's own port forward.
#
# mod+shift+O brings it back after it was closed (or goes to it).
# Its colours are the wallpaper's (theme/t3.nix) and change with it, live.
#
# The window from before, a Zen profile of its own, is still here as a way
# back:  zen-beta -P t3 --name=t3 --class=t3
# Once the app has proved itself, delete the profile (here and in
# theme.nix), `|t3` in the window rule and t3-tunnel.nix.
{ config, lib, pkgs, inputs, ... }:
let
  url = "https://t3.internal.qwt.ch";
  class = "com.t3tools.T3Code";
  # The agents and their tools run on dellserver, so the app needs none.
  t3code = (import ../../pkgs/t3code { inherit pkgs lib inputs; }).override {
    enableClaude = false;
    enableCodex = false;
    enableGitHub = false;
    enableGit = false;
  };
  t3-desktop = pkgs.symlinkJoin {
    name = "t3-desktop-${t3code.version}";
    paths = [ t3code ];
    nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
    # Without `t3`: it is for running a server.
    postBuild = ''
      rm $out/bin/t3
      wrapProgram $out/bin/t3code-desktop \
        --set T3CODE_DESKTOP_USER_CSS ${config.xdg.stateHome}/theme/t3.css \
        --set T3CODE_DESKTOP_LAUNCHER_PATH $out/bin/t3code-desktop
    '';
  };
  start = "${t3-desktop}/bin/t3code-desktop";
  t3-window = pkgs.writeShellApplication {
    name = "t3-window";
    runtimeInputs = [ pkgs.jq config.wayland.windowManager.hyprland.package ];
    text = ''
      hyprctl dispatch 'hl.dsp.focus({ workspace = "1" })' >/dev/null
      if hyprctl clients -j | jq -e 'any(.[]; .class == "${class}")' >/dev/null; then
        exit
      fi
      exec ${start}
    '';
  };
in {
  home.packages = [ t3-desktop t3-window ];
  keymap.apps.t3 = "t3-window";
  keymap.binds = [
    { mods = [ "mod" "shift" ]; key = "O"; app = "t3"; }
  ];

  # Merged into the app's own file, which it also writes itself.
  home.activation.t3RemoteOnly = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    t3Settings="$HOME/.t3/userdata/desktop-settings.json"
    if [ ! -s "$t3Settings" ]; then
      run mkdir -p "$(dirname "$t3Settings")"
      run cp --no-preserve=mode ${pkgs.writeText "desktop-settings.json" (builtins.toJSON { localEnvironmentEnabled = false; })} "$t3Settings"
    elif ! ${pkgs.jq}/bin/jq -e '.localEnvironmentEnabled == false' "$t3Settings" >/dev/null; then
      run ${pkgs.runtimeShell} -c '${pkgs.jq}/bin/jq ".localEnvironmentEnabled = false" "$1" > "$1.new" && mv "$1.new" "$1"' sh "$t3Settings"
    fi
  '';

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
        { match.class = "^(${lib.escapeRegex class}|t3)$"; workspace = "1 silent"; border_size = 0; no_shadow = true; }
      ];
      workspace_rule = [
        { workspace = "1"; gaps_out = 10; }
      ];
    };
  };
}
