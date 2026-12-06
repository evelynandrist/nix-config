# The matugen template for the T3 window's userContent.css (theme.nix),
# written out per mode because each needs matugen's colours for that mode.
#
# T3 derives all of these from its theme as --app-theme-* variables on the
# root; !important in userContent wins over that. This is the T3 Chat
# theme's idea, with the wallpaper's colours: tinted background and text,
# a tinted sidebar, user messages in the accent's container colour. The
# window has no background of its own, so the partly transparent ones show
# the wallpaper, blurred by Hyprland. The page and sidebar are nearly
# solid: dark text on a light, calm surface reads best, and a light tint
# that lets more through looks like a grey haze over the wallpaper.
{ lib }:
let
  c = mode: role: "{{colors.${role}.${mode}.hex}}";
  # The share of the colour; the rest is the blurred wallpaper.
  see = mode: percent: role:
    "color-mix(in srgb, ${c mode role} ${toString percent}%, transparent)";
  mix = mode: percent: a: b:
    "color-mix(in srgb, ${c mode a} ${toString percent}%, ${c mode b})";

  vars = mode: let c' = c mode; see' = see mode; mix' = mix mode; in {
    # Only the page itself (html, through chrome) is tinted; what lies on
    # it is transparent, or the layers would add up to nearly solid.
    canvas = "transparent";
    chrome = see' 92 "surface";
    toolbar = "transparent";
    toolbar-foreground = c' "on_surface";
    toolbar-border = see' 60 "outline_variant";
    toolbar-control = see' 60 "surface_container_high";
    toolbar-control-foreground = c' "on_surface";
    toolbar-control-hover = c' "surface_container_highest";

    text = c' "on_primary_container";
    muted = see' 70 "surface_container_high";
    muted-foreground = c' "on_surface_variant";
    secondary = c' "secondary_container";
    secondary-foreground = c' "on_secondary_container";
    secondary-label = c' "on_surface_variant";
    placeholder = c' "outline";
    icon-muted = c' "outline";
    border = see' 70 "outline_variant";
    input = see' 70 "outline_variant";
    focus = c' "primary";

    surface = see' 85 "surface_container_lowest";
    surface-raised = see' 90 "surface_container_low";
    surface-overlay = c' "surface_container";

    accent = c' "primary";
    accent-surface = see' 85 "primary_container";
    accent-surface-foreground = c' "on_primary_container";
    message-surface = see' 85 "primary_container";
    message-foreground = c' "on_primary_container";
    message-action = c' "primary";
    message-action-foreground = c' "on_primary";
    message-action-hover = mix' 85 "primary" "on_primary";

    sidebar = "color-mix(in srgb, ${mix' 50 "primary_container" "surface"} 85%, transparent)";
    sidebar-foreground = c' "on_primary_container";
    sidebar-muted-foreground = c' "on_surface_variant";
    sidebar-border = see' 50 "outline_variant";
    sidebar-control-surface = see' 70 "surface_container_lowest";
    sidebar-row-hover = see' 50 "primary_container";
    sidebar-row-active = see' 80 "primary_container";
    sidebar-row-selected = see' 80 "primary_container";

    code-background = see' 85 "surface_container";
    code-foreground = c' "on_surface";
    error = c' "error";
    error-foreground = c' "on_error";
    error-surface = c' "error_container";
    warning = c' "yellow";
    warning-foreground = c' "on_yellow";
    warning-surface = c' "yellow_container";
    update = c' "tertiary";
    update-foreground = c' "on_tertiary";
    search-match-background = c' "tertiary_container";
    search-match-foreground = c' "on_tertiary_container";
    search-match-active-background = c' "tertiary";
    search-match-active-foreground = c' "on_tertiary";
    terminal-background = see' 85 "surface_container_low";
    terminal-foreground = c' "on_surface";
    terminal-cursor = c' "primary";
    terminal-selection-background = c' "primary_container";
  };

  block = selector: mode: ''
    ${selector} {
      --primary: ${c mode "primary"} !important;
      --primary-foreground: ${c mode "on_primary"} !important;
      --ring: ${c mode "primary"} !important;
    ${lib.concatStrings (lib.mapAttrsToList
      (name: value: "    --app-theme-${name}: ${value} !important;\n") (vars mode))}  }
  '';
in ''
  @-moz-document domain("t3.internal.qwt.ch") {
  /* html and body both paint chrome; once is enough. */
  body { background-color: transparent !important; }
  ${block ":root:not(.dark)" "light"}
  ${block ":root.dark" "dark"}
  }
''
