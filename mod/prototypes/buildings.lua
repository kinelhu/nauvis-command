-- The Engineer's buildings, bare (step 5; the rest of the roster is step 6). Script-driven simple entities: production,
-- power and placement are the mod's (scripts/base.lua, scripts/production.lua), not Factorio's machines. Each has an
-- item that only places it, for the cursor ghost the sidebar hands the player (probe 2).
local shared = require("shared")
local u = require("prototypes.util")

local building = u.building

-- The command post: Landing Party's command relay, larger.
building("ert-command-post", {icon = "__base__/graphics/icons/radar.png", health = 2000,
  collision = {{-2.2, -2.2}, {2.2, 2.2}}, selection = {{-2.5, -2.5}, {2.5, 2.5}},
  animations = {layers = {u.sheet("player/command-relay", "body", nil, 0.75),
    u.sheet("player/command-relay", "glow", {draw_as_glow = true, blend_mode = "additive"}, 0.75),
    u.sheet("player/command-relay", "shadow", {draw_as_shadow = true}, 0.75)}}})

-- The forward post (a command truck deployed): its own render (tools/blender/eng_forward_post.py: the truck on its
-- jacks, an armoured block, a short mast, the team's colour on its roofs and banner), which util.building puts in place
-- of the stand-in below (Landing Party's command relay, which read as a radar station, no faction colour; the author).
building("ert-forward-post", {icon = "__base__/graphics/icons/radar.png", health = shared.STATS["ert-forward-post"].health,
  collision = {{-1.4, -1.4}, {1.4, 1.4}}, selection = {{-1.6, -1.6}, {1.6, 1.6}},
  animations = {layers = {u.sheet("player/command-relay", "body", nil, 0.5),
    u.sheet("player/command-relay", "glow", {draw_as_glow = true, blend_mode = "additive"}, 0.5),
    u.sheet("player/command-relay", "shadow", {draw_as_shadow = true}, 0.5)}}})

-- The generator: the steam engine lying east-west.
local se = data.raw.generator["steam-engine"]
building("ert-generator", {icon = se.icon, health = 500,
  collision = {{-2.35, -1.25}, {2.35, 1.25}}, selection = {{-2.5, -1.5}, {2.5, 1.5}},
  animations = table.deepcopy(se.pictures.east.animation)})

-- The barracks: Landing Party's own.
building("ert-barracks", {icon = "__base__/graphics/icons/assembling-machine-2.png", health = 1000,
  collision = {{-1.2, -1.2}, {1.2, 1.2}}, selection = {{-1.5, -1.5}, {1.5, 1.5}},
  animations = {layers = {u.sheet("player/barracks", "body"), u.sheet("player/barracks", "shadow", {draw_as_shadow = true})}}})

-- The workshop (the third tier: its upgrades): Landing Party's muster yard.
building("ert-workshop", {icon = "__base__/graphics/icons/assembling-machine-3.png", health = shared.STATS["ert-workshop"].health,
  collision = {{-1.7, -1.7}, {1.7, 1.7}}, selection = {{-2, -2}, {2, 2}},
  animations = {layers = {u.sheet("player/muster", "body"), u.sheet("player/muster", "glow", {draw_as_glow = true, blend_mode = "additive"}),
    u.sheet("player/muster", "shadow", {draw_as_shadow = true})}}})

-- The missile silo (ert-uplink, the Engineer's top weapon): the base game's rocket silo, its doors shut, at 0.55 (a
-- 5-tile pad; a stand-in until a model of its own). (It was the uplink, Landing Party's targeting array.)
do
  local rs = data.raw["rocket-silo"]["rocket-silo"]
  local layers = {}
  for _, sp in ipairs({rs.shadow_sprite, rs.base_day_sprite, rs.door_back_sprite, rs.base_front_sprite}) do u.frame0(sp, layers) end
  for _, l in ipairs(layers) do
    l.scale = (l.scale or 1) * 0.55
    if l.shift then l.shift = {(l.shift[1] or l.shift.x or 0) * 0.55, (l.shift[2] or l.shift.y or 0) * 0.55} end
  end
  building("ert-uplink", {icon = rs.icon, health = shared.STATS["ert-uplink"].health,
    collision = {{-2.2, -2.2}, {2.2, 2.2}}, selection = {{-2.5, -2.5}, {2.5, 2.5}}, picture = {layers = layers}})
end
-- The strike's shell: vanilla's artillery shell falling from above, our damage at its landing (shared.POWERS.strike).
do
  local P = shared.POWERS.strike
  local sh = table.deepcopy(data.raw["artillery-projectile"]["artillery-projectile"])
  sh.name = "ert-orbital-shell"
  sh.reveal_map, sh.chart_picture = false, nil
  sh.action = {type = "direct", action_delivery = {type = "instant", target_effects = {
    {type = "create-entity", entity_name = "big-artillery-explosion"},
    {type = "create-entity", entity_name = "medium-scorchmark-tintable", check_buildability = true},
    {type = "nested-result", action = {type = "area", radius = P.radius, action_delivery = {type = "instant",
      target_effects = {{type = "damage", damage = {amount = P.damage, type = "ert-he"}}}}}}}}}
  sh.final_action = nil
  data:extend({sh})
end

-- The top weapons' shells (shared.POWERS.nuke, .storm): the orbital shell's fall. The missile: the base game's nuke
-- explosion and its huge scorch. A storm rocket: a big explosion and the poison capsule's cloud where it lands.
do
  for _, k in ipairs({{"ert-nuke-shell", shared.POWERS.nuke, "nuke-explosion", "huge-scorchmark"},
      {"ert-storm-shell", shared.POWERS.storm, "big-explosion", "medium-scorchmark-tintable", "poison-cloud"}}) do
    local c = table.deepcopy(data.raw["artillery-projectile"]["ert-orbital-shell"])
    c.name = k[1]
    local fx = {{type = "create-entity", entity_name = k[3]}, {type = "create-entity", entity_name = k[4], check_buildability = true},
      {type = "nested-result", action = {type = "area", radius = k[2].radius, action_delivery = {type = "instant",
        target_effects = {{type = "damage", damage = {amount = k[2].damage, type = "ert-he"}}}}}}}
    if k[5] then fx[#fx + 1] = {type = "create-entity", entity_name = k[5], show_in_tooltip = true} end
    c.action = {type = "direct", action_delivery = {type = "instant", target_effects = fx}}
    data:extend({c})
  end
end

-- The mortar buggy's shell (shared.STATS["ert-mortar-buggy"]): vanilla's artillery shell, arcing; its HE over its splash.
do
  local M = shared.STATS["ert-mortar-buggy"]
  local sh = table.deepcopy(data.raw["artillery-projectile"]["artillery-projectile"])
  sh.name = "ert-mortar-shell"
  sh.reveal_map, sh.chart_picture = false, nil
  sh.action = {type = "direct", action_delivery = {type = "instant", target_effects = {
    {type = "create-entity", entity_name = "big-explosion"},
    {type = "create-entity", entity_name = "small-scorchmark-tintable", check_buildability = true},
    {type = "nested-result", action = {type = "area", radius = M.splash, force = "not-same", action_delivery = {type = "instant",
      target_effects = {{type = "damage", damage = {amount = M.damage, type = "ert-he"}}}}}}}}}
  sh.final_action = nil
  data:extend({sh})
  -- (Lobbed: the shell as a stream's one particle, falling in an arc, the shell's action where it lands. As an
  -- artillery projectile it flew flat and slow: the author, watching 8080. Its horizontal speed: its range in its
  -- flight's time, so at full range it is in the air st.flight s.)
  local function anim(spr)
    if not spr then return nil end
    if spr.layers then
      local l = {}
      for i, x in ipairs(spr.layers) do l[i] = anim(x) end
      return {layers = l}
    end
    local a = table.deepcopy(spr)
    a.frame_count, a.line_length = 1, 1
    -- (Larger than the artillery shell's: at a skirmish's zoom it was a thin dash.)
    a.scale = (a.scale or 1) * 1.6
    return a
  end
  local function lob(name, st, action)
    local ls = table.deepcopy(data.raw.stream["acid-stream-spitter-medium"])
    ls.name = name
    ls.particle = anim(sh.picture)
    ls.shadow = anim(sh.shadow)
    ls.spine_animation = nil
    ls.oriented_particle = true
    ls.particle_buffer_size = 4
    ls.particle_spawn_interval, ls.particle_spawn_timeout = 1, 1
    ls.particle_loop_frame_count, ls.particle_loop_exit_threshold = 1, 1
    ls.particle_start_alpha, ls.particle_end_alpha, ls.particle_fade_out_duration = 1, 1, 1
    ls.particle_alpha_per_part, ls.particle_scale_per_part = 1, 1
    ls.particle_horizontal_speed = st.range / (st.flight * 60)
    ls.particle_horizontal_speed_deviation = 0
    -- (Its top about 5 tiles up at full range, g T^2 / 8: at 0.0045, 7 tiles, it left the screen.)
    ls.particle_vertical_acceleration = 0.0035
    ls.working_sound, ls.smoke_sources, ls.progress_to_create_smoke = nil, nil, nil
    ls.initial_action = nil
    ls.action = table.deepcopy(action)
    ls.hidden = true
    data:extend({ls})
  end
  lob("ert-mortar-buggy-lob", M, sh.action)
  -- (Every other lobber's own shell, <name>-shell, its damage and splash: gunnery.lua fires it where there is one.)
  for name, st in pairs(shared.STATS) do
    if st.lob and name ~= "ert-mortar-buggy" then
      local c = table.deepcopy(sh)
      c.name = name .. "-shell"
      c.action.action_delivery.target_effects[1].entity_name = "big-artillery-explosion"
      c.action.action_delivery.target_effects[2].entity_name = "medium-scorchmark-tintable"
      c.action.action_delivery.target_effects[3].action.radius = st.splash
      c.action.action_delivery.target_effects[3].action.action_delivery.target_effects[1].damage.amount = st.damage
      data:extend({c})
      lob(name .. "-lob", st, c.action)
    end
  end
end

-- The roboport (the Engineer's unique: slow repair of every structure of its side within its reach): vanilla's own,
-- its base and its door shut.
local rp = data.raw.roboport.roboport
building("ert-roboport", {icon = rp.icon, health = shared.STATS["ert-roboport"].health,
  collision = {{-1.7, -1.7}, {1.7, 1.7}}, selection = {{-2, -2}, {2, 2}},
  picture = {layers = {table.deepcopy(rp.base), u.frame0(rp.door_animation_up)[1], u.frame0(rp.door_animation_down)[1]}}})

-- The ore smelter (the Engineer's refinery): the base game's electric furnace, its first frame.
local ef = data.raw.furnace["electric-furnace"]
building("ert-ore-smelter", {icon = ef.icon, health = shared.STATS["ert-ore-smelter"].health,
  collision = {{-1.4, -1.4}, {1.4, 1.4}}, selection = {{-1.5, -1.5}, {1.5, 1.5}},
  picture = {layers = u.frame0(ef.graphics_set.animation)}})

-- The vehicle bay: Space Age's foundry, its first frame (Landing Party has no factory of the player's).
local fd = data.raw["assembling-machine"].foundry
building("ert-vehicle-bay", {icon = fd.icon, health = 1500,
  collision = {{-2.2, -2.2}, {2.2, 2.2}}, selection = {{-2.5, -2.5}, {2.5, 2.5}},
  picture = {layers = u.frame0(fd.graphics_set.animation)}})

-- The gun turret: vanilla's, as a real turret; it needs no ammunition, so the script keeps it loaded (scripts/base.lua).
local gt = table.deepcopy(data.raw["ammo-turret"]["gun-turret"])
gt.name = "ert-gun-turret"
gt.minable = nil
gt.next_upgrade = nil
gt.fast_replaceable_group = nil
gt.alert_when_damaged = false
gt.flags = {"placeable-player", "placeable-enemy", "player-creation", "not-repairable"}
data:extend({gt, {type = "item", name = "ert-gun-turret", icon = gt.icon, hidden = true, stack_size = 1,
  place_result = "ert-gun-turret", flags = {"only-in-cursor"}, subgroup = "other"}})

-- Walls: vanilla's stone wall.
local w = table.deepcopy(data.raw.wall["stone-wall"])
w.name = "ert-wall"
w.minable = nil
w.next_upgrade = nil
w.fast_replaceable_group = nil
w.alert_when_damaged = false
data:extend({w, {type = "item", name = "ert-wall", icon = w.icon, hidden = true, stack_size = 1,
  place_result = "ert-wall", flags = {"only-in-cursor"}, subgroup = "other"}})

-- The gate: vanilla's, for the Engineer's wall lines (its own units pass; scenario gate).
local gtg = table.deepcopy(data.raw.gate.gate)
gtg.name = "ert-gate"
gtg.minable, gtg.next_upgrade, gtg.fast_replaceable_group = nil, nil, nil
gtg.alert_when_damaged = false
gtg.max_health = shared.STATS["ert-gate"].health
data:extend({gtg, {type = "item", name = "ert-gate", icon = gtg.icon, hidden = true, stack_size = 1,
  place_result = "ert-gate", flags = {"only-in-cursor"}, subgroup = "other"}})

-- The radar: Landing Party's threat scanner (its north face), a dish that sees far (shared.SIGHT.radar) and shows the
-- minimap while powered.
do
  local S = require("__landing-party-graphics__.graphics.sheets")["player/threat-scanner"].north
  local function l(file, extra)
    -- (Its files hold frame 0 alone, whatever its sheet's 8 say: the smoke test's window refused 8, 2026-11-28.)
    local x = {filename = "__landing-party-graphics__/graphics/player/threat-scanner/north-" .. file .. ".png", width = S.width,
      height = S.height, frame_count = 1, line_length = 1, scale = 0.5, shift = S.shift}
    for k, v in pairs(extra or {}) do x[k] = v end
    return x
  end
  building("ert-radar", {icon = "__base__/graphics/icons/radar.png", health = 600,
    collision = {{-0.9, -0.9}, {0.9, 0.9}}, selection = {{-1, -1}, {1, 1}},
    animations = {layers = {l("body"), l("glow", {draw_as_glow = true, blend_mode = "additive"}), l("shadow", {draw_as_shadow = true})}}})
end

-- The tesla coil: an ammo turret kept loaded (the Engineer has no electric network), its picture its own render
-- (tools/blender/eng_tesla_coil.py: the workshop's tesla tower made a 2x2 turret; Space Age's tesla turret had stood
-- in, 3x3 and Fulgora's, the author), the whole coil its base (nothing on it turns: its head an empty picture). Its
-- shot is a script trigger (control.lua's on_script_trigger_effect) that gunnery.chain turns into the tank's lightning:
-- a bolt, then jumps. Dark under low power. (It replaced the laser turret, 2026-11-29.)
do
  local tt = data.raw["electric-turret"]["tesla-turret"]
  local s = shared.STATS["ert-tesla-coil"]
  data:extend({{type = "ammo-category", name = "ert-coil-charge"},
    {type = "ammo", name = "ert-coil-charge", icon = "__base__/graphics/icons/battery.png", hidden = true, stack_size = 200,
      magazine_size = 10, subgroup = "other", ammo_category = "ert-coil-charge",
      ammo_type = {target_type = "entity", action = {type = "direct", action_delivery = {type = "instant",
        target_effects = {{type = "script", effect_id = "ert-tesla-coil"}}}}}}})
  local t = table.deepcopy(data.raw["ammo-turret"]["gun-turret"])
  t.name = "ert-tesla-coil"
  t.icon, t.icon_size = tt.icon, tt.icon_size
  t.minable, t.next_upgrade, t.fast_replaceable_group = nil, nil, nil
  t.alert_when_damaged = false
  t.flags = {"placeable-player", "placeable-enemy", "player-creation", "not-repairable"}
  t.max_health = s.health
  local none = {filename = "__core__/graphics/empty.png", size = 1, direction_count = 1}
  for _, k in ipairs({"folded_animation", "preparing_animation", "prepared_animation", "attacking_animation",
      "ending_attack_animation", "folding_animation"}) do
    t[k] = table.deepcopy(none)
  end
  t.energy_glow_animation = nil
  -- (Its timings the tesla turret's still: dropped with its pictures, the coil took the gun turret's and fired on another
  -- tick, its first bolt's damage off, scenario coil.)
  for _, k in ipairs({"glow_light_intensity", "preparing_speed", "folding_speed", "ending_attack_speed", "rotation_speed"}) do
    t[k] = table.deepcopy(tt[k])
  end
  local R = require("graphics.buildings.engineer")["tesla-coil"]
  local function layer(f, extra)
    local l = {filename = "__nauvis-command__/graphics/buildings/engineer/tesla-coil/" .. f .. ".png", width = R.width, height = R.height,
      shift = R.shift, scale = 0.5}
    for k, v in pairs(extra or {}) do l[k] = v end
    return l
  end
  local ls = {layer("body")}
  for _, l in ipairs(R.layers or {}) do if l == "team" then ls[#ls + 1] = layer("team", {apply_runtime_tint = true}) end end
  ls[#ls + 1] = layer("glow", {draw_as_glow = true, blend_mode = "additive"})
  ls[#ls + 1] = layer("shadow", {draw_as_shadow = true})
  t.graphics_set = {base_visualisation = {animation = {layers = ls}}}
  t.attack_parameters = {type = "projectile", ammo_category = "ert-coil-charge", cooldown = math.floor(s.cooldown * 60 + 0.5), range = s.range,
    source_direction_count = 64, source_offset = {0, -0.55}, sound = table.deepcopy(tt.attack_parameters.sound)}
  t.collision_box, t.selection_box = {{-0.85, -0.85}, {0.85, 0.85}}, {{-1, -1}, {1, 1}}
  data:extend({t, {type = "item", name = "ert-tesla-coil", icon = tt.icon, icon_size = tt.icon_size, hidden = true, stack_size = 1,
    place_result = "ert-tesla-coil", flags = {"only-in-cursor"}, subgroup = "other"}})
end

-- The gun turret's own rounds: the bullet warhead, its damage and rate from shared.STATS.
do
  local s = shared.STATS["ert-gun-turret"]
  data:extend({{type = "ammo-category", name = "ert-turret-rounds"},
    {type = "ammo", name = "ert-turret-rounds", icon = "__base__/graphics/icons/firearm-magazine.png", hidden = true, stack_size = 200,
      magazine_size = 10, subgroup = "other", ammo_category = "ert-turret-rounds",
      ammo_type = {action = {type = "direct", action_delivery = {type = "instant",
        source_effects = {type = "create-explosion", entity_name = "explosion-gunshot"},
        target_effects = {{type = "create-entity", entity_name = "explosion-hit"}, {type = "damage", damage = {amount = s.damage, type = "ert-bullet"}}}}}}}})
  local g = data.raw["ammo-turret"]["ert-gun-turret"]
  g.attack_parameters.ammo_category = "ert-turret-rounds"
  g.attack_parameters.ammo_categories = nil
  g.attack_parameters.cooldown = math.floor(s.cooldown * 60 + 0.5)
  g.attack_parameters.range = s.range
end

