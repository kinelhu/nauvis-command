-- C&C's crush (shared.CRUSH; the author, 2026-11-28). A vehicle is a body to infantry (shared.BODY's hull layer), so it
-- stops at a man's front instead of passing through him; a crusher under an order kills enemy infantry there. Each one
-- crushed: the blood burst with its crunch (ert-crush-blood), a stain left (ert-blood-stain, fading), the unit's own
-- death by the crusher (so its loss is counted, the killer known), no body; his side's men near the crusher scatter
-- (scripts/scatter.lua).
--   storage.crush = {n = {[force] = crushed by its crushers}, clean = {{pos, names, at}}: bodies to take up}
local shared = require("shared")
local registry = require("scripts.registry")
local upgrades = require("scripts.upgrades")
local scatter = require("scripts.scatter")

local crush = {}

function crush.init() storage.crush = storage.crush or {n = {}} end

local C = shared.CRUSH
local function crushable(rec) return rec and shared.STATS[rec.base] and shared.STATS[rec.base].armour == "infantry" end
crush.crushable = crushable

-- A crusher's front: along its facing (0 north, clockwise), C.lead past its hull's front edge (half its box's length).
local function front(e)
  local o = e.orientation * 2 * math.pi
  local p = e.position
  local b = e.prototype.collision_box
  local ahead = (b.right_bottom.y - b.left_top.y) / 2 + C.lead
  return {x = p.x + math.sin(o) * ahead, y = p.y - math.cos(o) * ahead}
end

function crush.under(victim, by)
  local s, p = victim.surface, victim.position
  s.create_entity{name = "ert-crush-blood", position = p}
  -- (A stain of four, by the unit's number: the same each run.)
  local stain = s.create_entity{name = "ert-blood-stain", position = p}
  if stain and stain.valid then stain.graphics_variation = 1 + (victim.unit_number or 0) % 4 end
  storage.crush.n[by.force.name] = (storage.crush.n[by.force.name] or 0) + 1
  -- Its tracks smear blood behind it a while (crush.tick).
  storage.crush.trail = storage.crush.trail or {}
  local id = registry.id(by)
  if id then storage.crush.trail[id] = {till = game.tick + C.trail, next = game.tick + C.trail_every} end
  -- (Its body by its own corpses' names: a man in his own figure lies as <name>-fall, which the names below missed, and
  -- the trailer showed a crushed man's body on the stain, the author, 2026-12-04)
  local names = {}
  for n in pairs(victim.prototype.corpses or {}) do names[#names + 1] = n end
  local force, at = victim.force, {x = p.x, y = p.y}
  victim.die(by.force, by)
  -- (The dead infantry's own remnants, the engine's small-remnants, read as scrap metal in the pool: the blood alone.)
  -- (And its body, Landing Party's: crushed, the pool alone.)
  for _, c in pairs(s.find_entities_filtered{position = p, radius = 0.8, type = "corpse"}) do
    if c.name == "small-remnants" or c.name:sub(-5) == "-body" then c.destroy() end
  end
  -- (Its own corpses taken up the next ticks too: one laid after the death's events is not there yet.)
  if #names > 0 and not (storage.off and storage.off.crushbody) then
    storage.crush.clean = storage.crush.clean or {}
    storage.crush.clean[#storage.crush.clean + 1] = {pos = at, names = names, at = game.tick}
  end
  -- Its side's men near the crusher dive away (scripts/scatter.lua).
  if by.valid then scatter.from(by, force, at) end
end

-- Crushed men's bodies taken up (crush.under), for CLEAN ticks after each death.
local CLEAN = 3
local function clean(tick)
  local l = storage.crush.clean
  if not (l and #l > 0) then return end
  local s = game.surfaces.nauvis
  for i = #l, 1, -1 do
    local x = l[i]
    for _, c in pairs(s.find_entities_filtered{type = "corpse", name = x.names, position = x.pos, radius = 1}) do c.destroy() end
    if tick - x.at >= CLEAN then table.remove(l, i) end
  end
end

local function smear(rec, tick)
  local t = storage.crush.trail and storage.crush.trail[rec.id]
  if not t then return end
  if tick > t.till or not rec.e.valid then storage.crush.trail[rec.id] = nil; return end
  local e = rec.e
  if tick >= t.next and math.abs(e.speed or 0) > 0.01 and not rec.hidden then
    t.next = tick + C.trail_every
    local o = e.orientation * 2 * math.pi
    local b = e.prototype.collision_box
    local back = (b.right_bottom.y - b.left_top.y) / 2 - 0.2
    -- (A smear under each track: half its width to either side of its middle, behind it.)
    local w = (b.right_bottom.x - b.left_top.x) / 2 - 0.3
    for _, side in ipairs({-1, 1}) do
      local q = {x = e.position.x - math.sin(o) * back + math.cos(o) * w * side, y = e.position.y + math.cos(o) * back + math.sin(o) * w * side}
      local m = e.surface.create_entity{name = "ert-blood-smear", position = q}
      if m and m.valid then m.graphics_variation = 1 + (tick + side) % 4 end
    end
  end
end

function crush.tick(tick)
  clean(tick)
  if tick % C.every ~= 0 then return end
  for _, rec in ipairs(registry.each_car()) do smear(rec, tick) end
  for _, rec in ipairs(registry.each_car()) do
    -- (Moving: under an order, or coasting on after one.)
    local moving = (rec.spec and rec.spec.kind ~= "hold") or math.abs(rec.e.speed or 0) > 0.02
    local ram = upgrades.unique(rec.e.force.name, "ram_bumpers")
    if rec.kind == "unit" and (C.crushers[rec.base] or (ram and ram.kinds[rec.base])) and moving then
      local e = rec.e
      local f = front(e)
      for _, v in pairs(e.surface.find_entities_filtered{position = f, radius = C.radius, type = "unit"}) do
        -- (Any force not its own nor a friend: is_enemy is false under a cease fire, and a cease fire stops guns, not
        -- treads.)
        if v.valid and v.force ~= e.force and not e.force.get_friend(v.force) and crushable(registry.rec(registry.id(v))) then
          crush.under(v, e)
        end
      end
    end
  end
end

return crush
