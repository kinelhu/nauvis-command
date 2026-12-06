-- The idle units (the UI pass; Generals' "." key): I selects the player's next idle unit and centres the view on it, in
-- turn round them all; SHIFT + I goes back. Idle: a unit (not a building) with no order, or at its order's goal, not fighting; a harvester
-- when its round has nothing to do (trucks.lua's idle_since). (A garrisoned or carried unit has no entity: it is not in
-- the registry's list.)
--   storage.idle_at = {[player] = the last id selected}
local shared = require("shared")
local registry = require("scripts.registry")
local lines = require("scripts.lines")

local idle = {}

function idle.is(rec)
  if rec.kind ~= "unit" or not (rec.e and rec.e.valid) then return false end
  local s = rec.spec
  -- (A harvester on its round: idle only when the round has nothing to do. Taken off it: as any unit.)
  if shared.HARVESTERS[rec.base] and s and s.kind == "harvest" then return rec.harvest ~= nil and rec.harvest.idle_since ~= nil end
  if s and (s.kind == "attack" or s.kind == "capture" or s.kind == "harvest") then return false end
  if rec.queue and #rec.queue > 0 then return false end
  if s and lines.goal(rec) then return false end
  local c = rec.e.commandable
  if c and c.distraction_command then return false end
  return true
end

-- The force's idle units, by id.
function idle.list(force)
  local out = {}
  for _, rec in ipairs(registry.each()) do
    if rec.e.valid and rec.e.force.name == force and idle.is(rec) then out[#out + 1] = rec.id end
  end
  table.sort(out)
  return out
end

-- The next after the last selected (round again past the end), or with back the one before it (SHIFT + I); nil when
-- none is idle.
function idle.next(pi, select, look, back)
  local p = game.get_player(pi)
  local ids = idle.list(p.force.name)
  if #ids == 0 then return nil end
  storage.idle_at = storage.idle_at or {}
  local last, pick = storage.idle_at[pi], back and ids[#ids] or ids[1]
  if last and back then
    for i = #ids, 1, -1 do if ids[i] < last then pick = ids[i]; break end end
  elseif last then
    for _, id in ipairs(ids) do if id > last then pick = id; break end end
  end
  storage.idle_at[pi] = pick
  select(pi, {pick})
  local e = registry.get(pick)
  if e and look then look(p, e.position) end
  return pick
end

return idle
