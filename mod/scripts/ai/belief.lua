-- The AI's belief (DESIGN.md, The opponent's AI, layer 1): what an AI force believes of its enemies, written only from
-- what it sees (scripts/sight.lua). It is the only module of the AI that reads enemy entities; the other layers read it.
--   units: each enemy unit once seen, keyed by its registry id: its kind, where and when last seen. Its weight halves
--     for each shared.AI.unseen_half_life seconds unseen; it goes when seen dead, or when its weight is past caring.
--     (A unit is never dropped for not being where it was seen: it walked on, it did not vanish.)
--   structures: each enemy building once seen, until its spot is seen empty.
--   derricks: each derrick's owner as last seen (their places are the map's, known to all).
-- Every read of an enemy entity is counted, inside sight and outside: outside is the oracle, asserted zero.
--   storage.belief[force] = {units = {[id] = u}, structures = {[id] = s}, derricks = {[n] = {owner, seen}}, reads, peeks}
local shared = require("shared")
local registry = require("scripts.registry")
local sight = require("scripts.sight")
local derricks = require("scripts.derricks")
local powers = require("scripts.powers")

local belief = {}

local EVERY = 60
local FORGET = 0.05   -- a unit's weight below which it is no longer believed in
belief.CELL = shared.AI.cell

function belief.init() storage.belief = storage.belief or {} end

-- An AI force starts believing (control.lua, or a mission, names its AI forces).
function belief.add_force(force)
  storage.belief[force] = storage.belief[force] or {units = {}, structures = {}, derricks = {}, reads = 0, peeks = 0}
end

local function enemy_of(force, other)
  local F = game.forces[force]
  return other ~= F and other.name ~= "neutral" and not F.get_friend(other) and not F.get_cease_fire(other)
end

local function value_of(name)
  local spec = shared.BUILD[name]
  local pr = spec and shared.PRICE[spec.price]
  return pr and pr.cost or 0
end
belief.value_of = value_of

-- The one read of an enemy entity: counted; outside the force's sight, a peek. (Only belief.update reads, after its
-- check of sight, so peeks stay 0; the check lives here so a break of it shows.)
local function read(b, force, rec)
  b.reads = b.reads + 1
  local p = rec.e.position
  if not sight.visible(force, p.x, p.y) then b.peeks = b.peeks + 1 end
  return p, rec.base, rec.kind
end

function belief.update(tick, recs)
  if tick % EVERY ~= 0 then return end
  for force, b in pairs(storage.belief) do
    -- What it sees now.
    local seen_now = {}
    for _, rec in ipairs(recs) do
      if rec.e.valid and not shared.CAPTURE_SITE[rec.base] and enemy_of(force, rec.e.force) then
        local q = rec.e.position
        if sight.visible(force, q.x, q.y) then
          local p, base, kind = read(b, force, rec)
          seen_now[rec.id] = true
          if kind == "unit" then
            b.units[rec.id] = {kind = base, x = p.x, y = p.y, seen = tick, force = rec.e.force.name}
          else
            b.structures[rec.id] = {kind = base, x = p.x, y = p.y, seen = tick, force = rec.e.force.name}
          end
        end
      end
    end
    -- Structures whose spot it sees, not seen there: gone.
    for id, s in pairs(b.structures) do
      if not seen_now[id] and sight.visible(force, s.x, s.y) then b.structures[id] = nil end
    end
    -- Units past caring.
    for id, u in pairs(b.units) do
      if belief.weight(u, tick) < FORGET then b.units[id] = nil end
    end
    -- The towns' buildings (garrisons): who holds each where it sees it, and its seats.
    b.towns = b.towns or {}
    for un, e in pairs(storage.town_buildings or {}) do
      if not e.valid then b.towns[un] = nil
      elseif sight.visible(force, e.position.x, e.position.y) then
        local held = e.force.name ~= "neutral" and e.force.name or nil
        b.towns[un] = {x = e.position.x, y = e.position.y, seats = shared.GARRISON.seats[e.name] or 0, holder = held, seen = tick,
          half = math.max(e.prototype.collision_box.right_bottom.x, e.prototype.collision_box.right_bottom.y)}
      end
    end
    -- Derricks: their owners where it sees them.
    for _, d in ipairs(storage.derricks.list) do
      if sight.visible(force, d.pos.x, d.pos.y) then
        b.derricks[d.n] = {owner = d.id and d.owner or nil, dead = d.id == nil, seen = tick, x = d.pos.x, y = d.pos.y}
      end
    end
  end
end

-- A death it saw: the unit or structure is no longer believed in. (A death out of its sight leaves the belief to fade.)
function belief.on_died(e)
  local id = registry.id(e)
  if not id then return end
  local p = e.position
  for force, b in pairs(storage.belief) do
    if sight.visible(force, p.x, p.y) then b.units[id] = nil; b.structures[id] = nil end
  end
end

