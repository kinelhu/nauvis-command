-- The eye (the units are prototypes/roster.lua's).
local shared = require("shared")
-- The eye: the player's force's, at the origin, keeping every engine chunk of the map live (radar_range in chunks), so
-- the engine never draws its own fog under ours (DESIGN.md, Fog of war). Unseen, intangible, indestructible.
local EMPTY = {filename = "__core__/graphics/empty.png", size = 1, direction_count = 1}
local eye = table.deepcopy(data.raw.unit["small-biter"])
eye.name = "ert-eye"
eye.hidden = true
eye.radar_range = shared.FOG.eye
eye.run_animation = EMPTY
eye.attack_parameters = {type = "projectile", ammo_category = "melee", range = 0.5, cooldown = 1000000, animation = EMPTY,
  ammo_type = {action = {type = "direct", action_delivery = {type = "instant"}}}}
eye.selection_box = nil
eye.selectable_in_game = false
eye.collision_box = {{0, 0}, {0, 0}}
eye.collision_mask = {layers = {}}
eye.flags = {"not-on-map", "not-selectable-in-game", "placeable-off-grid", "not-repairable"}
eye.dying_explosion, eye.corpse, eye.damaged_trigger_effect, eye.loot = nil, nil, nil, nil
eye.working_sound, eye.dying_sound, eye.walking_sound = nil, nil, nil
eye.movement_speed = 0
eye.vision_distance = 0
eye.ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = false, do_separation = false}
data:extend({eye})
