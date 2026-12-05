-- The wild (mission 3, Pact): nests that keep their biters on a ring round them and grow them back; raids the mission
-- sends; the pact, a cease fire both ways between the wild and a force while the mission says.
--   storage.wild = {force, nests = {{id, pos, biters = {ids}, grow_at}}, lost = {[force] = structures lost to the wild}}
-- A raid is a map script, as the consult says: it may make for the nearest building of a force the wild is at war
-- with. The oracle rule binds the opponent's AI, which still sees the biters only through its belief.
local shared = require("shared")
local registry = require("scripts.registry")
local base = require("scripts.base")
local fog = require("scripts.fog")

local wild = {}
local W = shared.WILD

function wild.init() end

local function state() storage.wild = storage.wild or {force = "wild", nests = {}, lost = {}}; return storage.wild end

local function spawn(n, at, spec)
  local s = game.surfaces.nauvis
  local w = state()
  local pos = s.find_non_colliding_position("ert-biter", at, 8, 0.5) or at
  local e = s.create_entity{name = fog.born_as(w.force, "ert-biter", pos), position = pos, force = w.force}
  if not e then return nil end
  local id = registry.add(e)
  registry.order(id, spec or {kind = "hold"})
  return id
end

-- A biter's spot on its nest's ring, the k-th of its guard.
local function ring_spot(nest, k)
  local a = (k - 1) / W.guard * 2 * math.pi
  return {x = nest.pos.x + W.ring * math.cos(a), y = nest.pos.y + W.ring * math.sin(a)}
end

function wild.add_nest(pos)
  local w = state()
  if not game.forces[w.force] then game.create_force(w.force) end
  local id = base.place(w.force, "ert-nest", pos)
  local nest = {id = id, pos = {x = pos.x or pos[1], y = pos.y or pos[2]}, biters = {}, grow_at = 0}
  w.nests[#w.nests + 1] = nest
  for k = 1, W.guard do nest.biters[k] = spawn(nest, ring_spot(nest, k)) end
  return #w.nests
end

function wild.nest_alive(i) local n = state().nests[i]; return n and registry.get(n.id) ~= nil end

-- The cease fire both ways between the wild and a force.
function wild.pact(force, on)
  local w = state()
  local a, b = game.forces[w.force], game.forces[force]
  a.set_cease_fire(b, on); b.set_cease_fire(a, on)
  w.pact = w.pact or {}
  w.pact[force] = on
end

-- The nearest building of a force to pos.
local function nearest(force, pos)
  local best, bd
  for _, b in ipairs(base.list(force)) do
    if b.e and b.e.valid then
      local q = b.e.position
      local d = (q.x - pos.x) ^ 2 + (q.y - pos.y) ^ 2
      if not bd or d < bd then best, bd = q, d end
    end
  end
  return best
end

-- n new biters from nest i make for the nearest building of `force`. Returns their ids.
function wild.raid(i, n, force)
  local nest = state().nests[i]
  if not nest or not registry.get(nest.id) then return {} end
  local target = nearest(force, nest.pos)
  if not target then return {} end
  local ids = {}
  for _ = 1, n do
    local id = spawn(nest, nest.pos, {kind = "attackmove", pos = {x = target.x, y = target.y}})
    if id then ids[#ids + 1] = id end
  end
  return ids
end

-- Each second: a nest's dead guards forgotten, one grown back each W.grow seconds, a guard strayed past its reach
-- walked back to its spot.
function wild.tick(tick)
  local w = storage.wild
  if not w or tick % 60 ~= 17 then return end
  for _, nest in ipairs(w.nests) do
    if registry.get(nest.id) then
      for k = 1, W.guard do
        local id = nest.biters[k]
        local e = id and registry.get(id)
        if not e then
          nest.biters[k] = nil
          if tick >= nest.grow_at then
            nest.biters[k] = spawn(nest, nest.pos, {kind = "move", pos = ring_spot(nest, k), radius = 2})
            nest.grow_at = tick + W.grow * 60
          end
        else
          local p = e.position
          if (p.x - nest.pos.x) ^ 2 + (p.y - nest.pos.y) ^ 2 > W.reach * W.reach then
            registry.order(id, {kind = "move", pos = ring_spot(nest, k), radius = 2})
          end
        end
      end
    end
  end
end

-- A structure of a force destroyed by the wild (the debrief's count).
function wild.on_died(e)
  local w = storage.wild
  if not w then return end
  local en = e.entity
  if en.valid and en.type ~= "unit" and e.force and e.force.name == w.force and en.force.name ~= w.force then
    w.lost[en.force.name] = (w.lost[en.force.name] or 0) + 1
  end
end

function wild.lost(force) local w = storage.wild; return w and w.lost[force] or 0 end

return wild
