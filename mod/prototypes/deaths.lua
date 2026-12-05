-- Death effects (the author, 2026-11-30): each infantry unit's double, <name>-burning, which scripts/deaths.lua sets
-- down where the man died, neutral, out of every fight, to stagger burning or stand shocked and then fall (its own
-- corpse and dying explosion). A fire sticker of its own for the flames, doing no damage and spreading none.
local shared = require("shared")

-- A body burnt or electrocuted (the author, 2026-12-04): the unit's own corpse copied, every picture layer but its
-- shadow tinted CHAR; the doubles leave it.
local CHAR = {0.3, 0.27, 0.25}
local function char(t)
  if type(t) ~= "table" then return end
  if (t.filename or t.filenames or t.stripes) and not t.draw_as_shadow then t.tint = CHAR end
  for _, v in pairs(t) do if type(v) == "table" then char(v) end end
end
local function charred(corpse)
  local c = corpse and data.raw.corpse[corpse]
  if not c then return nil end
  local name = corpse .. "-charred"
  if not data.raw.corpse[name] then
    local d = table.deepcopy(c)
    d.name = name
    d.hidden = true
    char(d.animation); char(d.animation_overlay); char(d.decay_animation); char(d.pictures)
    data:extend({d})
  end
  return name
end

for name, st in pairs(shared.STATS) do
  local u = data.raw.unit[name]
  if u and st.armour == "infantry" then
    local b = table.deepcopy(u)
    b.name = name .. "-burning"
    b.localised_name = {"entity-name." .. name}
    b.hidden = true
    b.max_health = 10000
    b.healing_per_tick = 0
    b.resistances = nil
    b.movement_speed = (u.movement_speed or 0.1) * 1.6
    b.selectable_in_game = false
    b.flags = b.flags or {}
    table.insert(b.flags, "not-on-map")
    table.insert(b.flags, "not-selectable-in-game")
    b.loot, b.minable, b.working_sound = nil, nil, nil
    b.attack_parameters = {type = "projectile", ammo_category = "melee", range = 0.5, cooldown = 1000000,
      animation = u.attack_parameters and u.attack_parameters.animation or u.run_animation,
      ammo_type = {action = {type = "direct", action_delivery = {type = "instant"}}}}
    b.ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = false}
    -- (A unit with its own render (roster.lua's own_infantry) leaves its burning and shocked
    -- sheets in ERT_OWN_DEATHS: the burning double flails on its burning sheet, and a shocked double of its own jerks
    -- on its shocked sheet. Without them one double serves both, on the unit's run, as before.)
    local own = ERT_OWN_DEATHS and ERT_OWN_DEATHS[name]
    if own and own.burning then
      b.run_animation = own.burning
      b.attack_parameters.animation = own.burning
    end
    -- (Its body charred: the burning and the shocked double alike.)
    b.corpse = charred(u.corpse) or u.corpse
    data:extend({b})
    if own and own.shocked then
      local z = table.deepcopy(b)
      z.name = name .. "-shocked"
      z.run_animation = own.shocked
      z.attack_parameters.animation = own.shocked
      data:extend({z})
    end
  end
end

local fx = table.deepcopy(data.raw.sticker["fire-sticker"])
fx.name = "ert-burn-fx"
fx.damage_per_tick = nil
fx.spread_fire_entity, fx.fire_spread_cooldown, fx.fire_spread_radius = nil, nil, nil
fx.duration_in_ticks = 200
fx.target_movement_modifier = 1
fx.hidden = true
data:extend({fx})

-- A man gibbed (scripts/deaths.lua): red blood thrown up and out hard, more than a crush's, its stain left. (The game's
-- huge blood burst is a biter's purple: the film showed purple men.)
do
  local g = table.deepcopy(data.raw.explosion["blood-explosion-big"])
  g.name = "ert-gib"
  -- (Its debris red, deeper than the crush's: the author. A small explosion under it threw grey bits; gone.)
  local RED = {r = 1, g = 0.12, b = 0.08, a = 1}
  g.created_effect.action_delivery.target_effects = {
    {type = "create-particle", repeat_count = 160, particle_name = "ert-blood-particle", initial_height = 0.4, tint = RED,
      speed_from_center = 0.16, speed_from_center_deviation = 0.08, initial_vertical_speed = 0.05,
      initial_vertical_speed_deviation = 0.03, offset_deviation = {{-0.4, -0.4}, {0.4, 0.4}}},
    {type = "create-particle", repeat_count = 60, particle_name = "ert-blood-particle", initial_height = 0.6, tint = RED,
      speed_from_center = 0.1, speed_from_center_deviation = 0.05, initial_vertical_speed = 0.1,
      initial_vertical_speed_deviation = 0.04, offset_deviation = {{-0.3, -0.3}, {0.3, 0.3}}},
    {type = "create-particle", repeat_count = 60, particle_name = "ert-blood-particle", initial_height = 0.2, tint = RED,
      speed_from_center = 0.05, speed_from_center_deviation = 0.04, initial_vertical_speed = 0.03,
      initial_vertical_speed_deviation = 0.02, offset_deviation = {{-0.6, -0.6}, {0.6, 0.6}}},
    {type = "create-entity", entity_name = "ert-blood-stain"},
  }
  g.hidden = true
  data:extend({g})
end

-- Kills that are not infantry (the author, 2026-12-01; scripts/deaths.lua): a wreck burning (a fire of its own: no
-- damage, no spread), a turret thrown off and spinning (the tank's turret sheet's first row, eight facings in turn,
-- flown as a stream's one particle), a drone falling in smoke to a crash.
do
  local f = table.deepcopy(data.raw.fire["fire-flame"])
  f.name = "ert-wreck-fire"
  f.damage_per_tick = {amount = 0, type = "fire"}
  f.maximum_spread_count, f.spread_delay, f.spread_delay_deviation = 0, 1000000, 0
  f.initial_lifetime, f.maximum_lifetime, f.lifetime_increase_by = 900, 1200, 0
  f.emissions_per_second, f.on_fuel_added_action, f.on_damage_tick_effect = nil, nil, nil
  f.hidden = true
  data:extend({f})

  local function flyer(name, particle, smoke, action, speed, g)
    local st = table.deepcopy(data.raw.stream["acid-stream-spitter-medium"])
    st.name = name
    st.particle = particle
    st.shadow, st.spine_animation = nil, nil
    st.oriented_particle = false
    st.particle_buffer_size = 4
    st.particle_spawn_interval, st.particle_spawn_timeout = 1, 1
    st.particle_loop_frame_count, st.particle_loop_exit_threshold = particle.frame_count or 1, 1
    st.particle_start_alpha, st.particle_end_alpha, st.particle_fade_out_duration = 1, 1, 1
    st.particle_alpha_per_part, st.particle_scale_per_part = 1, 1
    st.particle_horizontal_speed, st.particle_horizontal_speed_deviation = speed or 0.12, 0
    st.particle_vertical_acceleration = g or 0.006
    st.working_sound, st.initial_action = nil, nil
    st.smoke_sources = smoke
    st.progress_to_create_smoke = smoke and 0.01 or nil
    st.action = action
    st.hidden = true
    data:extend({st})
  end
  local land = {type = "direct", action_delivery = {type = "instant", target_effects = {
    {type = "create-entity", entity_name = "explosion"},
    {type = "create-entity", entity_name = "small-scorchmark-tintable", check_buildability = true}}}}
  local smoke = {{name = "smoke-fast", deviation = {0.15, 0.15}, frequency = 1, position = {0, 0}, starting_frame = 3,
    starting_frame_deviation = 5}}
  flyer("ert-turret-toss", {filename = "__base__/graphics/entity/tank/tank-turret.png", width = 179, height = 132,
    frame_count = 8, line_length = 8, scale = 0.45, animation_speed = 0.5, priority = "low"}, smoke, land)
  -- (Slower and lower than the turret's, on a longer way, a medium explosion where it lands: the author)
  -- (Its arc nearly flat: a stream bulges up, and from the drone's height a bulge read as climbing away, the film showed;
  -- flat, from its height to the ground, a dive. Its wreck laid where it lands.)
  local crash = {type = "direct", action_delivery = {type = "instant", target_effects = {
    {type = "create-entity", entity_name = "medium-explosion"},
    {type = "create-entity", entity_name = "small-scorchmark-tintable", check_buildability = true},
    {type = "create-entity", entity_name = "small-remnants"}}}}
  flyer("ert-drone-fall", {filename = "__base__/graphics/entity/acid-projectile/acid-projectile-head.png", width = 22, height = 84,
    frame_count = 1, line_length = 1, scale = 0.4, tint = {r = 0.25, g = 0.25, b = 0.25, a = 1}}, smoke, crash, 0.1, 0.0006)
end
