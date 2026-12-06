-- hyprland.lua runs this at every (re)load; theme-switch also runs it with
-- `hyprctl eval` so the borders change without a reload.
hl.config({
  general = {
    col = {
      active_border = { colors = { "rgba({{colors.primary.default.hex_stripped}}ff)", "rgba({{colors.tertiary.default.hex_stripped}}ff)" }, angle = 45 },
      inactive_border = "rgba({{colors.outline_variant.default.hex_stripped}}aa)",
    },
  },
  group = {
    col = {
      border_active = { colors = { "rgba({{colors.secondary.default.hex_stripped}}ee)", "rgba({{colors.tertiary.default.hex_stripped}}ee)" }, angle = 45 },
      border_inactive = "rgba({{colors.outline_variant.default.hex_stripped}}aa)",
      border_locked_active = { colors = { "rgba({{colors.secondary.default.hex_stripped}}ee)", "rgba({{colors.tertiary.default.hex_stripped}}ee)" }, angle = 45 },
      border_locked_inactive = "rgba({{colors.outline_variant.default.hex_stripped}}aa)",
    },
  },
})
-- Maximised windows (mod+F) look like a lone tiled window otherwise. Added
-- again on every switch; the rule added last wins.
hl.window_rule({ name = "theme-maximised", match = { fullscreen_state_internal = 1 }, border_color = "rgb({{colors.on_surface.default.hex_stripped}})" })
