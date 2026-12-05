-- Deploying (shared.DEPLOYS: the command truck into a forward post, the prospector's wagon into a tent camp): the
-- player's ALT + D (command.lua) and the AI's outposts (ai/military.lua) alike. A side with no headquarters standing
-- deploys its headquarters vehicle into its headquarters instead (shared.DEPLOYS_HQ: C&C's MCV, a skirmish's start).
local shared = require("shared")
local registry = require("scripts.registry")
local base = require("scripts.base")

local deploy = {}

-- Whether a side has a headquarters standing.
function deploy.has_hq(force)
  for _, b in ipairs(base.list(force)) do
    if shared.HEADQUARTERS[b.name] and b.e.valid then return true end
  end
  return false
end

-- What a vehicle of a side deploys into: its headquarters while the side has none, else its outpost.
function deploy.into(name, force)
  local hq = shared.DEPLOYS_HQ[name]
  if hq and force and not deploy.has_hq(force) then return hq end
  return shared.DEPLOYS[name]
end

-- Whether its building fits at a point (the ground and what stands there; no anchor: a deployable needs none).
function deploy.fits(name, pos, force)
  local into = deploy.into(name, force) or name
  return game.surfaces.nauvis.can_place_entity{name = into, position = pos, force = force}
end

-- One deployed where it stands: whether its building now stands (false: no room, the vehicle put back).
-- With `at`, there if it fits, else where it stands (the AI's: a vehicle stopped short of its spot sat there 11 minutes,
-- 8080).
function deploy.one(id, at)
  local e, rec = registry.get(id)
  local into = rec and e and e.valid and deploy.into(rec.base, e.force.name)
  if not (into and e and e.valid) then return false end
  local pos, force, s, was = e.position, e.force.name, e.surface, rec.base
  e.destroy()
  registry.forget_id(id)
  for _, q in ipairs({at or false, pos}) do
    if q and s.can_place_entity{name = into, position = q, force = force} then
      base.place(force, into, q)
      return true
    end
  end
  local t = s.create_entity{name = was, position = pos, force = force}
  if t then registry.add(t) end
  return false
end

return deploy
