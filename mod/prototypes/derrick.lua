-- The derrick: a neutral structure on the map that an engineer captures (scripts/derricks.lua). The pumpjack's base on
-- a simple entity whose force the script sets; its horsehead an animation the script draws over it, still while
-- neutral, pumping once held (the author, 2026-11-27). (The pumpjack's graphics_set.animation is its horsehead; its
-- base is a working visualisation, north_animation.)
local function frame0(a, out)
  if type(a) ~= "table" then return out end
  if a.layers then for _, l in ipairs(a.layers) do frame0(l, out) end return out end
  if a.north then return frame0(a.north, out) end
  if a.filename then
    out[#out + 1] = {filename = a.filename, width = a.width or a.size, height = a.height or a.size, x = 0, y = 0,
      shift = a.shift, scale = a.scale, draw_as_shadow = a.draw_as_shadow}
  end
  return out
end
local pj = data.raw["mining-drill"].pumpjack
local layers = {}
for _, v in ipairs(pj.graphics_set.working_visualisations or {}) do frame0(v.north_animation, layers) end
local head = table.deepcopy(pj.graphics_set.animation.north or pj.graphics_set.animation)
data:extend({{type = "animation", name = "ert-derrick-horsehead", layers = head.layers}})

data:extend({{
  type = "simple-entity-with-force", name = "ert-derrick", icon = pj.icon,
  flags = {"placeable-neutral", "not-rotatable", "not-repairable"},
  max_health = 400, corpse = "pumpjack-remnants", dying_explosion = "pumpjack-explosion",
  collision_box = pj.collision_box, selection_box = pj.selection_box,
  drawing_box_vertical_extension = 1,
  damaged_trigger_effect = table.deepcopy(pj.damaged_trigger_effect),
  render_layer = "object",
  picture = {layers = layers},
  map_color = {r = 0.9, g = 0.8, b = 0.3},
  -- (Not a military target: a simple entity with a force is one by default, and units on their way past took a derrick
  -- for a priority target, the author saw, 2026-11-27. It is shot when ordered: a right-click.)
  is_military_target = false,
}})

-- The other capturable sites (Phase B, B4; the maps consult's "tech buildings"): an engineer takes each as a derrick
-- (scripts/derricks.lua, its kind in shared.CAPTURABLE). The oil works (vanilla's refinery, still): pays three
-- derricks' worth. The observation post (Landing Party's Serenity tower, its first frame): its holder sees far round it.
-- The repair yard (Landing Party's Grubstake workshop): its holder's vehicles near it mend.
local function site(name, picture, box, hp, colour)
  data:extend({{
    type = "simple-entity-with-force", name = name, icon = pj.icon,
    flags = {"placeable-neutral", "not-rotatable", "not-repairable"},
    max_health = hp, corpse = require("prototypes.util").rubble(box * 2, box * 2), dying_explosion = "big-explosion",
    collision_box = {{-box, -box}, {box, box}}, selection_box = {{-box, -box}, {box, box}},
    render_layer = "object", picture = picture, map_color = colour, is_military_target = false,
  }})
end
local rf = data.raw["assembling-machine"]["oil-refinery"]
local rlayers = {}
frame0(rf.graphics_set and (rf.graphics_set.animation and (rf.graphics_set.animation.north or rf.graphics_set.animation)), rlayers)
site("ert-oil-works", {layers = rlayers}, 2.4, 800, {r = 0.9, g = 0.6, b = 0.2})
local LPG = "__landing-party-graphics__/graphics/"
site("ert-outpost", {layers = {
  {filename = LPG .. "serenity/tower/shadow.png", width = 387, height = 369, x = 0, y = 0, scale = 0.5, shift = {1.3671875, -1.015625}, draw_as_shadow = true},
  {filename = LPG .. "serenity/tower/body.png", width = 387, height = 369, x = 0, y = 0, scale = 0.5, shift = {1.3671875, -1.015625}},
}}, 1.4, 500, {r = 0.6, g = 0.8, b = 0.9})
site("ert-repair-yard", {layers = {
  {filename = LPG .. "grubstake/workshop/shadow.png", width = 359, height = 413, scale = 0.5, shift = {0.4375, -0.625}, draw_as_shadow = true},
  {filename = LPG .. "grubstake/workshop/body.png", width = 359, height = 413, scale = 0.5, shift = {0.4375, -0.625}},
}}, 2.4, 700, {r = 0.7, g = 0.7, b = 0.5})
