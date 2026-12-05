-- Both factions' units from shared.STATS (docs/reviews/2026-11-28-prototype-consult.md, section 3): warheads as damage
-- types of our own, armours as resistances (the share of a warhead that lands), no flat decrease. Looks from the base
-- game's character, car and tank and from Landing Party's rendered layers; pictures by copy, never a frame count typed.
local shared = require("shared")
local SHEETS = require("__landing-party-graphics__.graphics.sheets")
local S = shared.STATS

-- Warheads and armours.
for w in pairs(shared.WARHEAD) do data:extend({{type = "damage-type", name = "ert-" .. w}}) end
local function resist(armour)
  local out = {}
  for w, by in pairs(shared.WARHEAD) do
    local share = by[armour]
    if share < 1 then out[#out + 1] = {type = "ert-" .. w, percent = math.floor((1 - share) * 100 + 0.5)} end
  end
  -- (No impact damage, to anything: with vehicles as cars a ram is a collision of bodies, never a kill; crush is the
  -- script's, scripts/crush.lua.)
  out[#out + 1] = {type = "impact", percent = 100}
  return out
end
shared.resist = resist

local EMPTY = {filename = "__core__/graphics/empty.png", size = 1, direction_count = 1}
local function tint(x, seen, colour)
  if type(x) ~= "table" or seen[x] then return end
  seen[x] = true
  if x.apply_runtime_tint then x.apply_runtime_tint = false; x.tint = colour end
  for _, v in pairs(x) do tint(v, seen, colour) end
end
local function look(armor)
  for _, a in ipairs(data.raw.character.character.animations) do
    for _, n in ipairs(a.armors or {}) do if n == armor then return a end end
  end
  return data.raw.character.character.animations[1]
end

-- Attacks. A hit's damage by its warhead; splash round the target; a projectile to its target only (Landing Party's:
-- a shell that hit what stood in its way left a siege short); pellets.
local function damage(w, n) return {type = "damage", damage = {amount = n, type = "ert-" .. w}} end
-- The air rule (Landing Party's air.lua): a ground-only weapon's hits pass under a flier. The engine reads no target mask
-- for units' attacks, but honours one on an area: so a direct hit becomes a hit on a small circle that skips the flier's
-- trigger target (ert-air-unit), and every area skips it too. (The unit still aims at a flier in range and wastes its
-- shot: air draws a ground-only army's fire.)
local GROUND = {"common"}
local function grounded(fx, on)
  if not on then return fx end
  local out = {}
  for _, e in ipairs(fx) do
    if e.type == "damage" then
      out[#out + 1] = {type = "nested-result", action = {type = "area", radius = 0.3, force = "not-same", trigger_target_mask = GROUND,
        action_delivery = {type = "instant", target_effects = {e}}}}
    elseif e.type == "nested-result" and e.action and e.action.type == "area" then
      local c = table.deepcopy(e)
      c.action.trigger_target_mask = GROUND
      out[#out + 1] = c
    else
      out[#out + 1] = e
    end
  end
  return out
end
local function effects(s, name)
  local fx = {}
  if s.splash then
    fx[#fx + 1] = {type = "nested-result", action = {type = "area", radius = s.splash, force = "not-same",
      action_delivery = {type = "instant", target_effects = {damage(s.warhead, s.damage)}}}}
    if s.structures then
      fx[#fx + 1] = {type = "nested-result", action = {type = "area", radius = s.splash, force = "not-same",
        entity_flags = {"player-creation"}, action_delivery = {type = "instant", target_effects = {damage(s.warhead, s.structures)}}}}
    end
  else
    fx[#fx + 1] = damage(s.warhead, s.damage)
  end
  if s.blast then
    fx[#fx + 1] = {type = "nested-result", action = {type = "area", radius = s.blast.radius, force = "not-same",
      action_delivery = {type = "instant", target_effects = {damage(s.blast.warhead, s.blast.damage)}}}}
  end
  return grounded(fx, name and shared.GROUND_ONLY[name])
end
local HIT = shared.HIT
-- The flame drawn for a shot fired by script (scripts/gunnery.lua: the scorcher's): the flamethrower's stream with no
-- action, the damage the script's.
do
  local fx = table.deepcopy(data.raw.stream["flamethrower-fire-stream"])
  fx.name = "ert-flame-fx"
  fx.action, fx.initial_action = nil, nil
  fx.hidden = true
  data:extend({fx})
end
-- (Lightning's zap: Space Age's tesla turret's six deflections. Electric had none, and the tesla drone, tank and coil
-- fired silent: the author.)
local ZAP = {variations = {}, aggregation = {max_count = 3, remove = true, count_already_playing = true}}
for i = 1, 6 do ZAP.variations[i] = {filename = "__space-age__/sound/entity/tesla-turret/tesla-turret-beam-deflection-" .. i .. ".ogg", volume = 0.7} end
local SOUND = {bullet = data.raw.gun["submachine-gun"].attack_parameters.sound, ap = data.raw.gun["rocket-launcher"].attack_parameters.sound, electric = ZAP,
  he = data.raw.gun["tank-cannon"].attack_parameters.sound, fire = data.raw.gun["flamethrower"].attack_parameters.sound,
  ram = data.raw.gun["tank-cannon"].attack_parameters.sound}
-- Each warhead's gun sound as a sound of its own, for rounds fired by script (scripts/gunnery.lua: a car's).
for w, snd in pairs(SOUND) do
  data:extend({{type = "sound", name = "ert-fire-" .. w, variations = snd.variations, filename = snd.filename,
    volume = snd.volume, category = "weapon", audible_distance_modifier = 0.9}})
end

local function to_target(name, base_proj, fx)
  local p = table.deepcopy(data.raw.projectile[base_proj])
  p.name = name
  p.direction_only, p.piercing_damage = false, 0
  p.collision_box, p.hit_collision_mask = nil, {layers = {}}
  p.force_condition = "not-same"
  local all = table.deepcopy(fx)
  table.insert(all, 1, {type = "create-entity", entity_name = "explosion"})
  p.action = {type = "direct", action_delivery = {type = "instant", target_effects = all}}
  p.final_action = nil
  data:extend({p})
  return name
end
local function attack(name, s, animation, category)
  if not s.warhead then
    return {type = "projectile", ammo_category = "melee", range = 0.5, cooldown = 1000000, animation = animation,
      ammo_type = {action = {type = "direct", action_delivery = {type = "instant"}}}}
  end
  local fx = effects(s, name)
  local delivery
  if s.projectile then
    delivery = {type = "projectile", projectile = to_target(name .. "-shot", s.warhead == "ap" and (s.blast and "cannon-projectile" or "rocket")
      or "cannon-projectile", fx), starting_speed = s.blast and 1 or 0.6, max_range = s.range + 8,
      source_effects = {type = "create-explosion", entity_name = "explosion-gunshot"}}
    -- (A cannon's blast lands as one: the battle tank's shell burst as a rifle grenade's small one, too weak.)
    if s.blast then data.raw.projectile[name .. "-shot"].action.action_delivery.target_effects[1].entity_name = "medium-explosion" end
  elseif s.pellets then
    local pellet = table.deepcopy(data.raw.projectile["shotgun-pellet"])
    pellet.name = name .. "-pellet"
    pellet.action = {type = "direct", action_delivery = {type = "instant", target_effects = fx}}
    pellet.force_condition = "not-same"
    -- (To its target only, as to_target's rounds: vanilla's pellet hits what its box meets on the way, and Grubstake's
    -- shotgun hand could not fire over a wall of the player's or a neutral one, its shot spent on the wall, scenario
    -- wallfire rev=1. C&C's infantry fire over walls.)
    pellet.hit_collision_mask = {layers = {}}
    data:extend({pellet})
    return {type = "projectile", ammo_category = "shotgun-shell", cooldown = math.floor(s.cooldown * 60), range = s.range,
      range_mode = "bounding-box-to-bounding-box", cooldown_deviation = 0.15, animation = animation,
      sound = table.deepcopy(data.raw.gun["shotgun"].attack_parameters.sound),
      ammo_type = {action = {type = "direct", repeat_count = s.pellets, action_delivery = {type = "projectile", projectile = pellet.name,
        starting_speed = 1, starting_speed_deviation = 0.1, direction_deviation = 0.15, range_deviation = 0.3, max_range = s.range + 2}}}}
  elseif s.warhead == "fire" then
    -- A flame: the handheld flamethrower's stream to its target, our damage where it lands (no lasting fire on the
    -- ground: a fight's flames would outlive it and burn its own men).
    local st = table.deepcopy(data.raw.stream["handheld-flamethrower-fire-stream"])
    st.name = name .. "-stream"
    st.action = {{type = "direct", action_delivery = {type = "instant", target_effects = fx}}}
    st.initial_action = nil
    data:extend({st})
    delivery = {type = "stream", stream = st.name, source_offset = {0.15, -0.5}}
    return {type = "stream", ammo_category = category or "flamethrower", range = s.range, cooldown = math.max(1, math.floor(s.cooldown * 60 + 0.5)),
      min_range = 0, range_mode = "bounding-box-to-bounding-box", animation = animation, gun_center_shift = {0, -1}, gun_barrel_length = 0.4,
      cyclic_sound = nil, sound = SOUND.fire and table.deepcopy(SOUND.fire) or nil,
      ammo_type = {action = {type = "direct", action_delivery = delivery}}}
  elseif s.warhead == "bullet" then
    -- A rifle's or a machine gun's round as a tracer to its target (Landing Party's, 0.2.265: "the trooper's rifle a
    -- tracer to its target, the cannon shell's streak, small and warm; no longer an instant hit"). Cars fire it too
    -- (scripts/gunnery.lua fires `<name>-shot` where there is one).
    local hit = table.deepcopy(fx)
    table.insert(hit, 1, {type = "create-entity", entity_name = HIT[s.warhead]})
    local t = to_target(name .. "-shot", "cannon-projectile", hit)
    local pr = data.raw.projectile[t]
    pr.animation = {filename = "__base__/graphics/entity/bullet/bullet.png", draw_as_glow = true, width = 3, height = 50,
      priority = "high", scale = 0.7, tint = {r = 1, g = 0.9, b = 0.55, a = 1}}
    pr.shadow, pr.smoke, pr.light, pr.final_action = nil, nil, nil, nil
    -- (to_target puts an explosion first at the hit: a tracer's hit is the bullet's spark alone.)
    pr.action.action_delivery.target_effects = hit
    delivery = {type = "projectile", projectile = t, starting_speed = 1.6, max_range = s.range + 6,
      source_effects = {type = "create-explosion", entity_name = "explosion-gunshot-small"}}
  else
    local hit = table.deepcopy(fx)
    table.insert(hit, 1, {type = "create-entity", entity_name = HIT[s.warhead]})
    delivery = {type = "instant", source_effects = {type = "create-explosion", entity_name = "explosion-gunshot-small"}, target_effects = hit}
  end
  return {type = "projectile", ammo_category = category or "bullet", range = s.range, cooldown = math.max(1, math.floor(s.cooldown * 60 + 0.5)),
    cooldown_deviation = 0.1, range_mode = "bounding-box-to-bounding-box", animation = animation,
    sound = SOUND[s.warhead] and table.deepcopy(SOUND[s.warhead]) or nil,
    ammo_type = {action = {type = "direct", action_delivery = delivery}}}
end

-- The fliers' layer and their trigger target (what a ground-only weapon's hits skip).
data:extend({{type = "collision-layer", name = "ert-air"}, {type = "trigger-target-type", name = "ert-air-unit"}})

-- Its body (shared.BODY): the engine's separation at our radius, and for a vehicle a layer of its own.
local B = shared.BODY
local function body(u, class)
  if B.separation then
    u.ai_settings.do_separation = true
    u.steering = {move = {radius = B.radius[class]}, stay = {radius = B.radius[class]}}
  end
  if class == "vehicle" and B.hull_layer then
    u.collision_mask = {layers = {player = true, train = true, is_object = true, ["ert-hull"] = true}, not_colliding_with_itself = not B.hull_self}
  end
end
if B.hull_layer then data:extend({{type = "collision-layer", name = "ert-hull"}}) end

-- A unit's bones: the medium biter's, none of its biter ways.
local function bones(name, icon)
  local s = S[name]
  local u = table.deepcopy(data.raw.unit["medium-biter"])
  u.name = name
  u.icons = {{icon = icon}}
  u.icon, u.loot, u.factoriopedia_simulation = nil, nil, nil
  u.flags = {"placeable-enemy", "placeable-player", "placeable-off-grid", "not-repairable"}
  u.ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = false, do_separation = false}
  u.absorptions_to_join_attack, u.healing_per_tick = nil, 0
  u.working_sound, u.dying_sound, u.walking_sound, u.running_sound_animation_positions = nil, nil, nil, nil
  u.alert_when_damaged = false
  u.max_health = s.health
  u.resistances = resist(s.armour)
  u.movement_speed = shared.per_tick(s.speed)
  u.radar_range = 0
  -- The engine's vision (what a unit engages; not our sight): its range and a tile, so a holding unit only takes on
  -- what it can hit; its pursuit a few tiles, for at least 1 s (a holding scout chased an engineer 35 tiles at the
  -- engine's 10 s: scenario belief). A shotgun hand runs at what it sees: its own vision and pursuit.
  u.vision_distance = s.vision or ((s.range or 1) + 1)
  u.max_pursue_distance = s.pursue or 8
  u.min_pursue_time = 60
  u.damaged_trigger_effect = table.deepcopy(data.raw.car.car.damaged_trigger_effect)
  return u
end

-- Infantry: the engineer's body in an armour's set, tinted where it takes a colour.
-- An infantry unit's own render (tools/blender/inf_<name>.py on inf_parts.py; the author, 2026-12-02, then of the
-- rigged figure: the direction), put on the unit u in place of vanilla's character: its run, its attack and its death
-- in play; its idle, shocked and burning sheets packed beside them (returned, for the script that will swap them in).
-- Each layer of a sheet: its shadow, body, its team mask tinted by its force's colour, its glow. An animation's
-- directions and frames a direction come from the render (graphics/units/infantry/ anims.lua, written by
-- tools/blender/inf_sheets_lua.py): none is typed here. Returns nil where the unit has no render.
local function own_infantry(key, u, name)
  local OWNS = require("graphics.units.sheets")
  local ANIMS = require("graphics.units.infantry.anims")[key]
  if not ANIMS or not ANIMS.run then return nil end
  -- (At the render's own size: the first roster, 1.32 tiles to the crown, was drawn 1.25 times over and blurred; it
  -- is rendered at 1.62 now.)
  local SIZE = 1
  local STEP = 4          -- ticks a frame of a slow weapon's attack
  -- A part's layers, a direction's frames together. speed: frames a tick.
  local function anim(part, speed)
    local B, A = OWNS["infantry/" .. key .. "/" .. part], ANIMS[part]
    if not B or not A then return nil end
    local ls = {}
    for _, f in ipairs({"shadow", "body", "team", "glow"}) do
      local has = false
      for _, l in ipairs(B.layers or {}) do if l == f then has = true end end
      if has then
        ls[#ls + 1] = {filename = "__nauvis-command__/graphics/units/infantry/" .. key .. "/" .. part .. "/" .. f .. ".png",
          width = B.width, height = B.height, direction_count = A.directions, frame_count = A.frames, line_length = B.line_length,
          scale = 0.5 * SIZE, shift = {B.shift[1] * SIZE, B.shift[2] * SIZE}, draw_as_shadow = f == "shadow" or nil,
          apply_runtime_tint = f == "team" or nil, draw_as_glow = f == "glow" or nil, animation_speed = speed or 1}
      end
    end
    return {layers = ls}
  end
  u.run_animation = anim("run")
  -- (The library's jog covers 5.3 tiles in its cycle of 8 frames at this size: the feet do not slide.)
  u.distance_per_frame = 0.66 * SIZE
  if ANIMS.attack and u.attack_parameters then
    -- Its frames once a shot, its first the shot's own: the game starts the animation at the tick the unit fires (the
    -- ring probe). Paced to the cooldown at its longest (its deviation): played faster it ended before the next shot,
    -- and the unit showed a run frame for a few ticks between shots.
    local ap = u.attack_parameters
    local span = math.max(1, ap.cooldown * (1 + (ap.cooldown_deviation or 0)) + 2)
    local frames, hold = ANIMS.attack.frames, ANIMS.attack.hold
    local a
    if hold and span / frames > STEP then
      -- A slow weapon's attack (a throw, a rocket): its frames STEP ticks each, and its held frame (the render's:
      -- ready, or on aim) repeated for the rest of the cooldown. Spread evenly over two seconds, a throw played in slow
      -- motion (the author; the firing strip: 15 ticks a frame).
      local n = math.floor(span / STEP)
      local seq = {}
      for f = 1, hold do seq[#seq + 1] = f end
      for _ = 1, n - frames do seq[#seq + 1] = hold end
      for f = hold + 1, frames do seq[#seq + 1] = f end
      a = anim("attack", #seq / span)
      for _, l in ipairs(a.layers) do l.frame_sequence = seq end
    else
      a = anim("attack", frames / span)
    end
    u.attack_parameters.animation = a
  elseif ANIMS.idle and u.attack_parameters then
    -- (A unit that does not fight: its attack's picture, never played, its standing one.)
    u.attack_parameters.animation = anim("idle")
  end
  if ANIMS.death then
    -- Its fall where it dies, in the direction it faced, then it lies there: a corpse's animation, played once at
    -- dying_speed (1 / its duration in ticks: 1.2 s), its mask the team's still.
    local lying = table.deepcopy(data.raw.corpse["small-remnants"])
    lying.name, lying.animation, lying.dying_speed = name .. "-fall", anim("death"), 1 / 72
    lying.direction_shuffle, lying.shuffle_directions_at_frame = nil, nil
    -- (dying_speed also scales the corpse's two clocks: at 1 / 72 the default 15 s before it "shades off" passed in a
    -- fifth of a second, and the lying body went dark and dull at once, the shot. Both clocks set for it: 15 minutes.)
    lying.time_before_shading_off, lying.time_before_removed = 72 * 60 * 60 * 15, 72 * 60 * 60 * 15
    -- (Lying, above the shadow pass, as vanilla's few corpses that carry their own shadow: on the default remnants
    -- layer the body went under the shadows, its own drawn over it, and it darkened the moment it finished falling, the
    -- author.)
    lying.final_render_layer = "lower-object-above-shadow"
    lying.localised_name = {"entity-name." .. name}
    data:extend({lying})
    u.dying_explosion, u.corpse = nil, lying.name
  end
  -- Its burning and shocked animations left where prototypes/deaths.lua, which runs after this file, reads them for
  -- the death doubles (the coordinator, 2026-12-03): plain RotatedAnimations, by the unit's full name.
  ERT_OWN_DEATHS = ERT_OWN_DEATHS or {}
  ERT_OWN_DEATHS[name] = {burning = anim("burning"), shocked = anim("shocked")}
  return {idle = anim("idle"), shocked = anim("shocked"), burning = anim("burning")}
end

local function infantry(name, icon, armor, colour, gunless)
  local s = S[name]
  local u = bones(name, icon)
  local a = look(armor)
  u.distance_per_frame = 0.13
  u.collision_box, u.selection_box = {{-0.2, -0.2}, {0.2, 0.2}}, {{-0.4, -1.4}, {0.4, 0.2}}
  u.run_animation = table.deepcopy(gunless and a.running or (a.running or a.running_with_gun))
  u.attack_parameters = attack(name, s, table.deepcopy(gunless and a.idle or a.idle_with_gun))
  -- A body where it falls (Landing Party's, 0.2.265): the character's own dead picture, two lying poses, its mask in
  -- the kind's colour; not a small vehicle's explosion and scrap.
  local dead = data.raw["character-corpse"]["character-corpse"].pictures
  dead = dead and (dead[1] or dead)
  if dead and dead.layers then
    local poses = {}
    for f = 0, 1 do
      local layers = {}
      for _, l in ipairs(dead.layers) do
        local c = table.deepcopy(l)
        c.frame_count, c.direction_count, c.x = nil, 1, f * c.width
        c.usage, c.apply_runtime_tint = nil, nil
        if c.filename and c.filename:find("mask", 1, true) then
          local k = colour or {r = 0.55, g = 0.6, b = 0.5}
          c.tint = {r = k.r, g = k.g, b = k.b, a = 1}
        end
        layers[#layers + 1] = c
      end
      poses[#poses + 1] = {layers = layers}
    end
    local body = table.deepcopy(data.raw.corpse["small-remnants"])
    body.name, body.animation = name .. "-body", poses
    body.localised_name = {"entity-name." .. name}
    data:extend({body})
    u.dying_explosion, u.corpse = nil, body.name
  else
    u.dying_explosion, u.corpse = "explosion", "small-remnants"
  end
  -- (Its mask its team's colour: the engine tints it by its force's, scripts/teamcolour.lua. Each role had its own
  -- colour here; with the team's on the mask a role reads by its look and weapon, C&C's way.)
  -- (Its own render where there is one, tools/blender/inf_kit.py's rigged figure dressed: run, attack and death.
  -- The infantry's look since 2026-12-04, the setting that put it behind a test gone.)
  local own = own_infantry((name:gsub("^ert%-", "")), u, name)
  -- (A stream from the drawn nozzle: its own render's {orientation, offset} a direction, measured from the sheet
  -- (tools/blender/inf_nozzles.py), at the loader's size, as vanilla's spitters. Its fixed offset, tuned for vanilla's
  -- character, started the flame beside the new figure, Fable's report, 2026-12-03.)
  local nz = own and require("graphics.units.infantry.nozzles")[(name:gsub("^ert%-", ""))]
  local ap = u.attack_parameters
  if nz and ap and ap.type == "stream" and own.idle and own.idle.layers[1] then
    local size = own.idle.layers[1].scale / 0.5
    local list = {}
    for _, q in ipairs(nz) do list[#list + 1] = {q[1], {q[2][1] * size, q[2][2] * size}} end
    ap.projectile_creation_parameters, ap.use_shooter_direction = list, true
    ap.gun_center_shift, ap.gun_barrel_length = {0, 0}, 0
    local dl = ap.ammo_type and ap.ammo_type.action and ap.ammo_type.action.action_delivery
    if dl then dl.source_offset = nil end
  end
  body(u, "infantry")
  data:extend({u})
  -- Its standing form (scripts/stand.lua): the same man, his standing picture for his run.
  if own and own.idle then
    local st = table.deepcopy(u)
    st.name = name .. shared.STAND.suffix
    st.localised_name = {"entity-name." .. name}
    st.run_animation = own.idle
    data:extend({st})
  end
  return u
end

-- A hull crowned (Landing Party's): a turret's layers held to the hull's frames.
local function crowned(hull, heads)
  local a = table.deepcopy(hull)
  local first = a.layers[1]
  for _, h in ipairs(heads) do
    for _, l in ipairs(table.deepcopy(h).layers or {table.deepcopy(h)}) do
      l.frame_count, l.repeat_count = 1, first.frame_count or 1
      l.line_length = l.line_length or 8
      l.animation_speed, l.max_advance = first.animation_speed, first.max_advance
      table.insert(a.layers, l)
    end
  end
  return a
end
-- Landing Party's rendered layers (its units.lua `layered`): parts bottom first.
local function layered(root, parts)
  local DIRS = SHEETS[root .. "/" .. parts[1][1]].frames
  local most = 1
  for _, p in ipairs(parts) do most = math.max(most, SHEETS[root .. "/" .. p[1]].frames / DIRS) end
  local all = {}
  for _, p in ipairs(parts) do
    local B = SHEETS[root .. "/" .. p[1]]
    local fc = B.frames / DIRS
    for _, f in ipairs(p[2]) do
      local dir = "__landing-party-graphics__/graphics/" .. root .. "/" .. p[1] .. "/"
      local l = {width = B.width, height = B.height, direction_count = DIRS, frame_count = fc, repeat_count = most / fc,
        line_length = B.line_length, scale = 0.5, shift = B.shift}
      if B.files then
        l.filenames, l.lines_per_file = {}, B.lines_per_file
        for k = 1, B.files do l.filenames[k] = dir .. f .. "-" .. k .. ".png" end
      else
        l.filename = dir .. f .. ".png"
      end
      if f == "glow" then l.draw_as_glow = true; l.blend_mode = "additive" end
      if f == "shadow" then l.draw_as_shadow = true end
      all[#all + 1] = l
    end
  end
  return {layers = all}
end
-- A vehicle as the engine's car (shared.MOVER), driven by script: vanilla's tank's body and pictures, our numbers; no
-- guns (scripts/gunnery.lua fires its rounds), no snapping (a moving car within rotation_snap_angle of an axis snaps to
-- it: script's turns were undone, scenario orient), a turret that stays where script puts it, a military target.
local function car_hull(name, icon, look_, collision, selection, corpse, category)
  local s = S[name]
  local m = shared.MOVER[name]
  local t = table.deepcopy(data.raw.car[m.body == "car" and "car" or "tank"])
  t.name = name
  if m.body == "own" then
    -- (Its own pictures, its weapon on its hull: no turret drawn, the car's turret kept for the aim.)
    t.animation = look_
    t.turret_animation = {layers = {{filename = "__core__/graphics/empty.png", width = 1, height = 1, direction_count = 1, frame_count = 1}}}
    t.light_animation, t.water_reflection = nil, nil
  end
  t.icons, t.icon = {{icon = icon}}, nil
  t.max_health = s.health
  t.resistances = resist(s.armour)
  t.collision_box, t.selection_box = collision, selection
  -- (Its guns kept, never loaded: a car has a turret only with them, relative_turret_orientation nil without; a
  -- driverless car never fires them.)
  t.guns = {"tank-cannon"}
  t.rotation_snap_angle = 0
  t.turret_return_timeout = 60 * 60 * 60
  t.turret_rotation_speed = shared.MOVER[name].turret
  t.is_military_target = true
  t.minable, t.allow_passengers = nil, false
  t.flags = {"placeable-neutral", "placeable-player", "placeable-off-grid", "not-repairable"}
  t.energy_source = {type = "void"}
  t.corpse, t.dying_explosion = corpse or "tank-remnants", "medium-explosion"
  t.factoriopedia_simulation = nil
  data:extend({t})
  -- Its round, the same as the unit's would fire (attack()'s projectile), made from an attack table never used.
  local ap = attack(name, s, {filename = "__core__/graphics/empty.png", size = 1, direction_count = 1}, category)
  return t, ap
end

local function vehicle(name, icon, look_, collision, selection, stride, corpse, category)
  if shared.MOVER[name] and shared.MOVER[name].kind == "car" then return car_hull(name, icon, look_, collision, selection, corpse, category) end
  local s = S[name]
  local v = bones(name, icon)
  v.distance_per_frame = stride or 0.4
  v.collision_box, v.selection_box = collision, selection
  v.run_animation = look_
  v.attack_parameters = attack(name, s, table.deepcopy(look_), category)
  v.dying_explosion, v.corpse = "medium-explosion", corpse or "car-remnants"
  v.working_sound = table.deepcopy(data.raw.car.car.working_sound)
  body(v, "vehicle")
  data:extend({v})
  return v
end

-- The factions' infantry told apart by their kit (the author, 2026-12-02; every one of them vanilla's character, and
-- both sides had worn the same armours): the Engineer's armoured and helmeted (power armour's look), its colours cool
-- (its engineer hazard orange); Grubstake's in work clothes (no armour's look), its colours warm. A role by its hue
-- within its side's family. (Vanilla has four looks: none, light and heavy as one, modular and power as one, Space
-- Age's mech.)
-- The Engineer.
local ORANGE = {r = 1, g = 0.55, b = 0.1, a = 1}
infantry("ert-trooper", data.raw.armor["heavy-armor"].icon, "power-armor", {r = 0.32, g = 0.48, b = 0.78, a = 1})
infantry("ert-grenadier", "__base__/graphics/icons/grenade.png", "power-armor", {r = 0.5, g = 0.62, b = 0.32, a = 1})
infantry("ert-rocket-trooper", "__base__/graphics/icons/rocket-launcher.png", "power-armor", {r = 0.25, g = 0.66, b = 0.66, a = 1})
-- (Its engineer armoured as well, hazard orange: in heavy armour's slim look it read as one of Grubstake's, the lineup.)
infantry("ert-engineer", "__base__/graphics/icons/repair-pack.png", "power-armor", ORANGE, true)
-- (Its flame: the flamethrower's sound, a short burst of fire at its target.)
infantry("ert-flame-trooper", "__base__/graphics/icons/flamethrower.png", "power-armor", {r = 0.5, g = 0.52, b = 0.62, a = 1})
local car, tank = data.raw.car.car, data.raw.car.tank
vehicle("ert-gun-buggy", car.icon, crowned(car.animation, {car.turret_animation}), {{-0.7, -0.9}, {0.7, 0.9}}, {{-0.9, -1.2}, {0.9, 1.2}}, 0.4,
  "car-remnants")
-- The half-track: the tank's hull with the car's machine gun on it (the Engineer's carrier, transport.lua).
vehicle("ert-half-track", tank.icon, crowned(tank.animation, {car.turret_animation}), {{-1, -1.2}, {1, 1.2}}, {{-1.2, -1.5}, {1.2, 1.5}}, 0.5,
  "tank-remnants")
-- The tesla tank's bolt: the base game's electric beam with its own damage taken off (it dealt 10 a hit beside the
-- script's, scenario tesla: 55 where 45 was meant).
do
  local b = table.deepcopy(data.raw.beam["electric-beam-no-sound"])
  b.name, b.action, b.action_triggered_automatically = "ert-tesla-bolt", nil, false
  data:extend({b})
end
-- The mod's own renders (tools/blender/, LP's pipeline; mod/graphics/units/sheets.lua): layers bottom first as
-- `layered`'s, each sheet's frames a direction stretched to the most (a hull of 1 under tracks of 4).
local OWN = require("graphics.units.sheets")
local function own_layered(root, parts)
  local most = 1
  for _, p in ipairs(parts) do most = math.max(most, OWN[root .. "/" .. p[1]].frames / 64) end
  local all = {}
  for _, p in ipairs(parts) do
    local B = OWN[root .. "/" .. p[1]]
    local fc = B.frames / 64
    local has = {}
    for _, k in ipairs(B.layers or {"body"}) do has[k] = true end
    -- (A layer its render did not write, a glow with nothing lit, is left out; a sheet split by sheet.py's height limit,
    -- the buggies' antenna of 512 frames, by filenames.)
    -- (Its team mask after its body, where its render wrote one: tinted by the car's colour, its force's.)
    local wanted = {}
    for _, f in ipairs(p[2]) do
      wanted[#wanted + 1] = f
      if f == "body" and has.team then wanted[#wanted + 1] = "team" end
    end
    for _, f in ipairs(wanted) do
      if has[f] then
        local dir = "__nauvis-command__/graphics/units/" .. root .. "/" .. p[1] .. "/"
        local l = {width = B.width, height = B.height, direction_count = 64, frame_count = fc, repeat_count = most / fc,
          line_length = B.line_length, scale = 0.5, shift = B.shift}
        if B.files then
          l.filenames, l.lines_per_file = {}, B.lines_per_file
          for k = 1, B.files do l.filenames[k] = dir .. f .. "-" .. k .. ".png" end
        else
          l.filename = dir .. f .. ".png"
        end
        if f == "glow" then l.draw_as_glow = true; l.blend_mode = "additive" end
        if f == "shadow" then l.draw_as_shadow = true end
        if f == "team" then l.apply_runtime_tint = true end
        all[#all + 1] = l
      end
    end
  end
  return {layers = all}
end
local function own_wreck(name, root)
  local W = OWN[root .. "/wreck"]
  local c = table.deepcopy(data.raw.corpse["car-remnants"])
  c.name, c.localised_name = name, nil
  c.animation = {filename = "__nauvis-command__/graphics/units/" .. root .. "/wreck/body.png", width = W.width, height = W.height,
    direction_count = W.frames, line_length = W.line_length, scale = 0.5, shift = W.shift}
  data:extend({c})
  return name
end
-- The tesla tank: the vanilla tank's hull with Space Age's tesla turret head as its turret, at 0.6 (the author,
-- 2026-11-29: Landing Party's rendered tesla looked too Kessler-Hayashi; Landing Party's own first tesla was this, its
-- units.lua make_tank). Its lightning is scripted (gunnery.lua's chain). A Blender look of its own can come later.
do
  local t = vehicle("ert-tesla-tank", tank.icon, nil, {{-1, -1.2}, {1, 1.2}}, {{-1.2, -1.5}, {1.2, 1.5}}, 0.5, "tank-remnants")
  local head = table.deepcopy(data.raw["electric-turret"]["tesla-turret"].prepared_animation)
  local K, DX, DY = 0.7, 0, 0.6
  for _, l in ipairs(head.layers or {head}) do
    l.scale = (l.scale or 1) * K
    local sh = l.shift or {0, 0}
    l.shift = {(sh[1] or sh.x or 0) * K + DX, (sh[2] or sh.y or 0) * K + DY}
  end
  t.turret_animation = head
  -- Its own render since (tools/blender/tesla_tank.py): a riveted hull, its tracks running, a coil turret on a drum.
  if OWN["tesla-tank/hull"] then
    t.animation = own_layered("tesla-tank", {{"hull", {"shadow", "body"}}, {"tracks", {"body"}}})
    t.turret_animation = own_layered("tesla-tank", {{"turret", {"shadow", "body", "glow"}}})
    t.light_animation, t.water_reflection = nil, nil
    t.corpse = own_wreck("ert-tesla-tank-wreck", "tesla-tank")
  end
end
-- The harvester (the Engineer's): its own render (tools/blender/harvester.py: a cutter drum, a chute, an ore hopper,
-- a cab; its tracks and the drum's picks turn as it drives), its wreck its own.
do
  local look_ = own_layered("harvester", {{"hull", {"shadow", "body"}}, {"tracks", {"body"}}})
  vehicle("ert-harvester", "__base__/graphics/icons/electric-mining-drill.png", look_, {{-0.9, -1.3}, {0.9, 1.3}}, {{-1.1, -1.5}, {1.1, 1.6}},
    0.5, own_wreck("ert-harvester-wreck", "harvester"))
end
-- The artillery truck and the flak track: the vanilla tank's body and turret, stand-ins until their own renders
-- (mod/graphics/units/artillery-truck, flak-track), wired as the tesla tank's are when they come.
for _, n in ipairs({"ert-artillery-truck", "ert-flak-track"}) do
  local t = vehicle(n, n == "ert-artillery-truck" and "__base__/graphics/icons/artillery-wagon.png" or tank.icon, nil,
    {{-1, -1.2}, {1, 1.2}}, {{-1.2, -1.5}, {1.2, 1.5}}, 0.5, "tank-remnants")
  local key = n:gsub("^ert%-", "")
  if OWN[key .. "/hull"] then
    t.animation = own_layered(key, {{"hull", {"shadow", "body"}}, {OWN[key .. "/tracks"] and "tracks" or "wheels", {"body"}}})
    if OWN[key .. "/turret"] then t.turret_animation = own_layered(key, {{"turret", {"shadow", "body"}}}) end
    t.light_animation, t.water_reflection = nil, nil
    if OWN[key .. "/wreck"] then t.corpse = own_wreck(n .. "-wreck", key) end
  end
end
-- The command truck: the tank's hull, no turret (an armoured carrier).
vehicle("ert-command-truck", tank.icon, table.deepcopy(tank.animation), {{-1, -1.2}, {1, 1.2}}, {{-1.2, -1.5}, {1.2, 1.5}}, 0.5, "tank-remnants")
vehicle("ert-battle-tank", tank.icon, crowned(tank.animation, {tank.turret_animation}), {{-1, -1}, {1, 1}}, {{-1.2, -1.4}, {1.2, 1.4}}, 0.5,
  "tank-remnants", "cannon-shell")

-- The dug-in forms (shared.DIG): each its unit, RANGE more range and vision, no moving.
for name in pairs(shared.DIG.kinds) do
  local d = table.deepcopy(data.raw.unit[name])
  d.name = name .. "-dug"
  d.localised_name = {"entity-name." .. name}
  d.attack_parameters.range = d.attack_parameters.range + shared.DIG.range
  d.vision_distance = d.vision_distance + shared.DIG.range
  d.movement_speed = 0.0001
  data:extend({d})
end

-- Grubstake.
local BROWN = {r = 0.72, g = 0.44, b = 0.24, a = 1}
infantry("ert-shotgun-hand", "__base__/graphics/icons/shotgun.png", nil, BROWN)
infantry("ert-sapper", "__base__/graphics/icons/explosives.png", nil, {r = 0.85, g = 0.35, b = 0.25, a = 1})
-- The RPG trooper: the rocket trooper's body in Grubstake's mustard.
infantry("ert-rpg-trooper", "__base__/graphics/icons/rocket-launcher.png", nil, {r = 0.8, g = 0.65, b = 0.25, a = 1})
infantry("ert-claim-jumper", "__base__/graphics/icons/iron-chest.png", nil, {r = 0.95, g = 0.85, b = 0.3, a = 1}, true)
-- Grubstake's fliers (Landing Party's harrier and scavenger, their pictures from landing-party-graphics): units on the
-- air layer alone, drawn over the ground, colliding with each other (Landing Party measured: passing through, 35% of
-- them heaped in one pile).
local function flier(name, icon, root, pictures)
  local s = S[name]
  local u = bones(name, icon)
  u.collision_box, u.selection_box = {{-0.3, -0.3}, {0.3, 0.3}}, {{-0.5, -1.5}, {0.5, -0.5}}
  u.collision_mask = {layers = {["ert-air"] = true}}
  u.trigger_target_mask = {"ert-air-unit"}
  u.render_layer = "air-object"
  u.distance_per_frame = 0.5
  if pictures then
    -- (Vanilla's pictures, each layer's frames repeated up to the longest.)
    local layers, most = {}, 1
    for i, p in ipairs(pictures) do
      for _, l in ipairs(table.deepcopy(p).layers or {table.deepcopy(p)}) do
        if i > 1 then l.draw_as_shadow = true end
        layers[#layers + 1] = l
        most = math.max(most, l.frame_count or 1)
      end
    end
    for _, l in ipairs(layers) do l.repeat_count = most / (l.frame_count or 1) end
    u.run_animation = {layers = layers}
  else
    u.run_animation = layered(root, {{"rotor", {"shadow"}}, {"base", {"body", "glow"}}, {"rotor", {"body"}}})
  end
  u.dying_explosion, u.corpse = "distractor-robot-explosion", "small-remnants"
  u.resistances = resist(s.armour)
  return u
end
do
  -- The bomb drone: it flies at its target and bursts on it, its explosion over its splash (its enemies only, ground
  -- only), and dies in it (a damage on its attack's source).
  local bd = flier("ert-bomb-drone", "__base__/graphics/icons/defender.png", "grubstake/scavenger")
  local b = S["ert-bomb-drone"]
  local hit = grounded({{type = "create-entity", entity_name = "big-explosion"}, damage(b.warhead, b.damage),
    {type = "nested-result", action = {type = "area", radius = b.splash, force = "not-same", action_delivery = {type = "instant",
      target_effects = {damage(b.warhead, b.damage)}}}}}, true)
  bd.attack_parameters = {type = "projectile", ammo_category = "rocket", range = b.range, cooldown = math.floor(b.cooldown * 60),
    range_mode = "bounding-box-to-bounding-box", animation = table.deepcopy(bd.run_animation),
    ammo_type = {action = {type = "direct", action_delivery = {type = "instant", target_effects = hit,
      source_effects = {{type = "damage", damage = {amount = 10000, type = "physical"}}}}}}}
  data:extend({bd})
  -- The Engineer's robots (vanilla's defender and destroyer, flying as units): their in-flight pictures and shadows,
  -- every layer's frames stretched to the longest (an animation's layers run together).
  local function robot(name, from)
    local r = data.raw["combat-robot"][from]
    local u = flier(name, r.icon, nil, {r.in_motion, r.shadow_in_motion})
    return u
  end
  local df = robot("ert-defender-drone", "defender")
  df.attack_parameters = attack("ert-defender-drone", S["ert-defender-drone"], table.deepcopy(df.run_animation))
  local ds = robot("ert-destroyer-drone", "destroyer")
  local s = S["ert-destroyer-drone"]
  -- (Its bolt drawn 30 ticks, not 15, and its zap, the author's ask.)
  ds.attack_parameters = {type = "projectile", ammo_category = "bullet", range = s.range, cooldown = math.floor(s.cooldown * 60 + 0.5),
    range_mode = "bounding-box-to-bounding-box", animation = table.deepcopy(ds.run_animation), sound = table.deepcopy(ZAP),
    ammo_type = {action = {type = "direct", action_delivery = {type = "instant", target_effects = {
      {type = "nested-result", action = {type = "direct", action_delivery = {type = "beam", beam = "ert-tesla-bolt", max_length = s.range + 4,
        duration = 30}}},
      damage("electric", s.damage)}}}}}
  data:extend({df, ds})
end

local function buggy(module)
  return layered("grubstake/buggy", {{module, {"shadow"}}, {"chassis", {"body", "glow"}}, {"wheels", {"body"}}, {module, {"body", "glow"}},
    {"antenna", {"body"}}})
end
local function crawler(module)
  return layered("grubstake/crawler", {{module, {"shadow"}}, {"base", {"body", "glow"}}, {"anim", {"body"}}, {module, {"body", "glow"}}})
end
vehicle("ert-buggy", car.icon, buggy("mg"), {{-0.7, -0.9}, {0.7, 0.9}}, {{-0.8, -1.25}, {0.8, 1.25}})
vehicle("ert-slug-buggy", car.icon, buggy("slug"), {{-0.7, -0.9}, {0.7, 0.9}}, {{-0.8, -1.25}, {0.8, 1.25}}, nil, nil, "cannon-shell")
-- The mortar buggy: the buggy with its flak module (a stand-in body); its shell scripted (gunnery.lua), ert-mortar-shell.
-- The mortar truck: Landing Party's hauler with its howitzer module (it had the buggy's flak module, which went to the
-- quad cannon, 2026-11-29); its shell scripted (gunnery.lua), ert-mortar-shell.
vehicle("ert-mortar-buggy", "__base__/graphics/icons/artillery-turret.png",
  layered("grubstake/hauler", {{"howitzer", {"shadow"}}, {"base", {"body", "glow"}}, {"anim", {"body"}}, {"howitzer", {"body", "glow"}}}),
  {{-0.8, -1.2}, {0.8, 1.2}}, {{-0.85, -1.45}, {0.85, 1.55}})
-- The battle bus (GLA's): Landing Party's hauler without its bed, its passengers firing out (transport.lua).
-- (Its own render since, tools/blender/battle_bus.py: a plated scrap bus, its wheels turning; its wreck its own.)
if OWN["battle-bus/hull"] then
  vehicle("ert-battle-bus", "__base__/graphics/icons/car.png", own_layered("battle-bus", {{"hull", {"shadow", "body"}}, {"wheels", {"body"}}}),
    {{-0.85, -1.6}, {0.85, 1.6}}, {{-1.05, -1.9}, {1.05, 1.9}}, nil, own_wreck("ert-battle-bus-wreck", "battle-bus"))
else
  vehicle("ert-battle-bus", "__base__/graphics/icons/car.png",
    layered("grubstake/hauler", {{"base", {"body", "glow"}}, {"anim", {"body"}}}), {{-0.8, -1.2}, {0.8, 1.2}}, {{-0.85, -1.45}, {0.85, 1.55}})
end
-- The quad cannon (GLA's): the buggy with Landing Party's flak module, four barrels; air first, ground at half.
vehicle("ert-quad-cannon", car.icon, buggy("flak"), {{-0.7, -0.9}, {0.7, 0.9}}, {{-0.8, -1.25}, {0.8, 1.25}})
vehicle("ert-ore-truck", "__base__/graphics/icons/iron-ore.png",
  layered("grubstake/hauler", {{"bed", {"shadow"}}, {"base", {"body", "glow"}}, {"anim", {"body"}}, {"bed", {"body", "glow"}}}),
  {{-0.8, -1.2}, {0.8, 1.2}}, {{-0.85, -1.45}, {0.85, 1.55}})
-- The prospector's wagon: its own render (tools/blender/gs_prospector.py: the mortar truck's chassis carrying a prairie
-- wagon's bed, canvas over hoops, the camp it unpacks into lashed on). It had stood in as the hauler without its bed,
-- the battle bus's own picture (the author, 2026-12-02: its last stand-ins).
vehicle("ert-prospector-wagon", "__base__/graphics/icons/car.png",
  own_layered("prospector-wagon", {{"hull", {"shadow", "body", "glow"}}, {"wheels", {"body"}}}),
  {{-0.8, -1.2}, {0.8, 1.2}}, {{-0.85, -1.45}, {0.85, 1.55}})
vehicle("ert-scorcher", tank.icon, crawler("scorcher"), {{-1, -1}, {1, 1}}, {{-1.1, -1.4}, {1.1, 1.4}}, 0.5, "tank-remnants", "flamethrower")
vehicle("ert-dozer", tank.icon, crawler("dozer"), {{-1, -1}, {1, 1}}, {{-1.1, -1.5}, {1.1, 1.8}}, 0.5, "tank-remnants", "melee")

-- Each Grubstake vehicle's own wreck (Landing Party's Blender wrecks, its units.lua `wreck`: a corpse of four facings):
-- they fell back on the vanilla car's and tank's (the author, 2026-11-29). The Engineer's vehicles wear vanilla hulls
-- and keep vanilla's remnants.
do
  local function wreck(name, sheet)
    local W = SHEETS[sheet]
    local c = table.deepcopy(data.raw.corpse["car-remnants"])
    c.name, c.localised_name = name, nil
    c.animation = {filename = "__landing-party-graphics__/graphics/" .. sheet .. "/body.png", width = W.width, height = W.height,
      direction_count = W.frames, line_length = W.line_length, scale = 0.5, shift = W.shift}
    data:extend({c})
    return name
  end
  local buggy_wreck = wreck("ert-buggy-wreck", "grubstake/buggy/wreck")
  local WRECKS = {["ert-buggy"] = buggy_wreck, ["ert-slug-buggy"] = buggy_wreck, ["ert-quad-cannon"] = buggy_wreck,
    ["ert-mortar-buggy"] = wreck("ert-mortar-truck-wreck", "grubstake/hauler/wreck"),
    ["ert-scorcher"] = wreck("ert-scorcher-wreck", "grubstake/crawler/wreck-scorcher"),
    ["ert-dozer"] = wreck("ert-dozer-wreck", "grubstake/crawler/wreck-dozer"),
    ["ert-ore-truck"] = wreck("ert-ore-truck-wreck", "grubstake/hauler/wreck")}
  for name, c in pairs(WRECKS) do
    local e = data.raw.car[name] or data.raw.unit[name]
    if e then e.corpse = c end
  end
end

-- Grubstake's armed vehicles with turrets that turn (2026-12-01; tools/blender/gs_buggy.py, gs_crawler.py, gs_hauler.py:
-- Landing Party's models re-rendered in its look, the weapon its own sheet at the entity's centre, where a car's turret
-- turns): the hull and its wheels or tracks (and the buggies' whip) as the car's animation, the weapon as its
-- turret_animation, turned by gunnery.lua toward its target as the Engineer's are. Their boxes, wrecks and Landing
-- Party's layered pictures above stay; those pictures are what they wear while mod/graphics/units/<key> is absent.
for _, n in ipairs({"ert-buggy", "ert-slug-buggy", "ert-quad-cannon", "ert-scorcher", "ert-mortar-buggy"}) do
  local key = n:gsub("^ert%-", "")
  local t = data.raw.car[n]
  if t and OWN[key .. "/hull"] and OWN[key .. "/turret"] then
    local parts = {{"hull", {"shadow", "body", "glow"}}, {OWN[key .. "/tracks"] and "tracks" or "wheels", {"body"}}}
    if OWN[key .. "/antenna"] then parts[#parts + 1] = {"antenna", {"body"}} end
    t.animation = own_layered(key, parts)
    t.turret_animation = own_layered(key, {{"turret", {"shadow", "body", "glow"}}})
  end
end
