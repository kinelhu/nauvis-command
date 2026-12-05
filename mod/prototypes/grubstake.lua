-- Grubstake's slice (DESIGN.md, Milestone 1): the claim office, power shacks, the bunkhouse, the motor pool, the
-- refinery and the scrap cannon; the shotgun hand, the buggy, the slug buggy and the ore truck. Its art is Landing
-- Party's (landing-party-graphics), the refinery's the base game's oil refinery (Grubstake has none). Stats set by
-- Claude, 2026-11-27, after Landing Party's where it had them; balance is for later.
local shared = require("shared")
local u = require("prototypes.util")
local SHEETS_LP = require("__landing-party-graphics__.graphics.sheets")
local SHEETS = require("__landing-party-graphics__.graphics.sheets")

local BROWN = {r = 0.8, g = 0.62, b = 0.38}
local MAP = {r = 0.85, g = 0.55, b = 0.2}

-- A still or animated building from a Grubstake sheet: body, glow, shadow.
local function sheet_layers(key, scale)
  return {layers = {u.sheet(key, "body", nil, scale), u.sheet(key, "glow", {draw_as_glow = true, blend_mode = "additive"}, scale),
    u.sheet(key, "shadow", {draw_as_shadow = true}, scale)}}
end
local function gs_building(name, key, health, half, icon)
  return u.building(name, {icon = icon, health = health, map_color = MAP,
    collision = {{-half + 0.3, -half + 0.3}, {half - 0.3, half - 0.3}}, selection = {{-half, -half}, {half, half}},
    animations = sheet_layers(key)})
end

gs_building("ert-claim-office", "grubstake/depot", 2000, 2.5, "__base__/graphics/icons/iron-chest.png")
-- The tent camp (a prospector's wagon unpacked): its own render (tools/blender/gs_tent_camp.py), its wreck too.
gs_building("ert-tent-camp", "grubstake/depot", shared.STATS["ert-tent-camp"].health, 1.5, "__base__/graphics/icons/wooden-chest.png")
gs_building("ert-power-shack", "grubstake/generator", 300, 1.5, "__base__/graphics/icons/steam-engine.png")
gs_building("ert-bunkhouse", "grubstake/fabricator", 800, 1.5, "__base__/graphics/icons/assembling-machine-2.png")
-- The motor pool: Grubstake's workshop, whose body and shadow hold frame 0 alone (its 16 frames are its glow's: Landing
-- Party's corps.lua says so), so they repeat under the glow. (Loaded as 16 frames each, the game refused to start:
-- "sprite rectangle outside the actual sprite size", the author's window; headless runs load no sprites. Now
-- scripts/lint_sheets.py checks every sheet against its files.)
do
  local function one(file, extra)
    local l = u.sheet("grubstake/workshop", file, extra)
    l.frame_count, l.line_length, l.repeat_count = 1, 1, 16
    return l
  end
  u.building("ert-motor-pool", {icon = "__base__/graphics/icons/car.png", health = 1200, map_color = MAP,
    collision = {{-1.7, -1.7}, {1.7, 1.7}}, selection = {{-2, -2}, {2, 2}},
    animations = {layers = {one("body"), u.sheet("grubstake/workshop", "glow", {draw_as_glow = true, blend_mode = "additive"}),
      one("shadow", {draw_as_shadow = true})}}})
end
local ref = data.raw["assembling-machine"]["oil-refinery"]
u.building("ert-refinery", {icon = ref.icon, health = 1500, map_color = MAP,
  collision = {{-2.2, -2.2}, {2.2, 2.2}}, selection = {{-2.5, -2.5}, {2.5, 2.5}},
  picture = {layers = u.frame0(ref.graphics_set.animation)}})

-- The scrap cannon: a turret on Grubstake's own head and base, firing scrap that bursts round what it hits (splash
-- beats small arms and swarms). It needs power: under low power it goes dark (scripts/base.lua).
data:extend({{type = "ammo-category", name = "ert-scrap"}})
data:extend({{type = "ammo", name = "ert-scrap-shell", icon = "__base__/graphics/icons/firearm-magazine.png", hidden = true,
  stack_size = 200, magazine_size = 10, subgroup = "other",
  ammo_category = "ert-scrap",
  ammo_type = {action = {type = "direct", action_delivery = {type = "instant",
    source_effects = {type = "create-explosion", entity_name = "explosion-gunshot"},
    target_effects = {{type = "create-entity", entity_name = "explosion"},
      {type = "nested-result", action = {type = "area", radius = shared.STATS["ert-scrap-cannon"].splash, force = "not-same",
        trigger_target_mask = {"common"}, action_delivery = {type = "instant",
        target_effects = {{type = "damage", damage = {amount = shared.STATS["ert-scrap-cannon"].damage, type = "ert-he"}}}}}}}}}}}})
