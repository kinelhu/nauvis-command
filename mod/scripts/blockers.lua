-- Blockers (data-final-fixes.lua's; DESIGN.md, Units that stall): a town building, ruin, hulk or capturable site is
-- made with its blocker, an invisible, indestructible box of its size on the layers units and hulls collide on, and the
-- obstacle itself off them. Made indestructible in the tick it is made, before any unit asks a way near it: the engine
-- fixes its picture of an obstacle at the first path asked there, and one made so later is still planned through.
-- The blocker goes when its obstacle does, however (on_object_destroyed: died, destroyed by script, cleared).
--   storage.blockers = {[registration number of the obstacle] = its blocker}
local shared = require("shared")

local blockers = {}

function blockers.init() storage.blockers = storage.blockers or {} end

-- Its blocker, made at its place (nothing for an entity with none).
function blockers.add(e)
  if not (e and e.valid) then return nil end
  local name = shared.BLOCKER_PREFIX .. e.name
  if not prototypes.entity[name] then return nil end
  local b = e.surface.create_entity{name = name, position = e.position, force = "neutral", create_build_effect_smoke = false}
  if not b then return nil end
  b.destructible, b.minable_flag = false, false
  storage.blockers = storage.blockers or {}
  storage.blockers[script.register_on_object_destroyed(e)] = b
  return b
end

function blockers.on_destroyed(ev)
  local list = storage.blockers
  local b = list and list[ev.registration_number]
  if not b then return end
  list[ev.registration_number] = nil
  if b.valid then b.destroy() end
end

-- How many stand (the tests').
function blockers.count()
  local n = 0
  for _, b in pairs(storage.blockers or {}) do if b.valid then n = n + 1 end end
  return n
end

return blockers