function belief.weight(u, tick)
  return 0.5 ^ (((tick or game.tick) - u.seen) / 60 / shared.AI.unseen_half_life)
end

-- What the other layers read.
function belief.of(force) return storage.belief[force] end

-- The believed enemy value (credits, weighted) within r tiles of (x, y).
-- Its believed strength round a point split in two: its units' worth and its structures' (the defences a wave must
-- break, which some warheads break better).
-- (Only a structure that shoots is defence: every building's price counted, a base of a command post, generators and
-- a barracks read as 14,000 "defended", and pushes of 12,000 held against a few turrets, the dissected games of
-- 2026-11-30.)
local function shoots(kind) local st = shared.STATS[kind]; return st and st.warhead ~= nil end
-- A town building it saw held by another side: its seats full of riflemen, GARRISON_MAN a seat (it cannot see who sits
-- inside). (Counted as nothing, its waves went at derricks "defended by 0" by a garrisoned medbay and depot and lost
-- 600 and 1,700, valley 99 dissected.)
local GARRISON_MAN = 150
local function towns_in(b, force, x, y, r2)
  local v = 0
  for _, t in pairs(b.towns or {}) do
    if t.holder and t.holder ~= force and (t.x - x) ^ 2 + (t.y - y) ^ 2 <= r2 then v = v + t.seats * GARRISON_MAN end
  end
  return v
end
function belief.strength_split(force, x, y, r)
  local b = storage.belief[force]
  if not b then return 0, 0 end
  local tick, r2, u, s = game.tick, r * r, 0, 0
  for _, x1 in pairs(b.units) do
    if (x1.x - x) ^ 2 + (x1.y - y) ^ 2 <= r2 then u = u + value_of(x1.kind) * belief.weight(x1, tick) end
  end
  for _, x1 in pairs(b.structures) do
    if shoots(x1.kind) and (x1.x - x) ^ 2 + (x1.y - y) ^ 2 <= r2 then s = s + value_of(x1.kind) end
  end
  return u, s + towns_in(b, force, x, y, r2)
end

-- How much of the enemy's believed worth is in defences (turrets, cannons: structures with a weapon), 0 to 1.
-- The share of the enemy's believed unit worth that flies (its answer: anti-air, economy.lua).
function belief.air_share(force)
  local b = storage.belief[force]
  if not b then return 0 end
  local a, all = 0, 0
  for _, u in pairs(b.units) do
    local v = value_of(u.kind) * belief.weight(u)
    all = all + v
    if shared.AIR[u.kind] then a = a + v end
  end
  return all > 0 and a / all or 0
end

function belief.defence_share(force)
  local b = storage.belief[force]
  if not b then return 0 end
  local d, all = 0, 0
  for _, u in pairs(b.units) do all = all + value_of(u.kind) * belief.weight(u) end
  for _, s in pairs(b.structures) do
    local st = shared.STATS[s.kind]
    if st and st.warhead then d = d + value_of(s.kind) end
    all = all + (st and st.warhead and value_of(s.kind) or 0)
  end
  return all > 0 and d / all or 0
end

-- An enemy's orbital strike ringed where the force sees (the ring is shown to every side that sees its point: a fair
-- warning, in the currency of reaction time).
function belief.rings(force)
  local out = {}
  for _, st in ipairs(powers.rings()) do
    if st.force ~= force and sight.visible(force, st.x, st.y) then out[#out + 1] = {n = st.n, x = st.x, y = st.y} end
  end
  return out
end

function belief.strength(force, x, y, r)
  local b = storage.belief[force]
  if not b then return 0 end
  local tick, r2, v = game.tick, r * r, 0
  for _, u in pairs(b.units) do
    if (u.x - x) ^ 2 + (u.y - y) ^ 2 <= r2 then v = v + value_of(u.kind) * belief.weight(u, tick) end
  end
  for _, s in pairs(b.structures) do
    if shoots(s.kind) and (s.x - x) ^ 2 + (s.y - y) ^ 2 <= r2 then v = v + value_of(s.kind) end
  end
  return v + towns_in(b, force, x, y, r2)
end

-- Its picture in cells of shared.AI.cell tiles: {[key] = {cx, cy, units, value}} (the panel draws it).
function belief.cells(force)
  local b = storage.belief[force]
  local out = {}
  if not b then return out end
  local C, tick = belief.CELL, game.tick
  local function add(x, y, v, n)
    local cx, cy = math.floor(x / C), math.floor(y / C)
    local k = cx * 100000 + cy
    local c = out[k]
    if not c then c = {cx = cx, cy = cy, units = 0, value = 0}; out[k] = c end
    c.units, c.value = c.units + n, c.value + v
  end
  for _, u in pairs(b.units) do local w = belief.weight(u, tick); add(u.x, u.y, value_of(u.kind) * w, w) end
  for _, s in pairs(b.structures) do add(s.x, s.y, value_of(s.kind), 0) end
  return out
end

return belief
