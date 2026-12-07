# Notifications: swaync. Popups top right under the bar, the panel with
# the history on mod+X (mod+shift+X dismisses them all), and a bell in the
# bar with the count; clicking it opens the panel, right-clicking it
# toggles do-not-disturb.
#
# Styled like wofi: see-through, blurred, 10px corners, an accent border,
# colours from theme.nix (theme-switch reloads the CSS). The blur is
# backdrop-filter, not a Hyprland layer rule: GTK 4.24 hands a backdrop
# blur of 20px or more to the compositor as the area to blur (the
# ext-background-effect protocol), and Hyprland then ignores its own blur
# rule for the window. Hyprland draws it with its usual strength, only
# behind the cards, corners included.
#
# swaync and not mako: the panel with history and do-not-disturb, and its
# CSS can match wofi exactly. T3's notifications come through Zen, which
# hands web notifications to whichever daemon runs.
{ config, lib, pkgs, ... }:
let
  exec = cmd: "hl.dsp.exec_cmd(${lib.generators.toLua { } cmd})";
  client = "${config.services.swaync.package}/bin/swaync-client";
in {
  services.swaync = {
    enable = true;
    # TEMP(flake-update): swaync 0.12.6 wraps each popup in two opacity
    # nodes, for swipe-to-dismiss and for the fade-in, also when nothing
    # moves. GTK cannot see the window's background through them, so the
    # popups' backdrop-filter never reaches Hyprland and they are not
    # blurred (the panel is). Drop this once dismissableWidget.vala and
    # animatedListItem.vala skip the opacity at rest; until then the
    # replace fails the build when that code changes.
    package = pkgs.swaynotificationcenter.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace src/dismissableWidget/dismissableWidget.vala \
          --replace-fail 'snapshot.push_opacity (1 - swipe_progress.abs ());' \
            'if (swipe_progress == 0) { snapshot_child (child, snapshot); return; }
        snapshot.push_opacity (1 - swipe_progress.abs ());'
        substituteInPlace src/animatedList/animatedListItem.vala \
          --replace-fail 'if (animation_child_fade) {' \
            'if (animation_child_fade && animation_value < 1) {'
      '';
    });
    settings = {
      positionX = "right";
      positionY = "top";
      layer = "overlay";
      control-center-layer = "top";
      # Like the bar's margin, so the edges line up.
      control-center-margin-top = 10;
      control-center-margin-right = 10;
      control-center-margin-bottom = 10;
      control-center-width = 460;
      notification-window-width = 460;
      fit-to-screen = true;
      timeout = 8;
      timeout-low = 4;
      notification-2fa-action = true;
      hide-on-clear = true;
      text-empty = "󰂜  No notifications";
      widgets = [ "title" "dnd" "notifications" ];
      widget-config = {
        title = { text = "Notifications"; clear-all-button = true; button-text = "Clear"; };
        dnd.text = "Do not disturb";
      };
    };
    style = ''
      @import url("file://${config.xdg.stateHome}/theme/colors.css");

      * {
        font-family: "JetBrainsMono Nerd Font";
      }

      :root {
        --border-radius: 10px;
        --text-color: @on_surface;
        --noti-bg-hover: alpha(@primary, 0.18);
        --noti-bg-focus: alpha(@primary, 0.12);
        --noti-close-bg: alpha(@surface_container_high, 0.9);
        --noti-close-bg-hover: @primary_container;
        --font-size-body: 14px;
        --font-size-summary: 15px;
      }

      .notification-row .notification-background .notification,
      .control-center {
        backdrop-filter: blur(24px);
        background: alpha(@surface, 0.55);
        border: 1px solid alpha(@primary, 0.7);
        border-radius: 10px;
        box-shadow: none;
      }

      /* Inside the panel the cards sit on the panel's own background. */
      .control-center .notification-row .notification-background .notification {
        backdrop-filter: none;
        background: alpha(@surface_container, 0.6);
        border-color: @outline_variant;
      }

      .notification-row .notification-background .notification.critical {
        border-color: @error;
      }

      .notification-default-action { padding: 8px 10px; }

      /* Keyboard focus in the panel: the card's border, not a grey box. */
      .notification-row:focus, .notification-group:focus { background: transparent; }
      .control-center .notification-row:focus .notification-background .notification {
        border-color: @primary;
      }

      /* A collapsed group stacks its cards: solid, or the ones below show
         through the one on top. */
      .notification-group.collapsed .notification-row .notification {
        background-color: @surface_container;
      }

      .notification .summary { color: @on_surface; font-weight: bold; }
      .notification .body { color: @on_surface_variant; }
      .notification .time { color: @outline; }
      .notification-group-header, .notification-group-icon { color: @on_surface_variant; }

      .control-center { padding: 6px; }
      .control-center-list-placeholder { color: @outline; }
      .control-center-list-placeholder image { opacity: 0; }

      .widget-title > label { font-size: 1.2rem; color: @on_surface; }
      .widget-title > button {
        background: alpha(@surface_container_high, 0.8);
        color: @on_surface;
        border: 1px solid @outline_variant;
        box-shadow: none;
      }
      .widget-title > button:hover { background: alpha(@primary, 0.25); border-color: @primary; }

      .widget-dnd > label { color: @on_surface; }
      .widget-dnd > switch { background: @surface_container_high; }
      .widget-dnd > switch:checked { background: @primary; }
      .widget-dnd > switch slider { background: @on_surface; }
    '';
  };

  keymap.binds = [
    { mods = [ "mod" ]; key = "X"; raw.hyprland = exec "${client} -t -sw"; }
    { mods = [ "mod" "shift" ]; key = "X"; raw.hyprland = exec "${client} -C -sw"; }
  ];

  programs.waybar.settings.mainBar."custom/notification" = {
    # swaync prints the count also when it is 0.
    exec = "${client} -swb | ${pkgs.jq}/bin/jq --unbuffered -c 'if .text == \"0\" then .text = \"\" else .text = \" \" + .text end'";
    return-type = "json";
    format = "{icon}{text}";
    format-icons = {
      none = "󰂜";
      notification = "󰂚";
      inhibited-none = "󰂜";
      inhibited-notification = "󰂚";
      dnd-none = "󰂛";
      dnd-notification = "󰂛";
      dnd-inhibited-none = "󰂛";
      dnd-inhibited-notification = "󰂛";
    };
    tooltip = true;
    on-click = "${client} -t -sw";
    on-click-right = "${client} -d -sw";
  };
}
