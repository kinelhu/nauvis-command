-- Favours (scripts/favours.lua; shared.FAVOURS): each one's icon as a sprite, the barrage's shell, the stickers that
-- speed, slow and pin, the napalm's fire, the toxin's cloud.
local shared = require("shared")
local F = shared.FAVOURS

for key, path in pairs(F.icon) do
  data:extend({{type = "sprite", name = "ert-favour-" .. key, filename = path, size = 64, mipmap_count = 4, flags = {"gui-icon"}}})
end

-- The barrage's shell: the orbital shell's, its own damage.
do
  local B = F.barrage
  local sh = table.deepcopy(data.raw["artillery-projectile"]["ert-orbital-shell"])
  sh.name = "ert-barrage-shell"
  sh.action = {type = "direct", action_delivery = {type = "instant", target_effects = {
    {type = "create-entity", entity_name = "big-artillery-explosion"},
    {type = "create-entity", entity_name = "medium-scorchmark-tintable", check_buildability = true},
    {type = "nested-result", action = {type = "area", radius = B.radius, action_delivery = {type = "instant",
      target_effects = {{type = "damage", damage = {amount = B.damage, type = "ert-he"}}}}}}}}}
  data:extend({sh})
  -- The napalm's drums: the same fall, a burst and a fire where each lands.
  local d = table.deepcopy(sh)
  d.name = "ert-napalm-drum"
  d.action = {type = "direct", action_delivery = {type = "instant", target_effects = {
    {type = "create-entity", entity_name = "explosion"},
    -- (Its splash of fires laid by the script as it lands: a trigger's offsets are not read for create-fire.)
    {type = "create-entity", entity_name = "medium-explosion"}}}}
  data:extend({d})
end

-- Stickers (no picture; the script puts them on and the engine takes them off): the forced march's pace, the
-- moonshine's hangover, the cave-in's pin.
local function sticker(name, ticks, move, vehicle)
  data:extend({{type = "sticker", name = name, flags = {"not-on-map"}, hidden = true, duration_in_ticks = ticks,
    target_movement_modifier = move, vehicle_speed_modifier = vehicle or move}})
end
sticker("ert-march-sticker", F.march.last * 60, F.march.speed)
sticker("ert-hangover-sticker", F.moonshine.after * 60, F.moonshine.slow)
sticker("ert-stuck-sticker", F.cavein.stuck * 60, 0, 0)

-- The napalm's fire: vanilla's flame, our fire damage, no spread, burning its time.
do
  local f = table.deepcopy(data.raw.fire["fire-flame"])
  f.name = "ert-napalm-fire"
  f.damage_per_tick = {amount = F.napalm.dps / 60, type = "ert-napalm"}
  f.maximum_spread_count, f.spread_delay, f.spread_delay_deviation = 0, 1000000, 0
  f.initial_lifetime, f.maximum_lifetime, f.lifetime_increase_by = F.napalm.last * 60, F.napalm.last * 60, 0
  f.emissions_per_second, f.on_fuel_added_action = nil, nil
  f.hidden = true
  data:extend({f})
end

-- A tree alight (scripts/treefire.lua): vanilla's fire on a tree, the napalm's damage, no spread, out after its time.
-- An ember a burning man drops: the napalm's fire, short and weak.
do
  local TF = shared.TREEFIRE
  local f = table.deepcopy(data.raw.fire["fire-flame-on-tree"])
  f.name = "ert-tree-fire"
  -- (Its tree's burning is the script's, scripts/treefire.lua; this hurts what stands in it.)
  f.damage_per_tick = {amount = TF.dps / 60, type = "ert-napalm"}
  f.maximum_spread_count, f.spread_delay, f.spread_delay_deviation = 0, 1000000, 0
  f.initial_lifetime, f.maximum_lifetime, f.lifetime_increase_by = TF.last * 60, TF.last * 60, 0
  f.emissions_per_second, f.on_fuel_added_action, f.on_damage_tick_effect = nil, nil, nil
  f.hidden = true
  local m = table.deepcopy(data.raw.fire["ert-napalm-fire"])
  m.name = "ert-ember-fire"
  m.damage_per_tick = {amount = TF.ember.dps / 60, type = "ert-napalm"}
  m.initial_lifetime, m.maximum_lifetime = TF.ember.last * 60, TF.ember.last * 60
  data:extend({f, m})
end

-- The toxin's cloud: the poison capsule's drifting cloud, sickly green, as long as the favour lasts (the script hurts).
do
  local c = table.deepcopy(data.raw["smoke-with-trigger"]["poison-cloud-visual-dummy"])
  c.name = "ert-toxin-cloud"
  c.duration = F.toxin.last * 60
  c.fade_away_duration = 2 * 60
  c.color = {0.35, 0.55, 0.08, 0.5}
  data:extend({c})
end

-- The smoke screen's and the dust storm's clouds: the same drifting cloud, grey and ochre.
do
  for _, k in ipairs({{"ert-smoke-cloud", F.smoke.last, {0.55, 0.55, 0.55, 0.75}}, {"ert-dust-cloud", 4, {0.62, 0.48, 0.28, 0.7}}}) do
    local c = table.deepcopy(data.raw["smoke-with-trigger"]["poison-cloud-visual-dummy"])
    c.name = k[1]
    c.duration = k[2] * 60
    c.fade_away_duration = math.min(2, k[2] / 2) * 60
    c.color = k[3]
    c.render_layer = "higher-object-under"
    data:extend({c})
  end
end

-- The mine line's mines: vanilla's land mine, its blast ours (HE to the other sides), no stun.
do
  local m = table.deepcopy(data.raw["land-mine"]["land-mine"])
  m.name = "ert-mine"
  m.minable, m.placeable_by = nil, nil
  m.hidden = true
  m.action = {type = "direct", action_delivery = {type = "instant", source_effects = {
    {type = "nested-result", affects_target = true, action = {type = "area", radius = F.mines.radius, force = "enemy",
      action_delivery = {type = "instant", target_effects = {{type = "damage", damage = {amount = F.mines.damage, type = "ert-he"}}}}}},
    {type = "create-entity", entity_name = "explosion"},
    {type = "damage", damage = {amount = 1000, type = "explosion"}}}}}
  data:extend({m})
end

-- The gun run's roar: the tank's machine gun, a burst.
-- (tools/brrt.sh's: the cannon's buzz, the jet's roar behind it.)
data:extend({{type = "sound", name = "ert-gunrun-brrt", filename = "__nauvis-command__/sound/favours/gunrun-brrt.ogg", volume = 1,
  category = "weapon", audible_distance_modifier = 3}})
data:extend({{type = "sound", name = "ert-jet-pass", filename = "__nauvis-command__/sound/favours/jet-pass.ogg", volume = 0.9,
  category = "environment", audible_distance_modifier = 3}})

-- The aim's stand-ins (favours_ui.lua): an item whose ghost the player holds while a favour is armed, its entity's
-- picture what the favour reaches (a circle, or a line favour's strip in each eighth of a turn), drawn by the engine
-- under the cursor as any building's preview is. Placed anywhere (no collision); the script takes the ghost up at once
-- and calls the favour there. (Its picture, not a radius_visualisation_specification: the author saw no circle round a
-- held ghost, and the mines' strip stretched in some turns.)
do
  local function stand_in(name, sprite, distance, icon)
    data:extend({
      {type = "simple-entity-with-owner", name = name, icon = icon, flags = {"placeable-neutral", "player-creation", "not-on-map"},
        hidden = true, collision_box = {{-0.2, -0.2}, {0.2, 0.2}}, selection_box = {{-0.2, -0.2}, {0.2, 0.2}},
        collision_mask = {layers = {}}, picture = {filename = sprite, size = 512, scale = distance * 2 * 32 / 512}},
      {type = "item", name = name, icon = icon, hidden = true, stack_size = 1, place_result = name,
        flags = {"only-in-cursor", "not-stackable", "spawnable"}, subgroup = "other"}})
  end
  local DIR = "__nauvis-command__/graphics/favours/aim/"
  for key, a in pairs(F.aim) do stand_in("ert-aim-" .. key, DIR .. "circle-" .. a[1] .. ".png", a[2], F.icon[key]) end
  for key, length in pairs(F.aim_line) do
    for n = 0, 7 do stand_in("ert-aim-" .. key .. "-" .. n, DIR .. "line-" .. key .. "-" .. n .. ".png", (length * 1.3 + 4) / 2, F.icon[key]) end
  end
end

-- The signal smokes (shared.FAVOURS.signal): a small thick column of the cloud's puffs, its tone, its seconds.
do
  -- (Bright and big: the author, 2026-12-04.)
  local TONES = {red = {1, 0.22, 0.12, 0.95}, blue = {0.35, 0.6, 1, 0.9}, ochre = {1, 0.75, 0.35, 0.95}, green = {0.35, 1, 0.35, 0.9}}
  for tone, c in pairs(TONES) do
    local sm = table.deepcopy(data.raw["smoke-with-trigger"]["poison-cloud-visual-dummy"])
    sm.name = "ert-signal-" .. tone
    -- (One puff of a column, favours.lua's plumes: small, short-lived, many.)
    sm.duration = 80
    sm.fade_away_duration = 40
    sm.spread_duration = 10
    sm.particle_count = 4
    sm.particle_spread = {0.5, 0.35}
    sm.particle_scale_factor = {1.1, 0.9}
    sm.color = c
    sm.render_layer = "higher-object-under"
    data:extend({sm})
  end
end

-- The planes' shadows (tools/plane_kit.py): one picture each, nose north, turned and scaled by the script.
-- (Its kinds the tables among shared.FAVOURS.plane: "dark" and "fade" are numbers, and a "plane-fade.png" was asked for.)
for kind, v in pairs(F.plane) do
  if type(v) == "table" then
    data:extend({{type = "sprite", name = "ert-plane-" .. kind, filename = "__nauvis-command__/graphics/favours/plane-" .. kind .. ".png", size = 512}})
  end
end

-- The parachutes (Fable's, tools/blender/inf_chute.py, chute_remote.sh): a man's and a crate's sway, looping, and the
-- canopy's collapse, playing once; each layer an animation of its own (body, team, shadow), drawn by the script
-- (favours.lua's chutes). Their sheets' numbers read from their sheet.json, typed here: the data stage reads no files.
do
  local DIR = "__nauvis-command__/graphics/favours/parachute/"
  local SHEETS = {man = {473, 402, 12, {2.2265625, -2.1328125}, {"body", "team", "shadow"}},
    crate = {473, 402, 12, {2.2265625, -2.1328125}, {"body", "team", "shadow"}},
    collapse = {401, 402, 8, {2.0859375, -1.9765625}, {"body", "shadow"}}}
  for kind, sh in pairs(SHEETS) do
    for _, layer in ipairs(sh[5]) do
      data:extend({{type = "animation", name = "ert-chute-" .. kind .. "-" .. layer, filename = DIR .. kind .. "/" .. layer .. ".png",
        width = sh[1], height = sh[2], frame_count = sh[3], line_length = 8, shift = sh[4], scale = 0.5,
        animation_speed = kind == "collapse" and F.chute.collapse_speed or F.chute.sway_speed}})
    end
  end
  -- (Its last frame held while it fades: frame 7, the sheet's eighth.)
  data:extend({{type = "sprite", name = "ert-chute-collapsed", filename = DIR .. "collapse/body.png", width = 401, height = 402,
    x = 7 * 401, y = 0, shift = SHEETS.collapse[4], scale = 0.5}})
end
