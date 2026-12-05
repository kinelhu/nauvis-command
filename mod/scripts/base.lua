-- Each side's buildings: power, the build-reach rule, placement, and the gun turret's endless ammunition.
--   storage.base[force name] = {[registry id] = prototype name}
local shared = require("shared")
local registry = require("scripts.registry")
local fog = require("scripts.fog")
local ledger = require("scripts.ledger")
local ore = require("scripts.ore")
-- (Each building's visible body, tools/building_bodies.py's: base.roof_clear.)
local BODIES = require("graphics.buildings.bodies")

local base = {}

function base.init() storage.base = storage.base or {} end

local function of(force)
  local b = storage.base[force]
  if not b then b = {}; storage.base[force] = b end
  return b
end

-- (By its base name: a hidden twin, `<name>-hid`, is still its building.)
function base.add(e)
  local id = registry.add(e)
  of(e.force.name)[id] = registry.rec(id).base
  return id
end

-- The force's live buildings: {{id, e, name}}, the dead dropped.
function base.list(force)
  local out = {}
  local b = of(force)
  for id, name in pairs(b) do
    local e = registry.get(id)
    if e then out[#out + 1] = {id = id, e = e, name = name} else b[id] = nil end
  end
  table.sort(out, function(a, c) return a.id < c.id end)
  return out
end

function base.count(force, name)
  local n = 0
  for _, b in ipairs(base.list(force)) do if b.name == name then n = n + 1 end end
  return n
end

-- Supply and draw; low when the draw is more than the supply.
function base.power(force)
  local supply, draw = 0, 0
  for _, b in ipairs(base.list(force)) do
    local spec = shared.BUILD[b.name]
    -- (Shut down by an EMP or sabotage: no power from it.)
    if spec then supply = supply + (registry.off(b.id) and 0 or (spec.supply or 0)); draw = draw + (spec.draw or 0) end
  end
  return supply, draw, draw > supply
end

-- Whether the force may put `name` at pos: free ground, and within shared.BUILD_REACH of one of its buildings (a turret
-- or a wall is no anchor). Returns ok, and why not.
local function box_of(name, pos)
  local cb = prototypes.entity[name].collision_box
  return pos.x + cb.left_top.x, pos.y + cb.left_top.y, pos.x + cb.right_bottom.x, pos.y + cb.right_bottom.y
end
local function gap(ax0, ay0, ax1, ay1, bx0, by0, bx1, by1)
  local dx = math.max(0, bx0 - ax1, ax0 - bx1)
  local dy = math.max(0, by0 - ay1, ay0 - by1)
  return math.max(dx, dy)
end
-- Whether `name` at pos keeps its roof off its side's buildings and theirs off it (the author's play test, 2026-12-05):
-- the building further south is drawn on top, so its body (BODIES, its picture's visible part) must not reach the
-- ground (collision box) of one further north. For what the game lays and the AI places; a player's own placing is the
-- player's.
function base.roof_clear(force, name, pos)
  local mine = BODIES[name]
  local ax0, ay0, ax1, ay1 = box_of(name, pos)
  local PAD = 0.1
  local function cross(x0, y0, x1, y1, X0, Y0, X1, Y1) return x0 < X1 - PAD and X0 < x1 - PAD and y0 < Y1 - PAD and Y0 < y1 - PAD end
  for _, b in ipairs(base.list(force)) do
    if b.e.valid then
      local q = b.e.position
      if q.y < pos.y and mine then
        local bx0, by0, bx1, by1 = box_of(b.name, q)
        if cross(pos.x + mine[1], pos.y + mine[2], pos.x + mine[3], pos.y + mine[4], bx0, by0, bx1, by1) then return false end
      elseif q.y > pos.y and BODIES[b.name] then
        local o = BODIES[b.name]
        if cross(q.x + o[1], q.y + o[2], q.x + o[3], q.y + o[4], ax0, ay0, ax1, ay1) then return false end
      end
    end
  end
  return true
end

-- Where its entities go: one at pos, or a block of n by n tiles from the tile under pos (walls: shared.BUILD's block).
function base.cells(name, pos)
  local n = shared.BUILD[name] and shared.BUILD[name].block
  if not n then return {pos} end
  local x0, y0 = math.floor(pos.x), math.floor(pos.y)
  local out = {}
  for i = 0, n - 1 do for j = 0, n - 1 do out[#out + 1] = {x = x0 + i + 0.5, y = y0 + j + 0.5} end end
  return out
end

-- Whether pos lies within a base's reach of the force, widened by extra (an anchor building's box grown by its reach).
function base.near_anchor(force, pos, extra)
  for _, b in ipairs(base.list(force)) do
    if not shared.NOT_ANCHORS[b.name] and b.e.valid then
      local bx0, by0, bx1, by1 = box_of(b.name, b.e.position)
      if gap(pos.x, pos.y, pos.x, pos.y, bx0, by0, bx1, by1) <= (shared.ANCHOR_REACH[b.name] or shared.BUILD_REACH) + (extra or 0) then return true end
    end
  end
  return false
end

function base.can_place(force, name, pos)
  local s = game.surfaces.nauvis
  local cells = base.cells(name, pos)
  for _, c in ipairs(cells) do
    if not s.can_place_entity{name = name, position = c, force = force} then return false, "blocked" end
  end
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, c in ipairs(cells) do
    local a, b, c2, d = box_of(name, c)
    x0, y0, x1, y1 = math.min(x0, a), math.min(y0, b), math.max(x1, c2), math.max(y1, d)
  end
  for _, b in ipairs(base.list(force)) do
    if not shared.NOT_ANCHORS[b.name] then
      local p = b.e.position
      local bx0, by0, bx1, by1 = box_of(b.name, p)
      if gap(x0, y0, x1, y1, bx0, by0, bx1, by1) <= (shared.ANCHOR_REACH[b.name] or shared.BUILD_REACH) then return true end
    end
  end
  -- (A refinery stood by any ore field until 2026-11-30; now in a base's reach as any building, C&C's rule: the author.
  -- A far field is mined from a deployed post or camp beside it, or by harvesters driving from home.)
  -- (Walls, then every defence, in a base's reach alone, 2026-12-05: a derrick ringed with walls blocked every capture,
  -- and a turret on a derrick by the enemy's door held its base in; the author. A defence went by a held derrick,
  -- within 3, and by a refinery till then; a refinery is an anchor as any building.)
  return false, "too-far"
end

local AMMO = {["ert-gun-turret"] = "ert-turret-rounds", ["ert-flak-turret"] = "ert-flak-burst", ["ert-scrap-cannon"] = "ert-scrap-shell", ["ert-tesla-coil"] = "ert-coil-charge",
  ["ert-shotgun-nest"] = "ert-nest-shells"}
local function load(b)
  local ammo = AMMO[b.name]
  if not ammo then return end
  local n = b.e.get_item_count(ammo)
  if n < 10 then b.e.insert{name = ammo, count = 20 - n} end
end
-- The building put down (no checks: base.can_place first), registered: its id and entity (a block's first).
function base.place(force, name, pos)
  local first, fe
  for _, c in ipairs(base.cells(name, pos)) do
    local as = fog.born_as(force, name, c)
    local e = game.surfaces.nauvis.create_entity{name = as, position = c, force = force, create_build_effect_smoke = as == name}
    if e then
      local id = base.add(e)
      first, fe = first or id, fe or e
      -- (A turret put down is loaded at once, not at the next 5 s top-up.)
      if e.type == "ammo-turret" then load({e = e, name = name}) end
    end
  end
  if first and base.on_placed then base.on_placed(force, name, pos, first) end
  return first, fe
end
base.on_placed = nil

-- Low power shown where it bites (the author, 2026-11-27): a blinking unplugged icon over each building that draws,
-- while its force is short. Checked each second.
--   storage.base_low[force] = {[registry id] = render object}
-- Each second, every headquarters standing pays its side shared.HQ_INCOME.
function base.hq_income(tick)
  if tick % 60 ~= 30 or not storage.base or (storage.off and storage.off.hq) then return end
  for force in pairs(storage.base) do
    for _, b in ipairs(base.list(force)) do
      if shared.HEADQUARTERS[b.name] and b.e.valid then ledger.add(force, shared.HQ_INCOME, "headquarters"); break end
    end
  end
end

function base.low_icons(tick)
  if tick % 60 ~= 30 then return end
  storage.base_low = storage.base_low or {}
  for force in pairs(storage.base) do
    local icons = storage.base_low[force] or {}
    storage.base_low[force] = icons
    local _, _, low = base.power(force)
    local keep = {}
    if low then
      for _, b in ipairs(base.list(force)) do
        local spec = shared.BUILD[b.name]
        if spec and (spec.draw or 0) > 0 then
          keep[b.id] = true
          if not (icons[b.id] and icons[b.id].valid) then
            icons[b.id] = rendering.draw_sprite{sprite = "utility/electricity_icon_unplugged", target = b.e, surface = b.e.surface,
              forces = {force}, x_scale = 1.2, y_scale = 1.2, blink_interval = 30, render_layer = "entity-info-icon-above"}
          end
        end
      end
    end
    for id, o in pairs(icons) do
      if not keep[id] then if o.valid then o.destroy() end; icons[id] = nil end
    end
  end
end

-- Each 5 s: every gun turret topped up (the Engineer's need no ammunition: DESIGN.md, factions).
function base.tick(tick)
  if tick % 60 ~= 0 then return end
  for force in pairs(storage.base) do
    local _, _, low = base.power(force)
    for _, b in ipairs(base.list(force)) do
      if b.e.type == "ammo-turret" then
        if tick % 300 == 0 then load(b) end
        -- (A powered turret dark under low power: cut Grubstake's shacks and its scrap cannons fall silent;
        -- disabled_by_script, as `active` is read only in 2.1.) Its dark shown to every side, a blinking unplugged
        -- icon: a rebuilt cannon stood dark among the player's units, full health and silent, and read as a dead turret
        -- that would not go (the author, 2026-11-27).
        if shared.POWERED_TURRETS[b.name] then
          b.e.disabled_by_script = low
          storage.base_dark = storage.base_dark or {}
          local icon = storage.base_dark[b.id]
          -- (Never over a hidden twin: an icon in the fog would give the turret away.)
          local shown = low and not registry.rec(b.id).hidden
          if shown and not (icon and icon.valid) then
            storage.base_dark[b.id] = rendering.draw_sprite{sprite = "utility/electricity_icon_unplugged", target = b.e,
              surface = b.e.surface, x_scale = 1.2, y_scale = 1.2, blink_interval = 30, render_layer = "entity-info-icon-above"}
          elseif not shown and icon then
            if icon.valid then icon.destroy() end
            storage.base_dark[b.id] = nil
          end
        end
      end
    end
  end
end
-- A turret swapped (fog) is a new entity, its magazine empty: loaded at once.
function base.on_swap(rec)
  if rec.e.valid and rec.e.type == "ammo-turret" then load({e = rec.e, name = rec.base}) end
end

return base
