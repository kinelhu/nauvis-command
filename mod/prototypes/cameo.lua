-- The sidebar's cameos (shared.CAMEO; the UI consult, item 1): each unit's picture (Landing Party's icons), the clock
-- wipe's 16 frames (scripts/make_wipes.py), the state words' font, the cameo's button style.
local shared = require("shared")
local C = shared.CAMEO
-- (A cameo of its own, made from the mod's renders by scripts/make_cameos.py, before Landing Party's icon.)
local ok, LIST = pcall(require, "graphics.cameo.own")
if not ok or type(LIST) ~= "table" then LIST = {} end
local OWN = {}
-- (Each one a team colour too, ert-cameo-<name>-<colour>: the sidebar and the cards take their side's, shared.cameo.)
local function own(name, cols)
  OWN[name] = true
  data:extend({{type = "sprite", name = "ert-cameo-" .. name, filename = "__nauvis-command__/graphics/cameo/own/" .. name .. ".png",
    width = 160, height = 128, scale = 0.5, flags = {"gui"}}})
  for _, c in ipairs(cols or {}) do
    data:extend({{type = "sprite", name = "ert-cameo-" .. name .. "-" .. c, filename = "__nauvis-command__/graphics/cameo/own/" .. name .. "--" .. c .. ".png",
      width = 160, height = 128, scale = 0.5, flags = {"gui"}}})
  end
end
for name in pairs(LIST.units or {}) do own(name, LIST.colours) end
-- (The infantry's from their own figures.)
do
  local ok2, INF = pcall(require, "graphics.cameo.own_infantry")
  if ok2 and type(INF) == "table" and INF.units then
    for name in pairs(INF.units) do own(name, INF.colours) end
  end
end
for name, file in pairs(C.pictures) do
  if not OWN[name] then
    data:extend({{type = "sprite", name = "ert-cameo-" .. name,
      filename = "__landing-party-graphics__/graphics/icons/units/" .. file .. ".png", size = 64, flags = {"gui-icon"}}})
  end
end
for k = 0, 15 do
  data:extend({{type = "sprite", name = "ert-wipe-" .. k, filename = "__nauvis-command__/graphics/cameo/wipe-" .. k .. ".png",
    width = 160, height = 128, scale = 0.5, flags = {"gui"}}})
end
data:extend({{type = "font", name = "ert-cameo-state", from = "default-bold", size = 13, border = true, border_color = {0, 0, 0}}})
local styles = data.raw["gui-style"].default
styles.ert_cameo = {type = "button_style", parent = "slot_button", size = {C.width, C.height}, padding = 0}
-- (The plate's face is inset in the button: the wipe at the button's full size spilled past its right and foot, the
-- screenshots showed; 4 px in from each side.)
styles.ert_cameo_wipe = {type = "image_style", size = {C.width - 8, C.height - 8}, stretch_image_to_widget_size = true,
  left_margin = 4, top_margin = 4}
styles.ert_cameo_state = {type = "label_style", font = "ert-cameo-state", horizontal_align = "center", width = C.width,
  top_padding = C.height - 22}
styles.ert_cameo_price = {type = "label_style", font = "default-small", horizontal_align = "center", width = C.width,
  font_color = {1, 1, 1}}

-- The alert panel's tiers (scripts/eva.lua; the UI consult's 2.5): red 20 px bold, plain 16 px, each with a border so
-- it reads over the map.
data:extend({
  {type = "font", name = "ert-alert-red", from = "default-bold", size = 20, border = true, border_color = {0, 0, 0}},
  {type = "font", name = "ert-alert", from = "default-semibold", size = 16, border = true, border_color = {0, 0, 0}},
})
styles.ert_alert_red = {type = "label_style", font = "ert-alert-red", single_line = true}
styles.ert_alert = {type = "label_style", font = "ert-alert", single_line = true}

-- The radar's overlays (scripts/sidebar.lua): a never-seen cell, and the camera's box.
data:extend({
  {type = "sprite", name = "ert-radar-shroud", filename = "__nauvis-command__/graphics/radar/shroud.png", size = 8, flags = {"gui"}},
  {type = "sprite", name = "ert-radar-clear", filename = "__nauvis-command__/graphics/radar/clear.png", size = 8, flags = {"gui"}},
  {type = "sprite", name = "ert-radar-view", filename = "__nauvis-command__/graphics/radar/view.png", size = 64, flags = {"gui"}},
})
-- A held capturable site on the radar: its cell in its holder's map colour.
for faction, c in pairs(require("shared").MAP_COLOUR) do
  data:extend({{type = "sprite", name = "ert-radar-held-" .. faction, filename = "__core__/graphics/white-square.png", size = 10,
    tint = {c.r, c.g, c.b, 1}, flags = {"gui"}}})
end

-- The console (scripts/sidebar.lua, the UI consult's 2.3): the credits' figure, the power strip's fills.
data:extend({
  {type = "font", name = "ert-credits", from = "default-bold", size = 28, border = true, border_color = {0, 0, 0}},
  {type = "sprite", name = "ert-power-green", filename = "__nauvis-command__/graphics/radar/power-green.png", size = 4, flags = {"gui"}},
  {type = "sprite", name = "ert-power-amber", filename = "__nauvis-command__/graphics/radar/power-amber.png", size = 4, flags = {"gui"}},
  {type = "sprite", name = "ert-power-red", filename = "__nauvis-command__/graphics/radar/power-red.png", size = 4, flags = {"gui"}},
  {type = "sprite", name = "ert-power-dark", filename = "__nauvis-command__/graphics/radar/power-dark.png", size = 4, flags = {"gui"}},
})
styles.ert_credits = {type = "label_style", font = "ert-credits", single_line = true}

-- The upgrades' pictures (shared.UPGRADE_LINES and UNIQUES): the base game's technology icons.
do
  local seen = {}
  local function add(icon)
    if seen[icon] then return end
    seen[icon] = true
    data:extend({{type = "sprite", name = "ert-up-" .. icon, filename = "__base__/graphics/technology/" .. icon .. ".png", size = 256,
      flags = {"gui-icon"}}})
  end
  for _, l in pairs(shared.UPGRADE_LINES) do add(l.icon) end
  for _, f in pairs(shared.UPGRADE_UNIQUES) do for _, u in pairs(f) do add(u.icon) end end
end
