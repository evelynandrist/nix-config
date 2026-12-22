# The matugen template for the T3 window's colours (theme.nix), written out
# per mode because each needs matugen's colours for that mode. The app loads
# the result itself (T3CODE_DESKTOP_USER_CSS in ../t3.nix) and again
# whenever it changes.
#
# T3 derives all of these from its theme as --app-theme-* variables on the
# root; !important in a user style sheet wins over that. This is the T3 Chat
# theme's idea, with the wallpaper's colours: tinted background and text,
# a tinted sidebar, user messages in the accent's container colour. The
# page and sidebar are opaque: dark text on a light, calm surface reads
# best, and a see-through light tint looked like a grey haze over the
# wallpaper, however Hyprland's blur was set.
{ lib }:
let
  c = mode: role: "{{colors.${role}.${mode}.hex}}";
  # The share of the colour; the rest is what lies below it.
  see = mode: percent: role:
    "color-mix(in srgb, ${c mode role} ${toString percent}%, transparent)";
  mix = mode: percent: a: b:
    "color-mix(in srgb, ${c mode a} ${toString percent}%, ${c mode b})";

  vars = mode: let c' = c mode; see' = see mode; mix' = mix mode; in {
    # canvas is the same colour as the page, not transparent: T3 also paints
    # windows over the chat with it, such as the settings.
    canvas = c' "surface";
    chrome = c' "surface";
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

    # Mixed with the page colour, not with what lies below: the same on the
    # page, solid in dialogs over the chat.
    surface = mix' 85 "surface_container_lowest" "surface";
    surface-raised = mix' 90 "surface_container_low" "surface";
    surface-overlay = c' "surface_container";

    accent = c' "primary";
    accent-surface = see' 85 "primary_container";
    accent-surface-foreground = c' "on_primary_container";
    message-surface = see' 85 "primary_container";
    message-foreground = c' "on_primary_container";
    message-action = c' "primary";
    message-action-foreground = c' "on_primary";
    message-action-hover = mix' 85 "primary" "on_primary";

    sidebar = mix' 50 "primary_container" "surface";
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
  /* html and body both paint chrome; once is enough. T3 writes html's own
     background as a fixed colour when it starts, so it would keep the last
     wallpaper's. */
  body { background-color: transparent !important; }
  html { background-color: var(--app-theme-chrome) !important; }
  ${block ":root:not(.dark)" "light"}
  ${block ":root.dark" "dark"}
''
