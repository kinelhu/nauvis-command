-- Mission 3's wild (docs/reviews/2026-11-28-prototype-consult.md, Pact): the biter, a nest (the spawner's picture on a
-- building) and Grubstake's pacifier antenna (the base game's radar, still). Numbers in shared.STATS.
local shared = require("shared")
local u = require("prototypes.util")
local S = shared.STATS

-- The biter: the medium biter whole, its numbers ours, its armour infantry, its bite our bullet warhead.
local b = table.deepcopy(data.raw.unit["medium-biter"])
local s = S["ert-biter"]
b.name = "ert-biter"
b.localised_name = {"entity-name.ert-biter"}
b.flags = {"placeable-enemy", "placeable-player", "placeable-off-grid", "not-repairable"}
b.ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = false, do_separation = true}
b.absorptions_to_join_attack, b.healing_per_tick, b.loot, b.factoriopedia_simulation = nil, 0, nil, nil
b.alert_when_damaged = false
b.max_health = s.health
b.resistances = shared.resist(s.armour)
b.movement_speed = shared.per_tick(s.speed)
b.vision_distance, b.max_pursue_distance, b.min_pursue_time = s.vision, s.pursue, 60
b.radar_range = 0
b.attack_parameters.cooldown = math.floor(s.cooldown * 60 + 0.5)
b.attack_parameters.range = s.range
b.attack_parameters.ammo_type = {action = {type = "direct", action_delivery = {type = "instant",
  target_effects = {{type = "damage", damage = {amount = s.damage, type = "ert-" .. s.warhead}}}}}}
data:extend({b})

-- A nest: a building of the wild with the spawner's first frame.
local sp = data.raw["unit-spawner"]["biter-spawner"]
u.building("ert-nest", {icon = sp.icon, health = S["ert-nest"].health, map_color = {r = 0.7, g = 0.15, b = 0.1},
  collision = {{-2.2, -2.2}, {2.2, 2.2}}, selection = {{-2.5, -2.5}, {2.5, 2.5}},
  picture = {layers = u.frame0(sp.graphics_set.animations[1])}, corpse = "biter-spawner-corpse", explosion = "blood-explosion-huge"})

-- The pacifier antenna: Grubstake's; while one stands, the nests leave Grubstake be.
local r = data.raw.radar.radar
u.building("ert-antenna", {icon = r.icon, health = S["ert-antenna"].health, map_color = {r = 0.85, g = 0.55, b = 0.2},
  collision = {{-1.2, -1.2}, {1.2, 1.2}}, selection = {{-1.5, -1.5}, {1.5, 1.5}},
  picture = {layers = u.frame0(r.pictures)}})
