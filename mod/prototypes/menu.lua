-- The menus' pictures, type and styles (the menu pass, 2026-12-04; scripts/setup.lua, scripts/ending.lua,
-- scripts/screens.lua). The pictures are tools/menu_art.py's (the plate, the swatch, the banners) and the map stills cut
-- from the map tour (tools/menu_art.py --stills).
local shared = require("shared")
local G = "__nauvis-command__/graphics/menu/"
local styles = data.raw["gui-style"].default

data:extend({
  {type = "font", name = "ert-banner", from = "default-bold", size = 52, border = true, border_color = {0, 0, 0}},
  {type = "font", name = "ert-screen-title", from = "default-bold", size = 30, border = true, border_color = {0, 0, 0}},
  {type = "font", name = "ert-screen-heading", from = "default-bold", size = 18},
})

-- A swatch a team colour: the white square tinted by shared.TEAM's colour (the setup's colour buttons, rich text).
for name, c in pairs(shared.TEAM.colours) do
  data:extend({{type = "sprite", name = "ert-swatch-" .. name, filename = G .. "swatch.png", size = 32, tint = {c.r, c.g, c.b, 1},
    flags = {"gui"}}})
end
-- Each map kind's still, where it has been cut (graphics/menu/stills.lua lists them).
local ok, STILLS = pcall(require, "graphics.menu.stills")
if not ok or type(STILLS) ~= "table" then STILLS = {} end
for _, kind in ipairs(STILLS) do
  data:extend({{type = "sprite", name = "ert-map-" .. kind, filename = G .. "map-" .. kind .. ".png", size = 192, flags = {"gui"}}})
end

-- The full screens' ground: a dark plate, opaque for the setup and the score page, dimmed over the frozen battlefield
-- for the end's banner.
styles.ert_plate = {type = "frame_style", padding = 0,
  graphical_set = {base = {center = {filename = G .. "plate.png", size = 16}, opacity = 1}}}
styles.ert_plate_dim = {type = "frame_style", padding = 0,
  graphical_set = {base = {center = {filename = G .. "plate.png", size = 16}, opacity = 0.6}}}
-- The banner, a faction's frame (the words over it are a label).
for _, f in ipairs(shared.SKIRMISH.factions) do
  styles["ert_banner_" .. f] = {type = "frame_style", width = 1100, height = 170, padding = 0,
    graphical_set = {base = {center = {filename = G .. "banner-" .. f .. ".png", size = {1100, 170}}}}}
end
styles.ert_banner_label = {type = "label_style", font = "ert-banner", single_line = true, width = 1100, height = 170,
  horizontal_align = "center", vertical_align = "center"}
styles.ert_screen_title = {type = "label_style", font = "ert-screen-title", single_line = true, font_color = {1, 0.9, 0.62}}
styles.ert_screen_heading = {type = "label_style", font = "ert-screen-heading", single_line = true, font_color = {0.95, 0.95, 0.95}}
-- The big green button: Start, Begin, Continue, a loss's Restart.
styles.ert_start_button = {type = "button_style", parent = "confirm_button", minimal_width = 200, height = 44, font = "ert-screen-heading"}
-- A colour swatch: a small slot, toggled when chosen.
styles.ert_swatch = {type = "button_style", parent = "slot_button", size = 34, padding = 2}
-- A map kind's still: a large slot, toggled when chosen.
styles.ert_map_still = {type = "button_style", parent = "slot_button", size = 96, padding = 2}
-- A score bar, coloured by its side.
styles.ert_score_bar = {type = "progressbar_style", width = 300, bar_width = 18}
data:extend({{type = "font", name = "ert-score", from = "default-semibold", size = 18}})
styles.ert_score_figure = {type = "label_style", font = "ert-score", single_line = true}