local sc = table.deepcopy(data.raw["ammo-turret"]["gun-turret"])
sc.name = "ert-scrap-cannon"
sc.minable, sc.next_upgrade, sc.fast_replaceable_group = nil, nil, nil
sc.alert_when_damaged = false
sc.flags = {"placeable-player", "placeable-enemy", "player-creation", "not-repairable"}
sc.max_health = 500
sc.attack_parameters.ammo_category = "ert-scrap"
sc.attack_parameters.ammo_categories = nil
sc.attack_parameters.range = shared.STATS["ert-scrap-cannon"].range
sc.attack_parameters.cooldown = math.floor(shared.STATS["ert-scrap-cannon"].cooldown * 60 + 0.5)
-- Its picture Landing Party's Grubstake mortar (a sandbag ring, a mortar in 64 directions: its housing and barrel each
-- rendered with the other a holdout, their shadow together; LP's kh_guns.py), the head of an ammo turret: the sandbag
-- gun nest it had worn went to the shotgun nest (the author, 2026-12-02: the defences looked least like the faction;
-- two of
-- Grubstake's in one picture).
do
  local G = SHEETS_LP["grubstake/mortar"]
  local dir = "__landing-party-graphics__/graphics/grubstake/mortar/"
  local function one(name, extra)
    local l = {filename = dir .. name .. ".png", width = G[name].width, height = G[name].height, shift = G[name].shift, scale = 0.5}
    for k, v in pairs(extra or {}) do l[k] = v end
    return l
  end
  local function turn(name, extra)
    return one(name, {direction_count = 64, line_length = 8, draw_as_shadow = extra and extra.draw_as_shadow or nil})
  end
  local h = {layers = {turn("housing"), turn("barrel"), turn("cannon_shadow", {draw_as_shadow = true})}}
  for _, k in ipairs({"folded_animation", "preparing_animation", "prepared_animation", "attacking_animation",
      "ending_attack_animation", "folding_animation"}) do
    sc[k] = table.deepcopy(h)
  end
  sc.graphics_set = {base_visualisation = {animation = {layers = {one("base"), one("base_shadow", {draw_as_shadow = true})}}}}
end
data:extend({sc, {type = "item", name = "ert-scrap-cannon", icon = sc.icon, hidden = true, stack_size = 1,
  place_result = "ert-scrap-cannon", flags = {"only-in-cursor"}, subgroup = "other"}})


-- The flak turret (the Engineer's; shared.STATS): Landing Party's head and base, on the gun turret's body, air only: it
-- aims at the fliers' trigger target alone, and its burst hits only fliers round its target.
do
  local s = shared.STATS["ert-flak-turret"]
  data:extend({{type = "ammo-category", name = "ert-flak-burst"},
    {type = "ammo", name = "ert-flak-burst", icon = "__base__/graphics/icons/firearm-magazine.png", hidden = true, stack_size = 200,
      magazine_size = 10, subgroup = "other", ammo_category = "ert-flak-burst",
      ammo_type = {action = {type = "direct", action_delivery = {type = "instant",
        source_effects = {type = "create-explosion", entity_name = "explosion-gunshot"},
        target_effects = {{type = "create-entity", entity_name = "explosion"},
          {type = "nested-result", action = {type = "area", radius = s.splash, force = "not-same", trigger_target_mask = {"ert-air-unit"},
            action_delivery = {type = "instant", target_effects = {{type = "damage", damage = {amount = s.damage, type = "ert-he"}}}}}}}}}}}})
  local ft = table.deepcopy(data.raw["ammo-turret"]["gun-turret"])
  ft.name = "ert-flak-turret"
  ft.icon, ft.icon_size = "__landing-party-graphics__/graphics/icons/lp-flak-turret.png", 64
  ft.minable, ft.next_upgrade, ft.fast_replaceable_group = nil, nil, nil
  ft.alert_when_damaged = false
  ft.flags = {"placeable-player", "placeable-enemy", "player-creation", "not-repairable"}
  ft.max_health = s.health
  ft.attack_target_mask = {"ert-air-unit"}
  ft.attack_parameters.ammo_category = "ert-flak-burst"
  ft.attack_parameters.ammo_categories = nil
  ft.attack_parameters.range = s.range
  ft.attack_parameters.cooldown = math.floor(s.cooldown * 60 + 0.5)
  local function head(file, extra)
    local l = u.sheet("player/flak-turret/head", file, extra)
    l.direction_count, l.frame_count = l.frame_count, nil
    return l
  end
  local h = {layers = {head("body"), head("glow", {draw_as_glow = true, blend_mode = "additive"}), head("shadow", {draw_as_shadow = true})}}
  for _, k in ipairs({"folded_animation", "preparing_animation", "prepared_animation", "attacking_animation",
      "ending_attack_animation", "folding_animation"}) do
    ft[k] = table.deepcopy(h)
  end
  local function base(file, extra) local l = u.sheet("player/flak-turret/base", file, extra); l.frame_count, l.line_length = nil, nil; return l end
  ft.graphics_set = {base_visualisation = {animation = {layers = {base("body"), base("glow", {draw_as_glow = true, blend_mode = "additive"}),
    base("shadow", {draw_as_shadow = true})}}}}
  data:extend({ft, {type = "item", name = "ert-flak-turret", icon = ft.icon, icon_size = 64, hidden = true, stack_size = 1,
    place_result = "ert-flak-turret", flags = {"only-in-cursor"}, subgroup = "other"}})
end

-- A vanilla prototype in Grubstake's colours: each of its pictures from Landing Party's recoloured copy where one exists.
local LPG = "__landing-party-graphics__/graphics/grubstake/"
local function reskin(t, from, to, files)
  if type(t) ~= "table" then return end
  for k, v in pairs(t) do
    if (k == "filename") and type(v) == "string" then
      local f = v:match("^" .. from:gsub("%-", "%%-") .. "(.+)$")
      if f and files[f] then t[k] = LPG .. to .. f end
    elseif type(v) == "table" then reskin(v, from, to, files) end
  end
end
local function set(list) local o = {}; for _, f in ipairs(list) do o[f] = true end; return o end

-- The shotgun nest: Landing Party's Grubstake gun nest, firing shot (shared.STATS: five pellets of 8, range 10).
do
  local st = shared.STATS["ert-shotgun-nest"]
  local pellet = table.deepcopy(data.raw.projectile["shotgun-pellet"])
  pellet.name = "ert-nest-pellet"
  pellet.force_condition = "not-same"
  -- (To its target only, over walls: the shotgun hand's pellet, prototypes/roster.lua.)
  pellet.hit_collision_mask = {layers = {}}
  pellet.action = {type = "direct", action_delivery = {type = "instant", target_effects = {{type = "damage", damage = {amount = st.damage, type = "ert-bullet"}}}}}
  data:extend({pellet, {type = "ammo-category", name = "ert-nest-shot"},
    {type = "ammo", name = "ert-nest-shells", icon = "__base__/graphics/icons/shotgun-shell.png", hidden = true, stack_size = 200,
      magazine_size = 10, subgroup = "other", ammo_category = "ert-nest-shot",
      ammo_type = {action = {type = "direct", repeat_count = st.pellets, action_delivery = {type = "projectile", projectile = pellet.name,
        starting_speed = 1, starting_speed_deviation = 0.1, direction_deviation = 0.2, range_deviation = 0.3, max_range = st.range + 2,
        source_effects = {type = "create-explosion", entity_name = "explosion-gunshot"}}}}}})
  local n = table.deepcopy(data.raw["ammo-turret"]["gun-turret"])
  n.name = "ert-shotgun-nest"
  n.minable, n.next_upgrade, n.fast_replaceable_group = nil, nil, nil
  n.alert_when_damaged = false
  n.flags = {"placeable-player", "placeable-enemy", "player-creation", "not-repairable"}
  n.max_health = st.health
  n.attack_parameters.ammo_category, n.attack_parameters.ammo_categories = "ert-nest-shot", nil
  n.attack_parameters.range = st.range
  n.attack_parameters.cooldown = math.floor(st.cooldown * 60 + 0.5)
  -- (Landing Party's Grubstake gun nest, sandbags round a gun on a pivot, its head in 64 directions: vanilla's gun
  -- turret recoloured had stood in, the least faction-looking thing in a base, the author, 2026-12-02.)
  local function head(file, extra)
    local l = u.sheet("grubstake/turret/head", file, extra)
    l.direction_count, l.frame_count = l.frame_count, nil
    return l
  end
  local h = {layers = {head("body"), head("glow", {draw_as_glow = true, blend_mode = "additive"}), head("shadow", {draw_as_shadow = true})}}
  for _, k in ipairs({"folded_animation", "preparing_animation", "prepared_animation", "attacking_animation",
      "ending_attack_animation", "folding_animation"}) do
    n[k] = table.deepcopy(h)
  end
  local function base(file, extra) local l = u.sheet("grubstake/turret/base", file, extra); l.frame_count, l.line_length = nil, nil; return l end
  n.graphics_set = {base_visualisation = {animation = {layers = {base("body"), base("glow", {draw_as_glow = true, blend_mode = "additive"}),
    base("shadow", {draw_as_shadow = true})}}}}
  data:extend({n, {type = "item", name = "ert-shotgun-nest", icon = n.icon, hidden = true, stack_size = 1,
    place_result = "ert-shotgun-nest", flags = {"only-in-cursor"}, subgroup = "other"}})
end

-- Fences: Grubstake's own (tools/blender/gs_fence.py: timber posts, corrugated sheets of scrap, a strand of wire; the
-- author, 2026-12-02, its defences looked least like the faction: the fence had been the stone wall recoloured), a
-- wall's joining pieces each its own render (mod/graphics/buildings/grubstake/fence/<piece>-<var>/), weaker
-- (shared.STATS).
do
  local w = table.deepcopy(data.raw.wall["stone-wall"])
  w.name = "ert-fence"
  w.minable, w.next_upgrade, w.fast_replaceable_group = nil, nil, nil
  w.alert_when_damaged = false
  w.max_health = shared.STATS["ert-fence"].health
  local FS = require("graphics.buildings.grubstake_fence")
  local function pic(key)
    local K = FS[key]
    local dir = "__nauvis-command__/graphics/buildings/grubstake/fence/" .. key .. "/"
    return {layers = {{filename = dir .. "body.png", width = K.width, height = K.height, shift = K.shift, scale = 0.5},
      {filename = dir .. "shadow.png", width = K.width, height = K.height, shift = K.shift, scale = 0.5, draw_as_shadow = true}}}
  end
  w.pictures = {
    single = {pic("single-0")},
    straight_vertical = {pic("straight_vertical-0"), pic("straight_vertical-1")},
    straight_horizontal = {pic("straight_horizontal-0"), pic("straight_horizontal-1")},
    corner_right_down = {pic("corner_right_down-0")},
    corner_left_down = {pic("corner_left_down-0")},
    t_up = {pic("t_up-0")},
    ending_right = {pic("ending_right-0")},
    ending_left = {pic("ending_left-0")},
  }
  w.wall_diode_green, w.wall_diode_red, w.wall_diode_green_light_top, w.wall_diode_green_light_right = nil, nil, nil, nil
  w.wall_diode_green_light_bottom, w.wall_diode_green_light_left = nil, nil
  w.wall_diode_red_light_top, w.wall_diode_red_light_right, w.wall_diode_red_light_bottom, w.wall_diode_red_light_left = nil, nil, nil, nil
  w.circuit_connector, w.circuit_wire_max_distance = nil, nil
  w.water_reflection = nil
  data:extend({w, {type = "item", name = "ert-fence", icon = w.icon, hidden = true, stack_size = 1,
    place_result = "ert-fence", flags = {"only-in-cursor"}, subgroup = "other"}})
end

-- The radar mast: Grubstake's radar; sight for its belief, and what its crawlers need.
gs_building("ert-radar-mast", "grubstake/radar", 500, 1.5, "__base__/graphics/icons/radar.png")
-- The scrapyard (its salvage): vanilla's big crash-site wreck, a heap of scrap on its lot.
do
  local w = data.raw.container["crash-site-spaceship-wreck-big-1"]
  u.building("ert-scrapyard", {icon = w.icon, health = shared.STATS["ert-scrapyard"].health, map_color = MAP,
    collision = {{-2, -1.5}, {2, 1.5}}, selection = {{-2.2, -1.8}, {2.2, 1.8}}, picture = table.deepcopy(w.picture)})
end
-- Its rocket battery (ert-gs-uplink, its top weapon): Space Age's rocket turret, folded, at 1.5 (a 5-tile pad; a
-- stand-in until a model of its own). (It was its uplink, Landing Party's Grubstake dish.)
do
  local rt = data.raw["ammo-turret"]["rocket-turret"]
  local layers = {}
  u.frame0(rt.graphics_set and rt.graphics_set.base_visualisation and rt.graphics_set.base_visualisation.animation, layers)
  u.frame0(rt.folded_animation, layers)
  for _, l in ipairs(layers) do
    l.scale = (l.scale or 1) * 1.5
    if l.shift then l.shift = {(l.shift[1] or l.shift.x or 0) * 1.5, (l.shift[2] or l.shift.y or 0) * 1.5} end
  end
  u.building("ert-gs-uplink", {icon = rt.icon, health = shared.STATS["ert-gs-uplink"].health, map_color = MAP,
    collision = {{-2.2, -2.2}, {2.2, 2.2}}, selection = {{-2.5, -2.5}, {2.5, 2.5}}, picture = {layers = layers}})
end
-- The drone shed (its air: the scrap and the bomb drone): Landing Party's Grubstake launchpad, scaled to a 5-tile pad.
u.building("ert-drone-shed", {icon = "__base__/graphics/icons/roboport.png", health = shared.STATS["ert-drone-shed"].health, map_color = MAP,
  collision = {{-2.2, -2.2}, {2.2, 2.2}}, selection = {{-2.5, -2.5}, {2.5, 2.5}}, animations = sheet_layers("grubstake/launchpad", 0.22)})
