-- The ore (the author, 2026-12-02): Red Alert's way, gold ore and gems. Our own resources on vanilla iron ore's
-- pictures (light, so a tint reads true), tinted: ert-ore gold; ert-gem-ruby, -sapphire and -emerald, a rich field's,
-- mixed tile by tile (shared.ORE_VALUE: a gem's load pays double). No autoplace (the maps lay them: ore.lua). Their
-- pictures' stage thresholds a quarter of vanilla's (our fields hold about 1,000 to 4,000 a tile; vanilla's dense
-- stages want several thousand to fifteen thousand).
local shared = require("shared")
local base = data.raw.resource["iron-ore"]
local function tinted(t, tint)
  if type(t) ~= "table" then return end
  if t.filename or t.filenames then t.tint = tint end
  for _, v in pairs(t) do if type(v) == "table" then tinted(v, tint) end end
end
local function stages(r)
  if r.stage_counts then for i, v in ipairs(r.stage_counts) do r.stage_counts[i] = math.max(1, math.floor(v / 4)) end end
end
for name, k in pairs(shared.ORE_LOOK) do
  -- (The gold on copper ore's pictures: on iron's blue-grey a yellow tint read olive, the shot.)
  local r = table.deepcopy(base)
  r.name = name
  r.autoplace = nil
  r.localised_name = {"ert." .. name}
  r.map_color = k.map
  r.mining_visualisation_tint = k.tint
  -- (The gold its own sheet, iron's recoloured by its lightness: tools/ore_kit.py.)
  if k.sheet then r.stages.sheet.filename = k.sheet else tinted(r.stages, k.tint) end
  -- (A gem's sparkle: vanilla uranium's glow over it, in its colour.)
  if k.glow and data.raw.resource["uranium-ore"] and data.raw.resource["uranium-ore"].stages_effect then
    r.stages_effect = table.deepcopy(data.raw.resource["uranium-ore"].stages_effect)
    tinted(r.stages_effect, k.glow)
    r.effect_animation_period = 5
    r.effect_animation_period_deviation = 1
    r.effect_darkness_multiplier = 3.6
    r.min_effect_alpha = 0.2
    r.max_effect_alpha = 0.3
  end
  stages(r)
  data:extend({r})
end
stages(base)
