-- The crush's look and sound (scripts/crush.lua): red blood (the game's blood is a biter's purple: its particle sheet
-- turned red, mod/graphics/blood/blood-particle-red.png), thrown up in a burst; a stain left on the ground that fades
-- (scripts/make_blood.py); a crunch (scripts/sfx.sh, from the game's own sounds).
local shared = require("shared")

local p = table.deepcopy(data.raw["optimized-particle"]["blood-particle"])
p.name = "ert-blood-particle"
for _, k in ipairs({"pictures"}) do
  local sheet = p[k].sheet or p[k]
  sheet.filename = "__nauvis-command__/graphics/blood/blood-particle-red.png"
end
p.render_layer_when_on_ground = "ground-patch-higher2"
p.life_time = 240

local burst = table.deepcopy(data.raw.explosion["blood-explosion-big"])
burst.name = "ert-crush-blood"
burst.created_effect.action_delivery.target_effects = {
  -- (A spray that arcs out 2 to 3 tiles and lands, over a tight cloud at the body: at 0.09 out and 0.02 up it stayed
  -- one red ball under the tank's nose, the screenshots showed.)
  -- (Low and along the ground, a splash under a track: thrown up at 0.07 it read as an explosion, the author saw on
  -- film.)
  {type = "create-particle", repeat_count = 70, particle_name = "ert-blood-particle", initial_height = 0.15,
    speed_from_center = 0.12, speed_from_center_deviation = 0.07, initial_vertical_speed = 0.015,
    initial_vertical_speed_deviation = 0.01, offset_deviation = {{-0.4, -0.4}, {0.4, 0.4}}},
  {type = "create-particle", repeat_count = 40, particle_name = "ert-blood-particle", initial_height = 0.1,
    speed_from_center = 0.04, speed_from_center_deviation = 0.03, initial_vertical_speed = 0.01,
    initial_vertical_speed_deviation = 0.01, offset_deviation = {{-0.5, -0.5}, {0.5, 0.5}}},
  {type = "play-sound", sound = {variations = {
    {filename = "__nauvis-command__/sound/crush/crush-1.wav", volume = 0.8},
    {filename = "__nauvis-command__/sound/crush/crush-2.wav", volume = 0.8},
    {filename = "__nauvis-command__/sound/crush/crush-3.wav", volume = 0.8}},
    audible_distance_modifier = 0.8}},
}

local frames = {}
for i = 0, 3 do
  frames[#frames + 1] = {filename = "__nauvis-command__/graphics/blood/blood-stain.png", width = 128, height = 128, x = i * 128,
    direction_count = 1, scale = 0.8}
end
local stain = {
  type = "corpse", name = "ert-blood-stain", icon = "__base__/graphics/icons/remnants.png", hidden = true,
  flags = {"placeable-neutral", "not-on-map"}, selectable_in_game = false, selection_box = {{-0.5, -0.5}, {0.5, 0.5}},
  time_before_removed = shared.CRUSH.stain_seconds * 60, expires = true, final_render_layer = "ground-patch-higher2",
  remove_on_tile_placement = false, animation = frames,
}

-- The tracks' smear: the stain small, fading sooner.
local smear = table.deepcopy(stain)
smear.name = "ert-blood-smear"
smear.time_before_removed = math.floor(shared.CRUSH.stain_seconds * 60 * 0.6)
smear.animation = {}
for i = 0, 3 do
  smear.animation[#smear.animation + 1] = {filename = "__nauvis-command__/graphics/blood/blood-stain.png", width = 128, height = 128, x = i * 128,
    direction_count = 1, scale = 0.25, tint = {r = 0.8, g = 0.8, b = 0.8, a = 0.75}}
end

data:extend({p, burst, stain, smear})
