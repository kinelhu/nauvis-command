-- What an AI force may know of itself: its own units, buildings, ledger and the map's derrick spots (known to all, as
-- C&C's AI knows its map). The AI's files read the world through this and scripts/ai/belief.lua alone (lint_oracle.sh).
local shared = require("shared")
local registry = require("scripts.registry")
local base = require("scripts.base")

local own = {}

function own.units(force)
  local out = {}
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "unit" and rec.e.force.name == force then out[#out + 1] = rec end
  end
  return out
end

function own.unit(force, id)
  local e, rec = registry.get(id)
  if e and e.force.name == force then return rec end
end

function own.order(force, id, spec)
  local rec = own.unit(force, id)
  -- (Not a man running from a crusher (scripts/scatter.lua): the AI's next look sent him back under its tracks.)
  if rec and rec.scatter and game.tick < rec.scatter.till then return false end
  if rec then return registry.order(id, spec) end
  return false
end

function own.buildings(force) return base.list(force) end

function own.home(force)
  for _, b in ipairs(base.list(force)) do
    local spec = shared.BUILD[b.name]
    if spec and spec.opens == "structures" then return b.e.position end
  end
end

-- The map's derricks: where they stand (known to all) and, for its own, that it holds them. (`id` is for orders only:
-- whether it is nil says whether a derrick stands, which the AI may know only of its own or by its belief.)
function own.derrick_spots(force)
  local out = {}
  for _, d in ipairs(storage.derricks.list) do
    out[#out + 1] = {n = d.n, x = d.pos.x, y = d.pos.y, mine = d.owner == force and d.id ~= nil, id = d.id, kind = d.kind or "derrick"}
  end
  return out
end


-- The map's lanes (a mission's word: the derricks in each lane), known to all.
function own.lanes(force)
  local out = {}
  for _, l in ipairs(storage.mission and storage.mission.lanes or {}) do out[#out + 1] = {x = l.x, y = l.y} end
  return out
end

-- Its income so far (everything earned, all sources), for the wave's size.
function own.earned(force)
  local b = storage.ledger[force]
  local n = 0
  for k, v in pairs(b and b.earned or {}) do if k ~= "refund" then n = n + v end end
  return n
end

return own
