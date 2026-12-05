-- Twins: what an enemy becomes while out of the player's sight (DESIGN.md, Fog of war). No graphics or effects, no
-- selection box (the engine draws a damaged entity's health bar on it), not selectable, not on the map, no corpse.
local shared = require("shared")
local EMPTY = "__core__/graphics/empty.png"
local BLANK = {filename = EMPTY, size = 1, direction_count = 1}

local function common(e)
  e.name = e.name .. shared.TWIN_SUFFIX
  e.hidden = true
  e.selectable_in_game = false
  e.selection_box = nil
  e.flags = e.flags or {}
  table.insert(e.flags, "not-on-map")
  table.insert(e.flags, "not-selectable-in-game")
  e.dying_explosion, e.corpse, e.damaged_trigger_effect, e.working_sound = nil, nil, nil, nil
  e.localised_name = {"entity-name." .. e.name:sub(1, -#shared.TWIN_SUFFIX - 1)}
  return e
end

-- What is seen of a shot goes; what it does stays. Effects that draw (entities, explosions, particles, smoke, sounds)
-- are dropped wherever they stand, and a projectile is a silent copy of itself (no picture, light, shadow or smoke).
local VISUAL = {["create-entity"] = true, ["create-explosion"] = true, ["create-particle"] = true,
  ["create-trivial-smoke"] = true, ["create-smoke"] = true, ["play-sound"] = true, ["create-sticker"] = false}
local function strip(x)
  if type(x) ~= "table" then return x end
  if x.type and VISUAL[x.type] then return nil end
  local out = {}
  local list = #x > 0
  for k, v in pairs(x) do
    if k ~= "source_effects" then
      local s = strip(v)
      if s ~= nil then
        if list and type(k) == "number" then out[#out + 1] = s else out[k] = s end
      end
    end
  end
  -- (An effects list left empty reads as an object to the loader, which then wants its "type".)
  for _, key in ipairs({"target_effects", "action"}) do
    if type(out[key]) == "table" and next(out[key]) == nil then out[key] = nil end
  end
  if out.type == "projectile" and out.projectile then
    local p = table.deepcopy(data.raw.projectile[out.projectile])
    p.name = p.name .. shared.TWIN_SUFFIX
    p.animation, p.shadow, p.smoke, p.light, p.rotatable = nil, nil, nil, nil, false
    p.action = strip(p.action)
    p.final_action = strip(p.final_action)
    p.hidden = true
    if not data.raw.projectile[p.name] then data:extend({p}) end
    out.projectile = p.name
  end
  return out
end

local function silent_attack(ap)
  local a = table.deepcopy(ap)
  a.animation = BLANK
  a.sound = nil
  a.ammo_type = strip(a.ammo_type) or {action = {type = "direct", action_delivery = {type = "instant"}}}
  return a
end

-- A building's memory: the picture the player keeps of it while it stands in fog (scripts/fog.lua), its own first
-- frame (its icon, `entity/<name>`, is not its picture: the first fog probe drew that).
local u = require("prototypes.util")
local function memory(name, ...)
  local layers = {}
  for _, g in ipairs({...}) do u.frame0(g, layers) end
  for _, l in ipairs(layers) do l.draw_as_glow, l.blend_mode = nil, nil end
  if #layers > 0 then data:extend({{type = "sprite", name = "ert-memory-" .. name, layers = layers}}) end
end

local BLANK_ROTATED = {filename = EMPTY, size = 1, direction_count = 1}
for name, kind in pairs(shared.HIDEABLE) do
  -- (A form made only with some settings, stand.lua's: no twin where there is no unit.)
  if kind == "unit" and data.raw.unit[name] then
    local un = common(table.deepcopy(data.raw.unit[name]))
    un.run_animation = BLANK
    un.attack_parameters = silent_attack(un.attack_parameters)
    un.walking_sound, un.dying_sound = nil, nil
    data:extend({un})
  elseif kind == "car" then
    -- (A car's twin: its body, nothing drawn; it collides as the car does, so a hidden hull is still a hull.)
    local c = common(table.deepcopy(data.raw.car[name]))
    local blank = {layers = {{filename = EMPTY, width = 1, height = 1, direction_count = 1, frame_count = 1}}}
    c.animation, c.turret_animation = blank, blank
    c.light_animation, c.light, c.water_reflection, c.stop_trigger = nil, nil, nil, nil
    data:extend({c})
  elseif kind == "building" then
    local b = data.raw["simple-entity-with-force"][name] or data.raw["ammo-turret"][name]
    if b.type == "ammo-turret" then
      memory(name, b.graphics_set and b.graphics_set.base_visualisation and b.graphics_set.base_visualisation.animation, b.folded_animation)
      local tw = common(table.deepcopy(b))
      for _, k in ipairs({"folded_animation", "preparing_animation", "prepared_animation", "attacking_animation",
          "ending_attack_animation", "folding_animation"}) do
        if tw[k] then tw[k] = BLANK_ROTATED end
      end
      tw.graphics_set = {}
      tw.attack_parameters = silent_attack(tw.attack_parameters)
      data:extend({tw})
    else
      memory(name, b.animations, b.picture)
      local tw = common(table.deepcopy(b))
      tw.animations, tw.picture = nil, {filename = EMPTY, size = 1}
      data:extend({tw})
    end
  end
end

-- The radar draws every side's units and buildings itself, in its side's colour (scripts/blips.lua): the engine's own
-- drawing of them (by prototype and friend or foe, never by force) taken off. Twins are off the map already.
for ty in pairs(defines.prototypes.entity) do
  for name, e in pairs(data.raw[ty] or {}) do
    if shared.on_radar(name) then
      e.flags = e.flags or {}
      local has = false
      for _, f in ipairs(e.flags) do if f == "not-on-map" then has = true end end
      if not has then table.insert(e.flags, "not-on-map") end
    end
  end
end

-- What the commander never clicks: ore, trees, rocks and cliffs are not selectable, so a right-click there is an order
-- to the ground and nothing else (in remote view it ran the engine's deconstruction over ore, the author heard it).
for _, kind in ipairs({"resource", "tree", "simple-entity", "cliff"}) do
  for _, e in pairs(data.raw[kind] or {}) do e.selectable_in_game = false end
end

-- Blockers (scripts/blockers.lua; DESIGN.md, Units that stall): the engine's unit pathfinder plans through what a unit
-- could destroy, and an engineer then presses against it for good, an armed man shoots his way through (probes
-- stallsite, skirmish 12345). A neutral obstacle that must stay destructible (a town building, a ruin, a hulk, a
-- capturable site) leaves the layers units and hulls collide on (player, is_object) and keeps the rest (object, water,
-- items: placement and a car's way still see it); its blocker, an indestructible box of its size made with it, carries
-- its whole mask, and the pathfinder goes round that.
do
  local cmu = require("collision-mask-util")
  local SITES = {}
  for name in pairs(shared.CAPTURE_SITE) do SITES[name] = true end
  local function blocked(p)
    if p.type == "simple-entity-with-force" then return p.name:find("^ert%-town%-") or p.name:find("^ert%-ruin%-") or SITES[p.name] end
    if p.type == "simple-entity" then return p.name:find("^ert%-hulk%-") end
  end
  local made = {}
  for _, ty in ipairs({"simple-entity-with-force", "simple-entity"}) do
    for name, p in pairs(data.raw[ty]) do
      if blocked(p) and p.collision_box then
        local mask = table.deepcopy(p.collision_mask or cmu.get_default_mask(p.type))
        made[#made + 1] = {
          type = "simple-entity", name = shared.BLOCKER_PREFIX .. name, hidden = true,
          icon = "__core__/graphics/empty.png", icon_size = 1,
          flags = {"placeable-neutral", "placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable",
            "not-selectable-in-game", "not-repairable"},
          selectable_in_game = false, max_health = 1, collision_box = table.deepcopy(p.collision_box), collision_mask = mask,
          picture = {filename = EMPTY, size = 1}, render_layer = "object",
        }
        local keep = table.deepcopy(mask)
        keep.layers.player, keep.layers.is_object = nil, nil
        p.collision_mask = keep
      end
    end
  end
  -- (A mission's base buildings that must stay destructible and never be chewed, Squatter's Rights' office: a blocker
  -- each, the building's own mask left whole, so the same buildings in every base are unchanged; shared.BLOCKED_BUILDINGS.)
  for _, name in ipairs(shared.BLOCKED_BUILDINGS) do
    local p = data.raw["simple-entity-with-force"][name]
    made[#made + 1] = {
      type = "simple-entity", name = shared.BLOCKER_PREFIX .. name, hidden = true,
      icon = "__core__/graphics/empty.png", icon_size = 1,
      flags = {"placeable-neutral", "placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable",
        "not-selectable-in-game", "not-repairable"},
      selectable_in_game = false, max_health = 1, collision_box = table.deepcopy(p.collision_box),
      collision_mask = table.deepcopy(p.collision_mask or cmu.get_default_mask(p.type)),
      picture = {filename = EMPTY, size = 1}, render_layer = "object",
    }
  end
  data:extend(made)
end
