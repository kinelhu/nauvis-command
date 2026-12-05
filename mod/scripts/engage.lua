-- An attack-move engages what it passes (the author, 2026-11-27, as in Landing Party). The engine's distraction while
-- walking only reaches a unit's vision, which is cut to its range and a tile (prototypes/units.lua, so that holding
-- units never lunge): three enemies holding 20 tiles off a squad's line were walked past, scenario engage side=20.
-- Every EVERY ticks, a unit on an attack-move with no fight in hand takes on the nearest enemy within its range and
-- REACH, never past its own sight (the AI's units too: it sees what it engages), as a distraction, so its attack-move
-- goes on once the fight is done.
local shared = require("shared")
local registry = require("scripts.registry")

local engage = {}

local EVERY = 20
local REACH = 10   -- (8 with the trooper at 14; 10 with it at 12, the balance night: its 22 kept)

local range_of = {}
local function range(name)
  local r = range_of[name]
  if not r then
    local ap = prototypes.entity[name].attack_parameters
    r = ap and ap.range or 0
    range_of[name] = r
  end
  return r
end

-- Target choice by warhead (the units consult, item 3): the engine shoots the nearest, and a rocket trooper spent its
-- rockets on the infantry beside a tank. A unit in a fight whose warhead does clearly more (BETTER, of
-- shared.WARHEAD's shares) against another enemy in its range turns its fire there. Cars choose their own
-- (scripts/gunnery.lua).
local BETTER = 0.3
local function share(by, e)
  local id = registry.id(e)
  local rec = id and registry.rec(id)
  local st = rec and shared.STATS[rec.base]
  return st and by[st.armour] or 0, rec
end
local function enemies_of(force)
  local out = {}
  -- (Never the neutral force: its derricks and sites read as enemies and were shot down, 2026-11-30.)
  for _, f in pairs(game.forces) do if f ~= force and f.name ~= "neutral" and force.is_enemy(f) then out[#out + 1] = f end end
  return out
end
-- Whether an entity is a flier (shared.AIR), by its registry record.
local function flier(t)
  local id = registry.id(t)
  local r = id and registry.rec(id)
  return r and shared.AIR[r.base] or false
end
-- The nearest enemy on the ground within r (a ground-only gun's choice: it cannot hit a flier).
local function nearest_ground(e, r)
  local best, bd
  for _, t in pairs(e.surface.find_entities_filtered{position = e.position, radius = r, force = enemies_of(e.force)}) do
    if t.valid and t.is_entity_with_health and registry.id(t) and not flier(t) then
      local d = (t.position.x - e.position.x) ^ 2 + (t.position.y - e.position.y) ^ 2
      if not bd or d < bd then best, bd = t, d end
    end
  end
  return best
end
local function refocus(rec)
  local e = rec.e
  local c = e.commandable
  local dc = c and c.distraction_command
  local cur = dc and dc.target
  if not (cur and cur.valid) then return end
  -- (A ground-only gun on a flier: onto the nearest enemy on the ground, or back to its order. The engine aimed it at
  -- the drone and wasted its shot, and the player read "drones are strong", the fun consult.)
  if shared.GROUND_ONLY[rec.base] and flier(cur) then
    local g = nearest_ground(e, range(e.name) + REACH)
    if g then
      c.set_distraction_command{type = defines.command.attack, target = g, distraction = defines.distraction.by_enemy}
    elseif rec.spec then
      registry.order(rec.id, rec.spec)
    end
    engage.off_air = (engage.off_air or 0) + 1
    return
  end
  local st = shared.STATS[rec.base]
  local by = st and shared.WARHEAD[st.warhead]
  if not by then return end
  local now = share(by, cur)
  local best, bs = nil, now + BETTER
  local r = range(e.name) + 1
  for _, t in pairs(e.surface.find_entities_filtered{position = e.position, radius = r, force = enemies_of(e.force)}) do
    if t.valid and t ~= cur and t.is_entity_with_health then
      local sh, trec = share(by, t)
      if trec and sh >= bs then best, bs = t, sh end
    end
  end
  if best then
    c.set_distraction_command{type = defines.command.attack, target = best, distraction = defines.distraction.by_enemy}
    engage.refocused = (engage.refocused or 0) + 1
  end
end

-- Whether a unit stands at its order's end: a hold or a guard, no order, or a walk arrived.
local function standing(rec)
  local s = rec.spec
  if not s or s.kind == "hold" or s.kind == "guard" then return true end
  if (s.kind == "move" or s.kind == "attackmove") and s.pos then
    local p = rec.e.position
    return (p.x - s.pos.x) ^ 2 + (p.y - s.pos.y) ^ 2 <= ((s.radius or 1) + 1.5) ^ 2
  end
  return false
end

function engage.tick(tick, recs)
  if tick % EVERY ~= 0 then return end
  for _, rec in ipairs(recs) do
    if rec.kind == "unit" and rec.mover ~= "car" and rec.e.valid and not shared.UNARMED[rec.base] then refocus(rec) end
  end
  for _, rec in ipairs(recs) do
    local spec = rec.spec
    if spec and spec.kind == "attackmove" and rec.kind == "unit" and not shared.UNARMED[rec.base] and rec.e.valid then
      local c = rec.e.commandable
      if c and not c.distraction_command then
        local r = math.min(range(rec.e.name) + REACH, rec.sight or math.huge)
        local foe = rec.e.surface.find_nearest_enemy{position = rec.e.position, max_distance = r, force = rec.e.force}
        if foe and foe.force.name == "neutral" then foe = nil end
        if foe and shared.GROUND_ONLY[rec.base] and flier(foe) then foe = nearest_ground(rec.e, r) end
        if foe then
          c.set_distraction_command{type = defines.command.attack, target = foe, distraction = defines.distraction.by_enemy}
        end
      end
    -- (Not a man running from a crusher (scripts/scatter.lua): 2 tiles short of his point he read as arrived, stopped
    -- to fire at the tank and was run down, scenario scatter.)
    elseif rec.kind == "unit" and rec.mover ~= "car" and rec.e.valid and not shared.UNARMED[rec.base] and rec.stance ~= "hold_fire"
        and not rec.scatter and standing(rec) then
      -- (Standing: the engine takes its first enemy in range and none after; a trooper holding before twelve shotgun
      -- hands in its range killed one and stood, scenario dps, 2026-11-29. The nearest in its own range, no further.)
      local c = rec.e.commandable
      if c and not c.distraction_command then
        local r = math.min(range(rec.e.name), rec.sight or math.huge)
        local foe = rec.e.surface.find_nearest_enemy{position = rec.e.position, max_distance = r, force = rec.e.force}
        if foe and foe.force.name == "neutral" then foe = nil end
        if foe and shared.GROUND_ONLY[rec.base] and flier(foe) then foe = nearest_ground(rec.e, r) end
        if foe then
          c.set_distraction_command{type = defines.command.attack, target = foe, distraction = defines.distraction.by_enemy}
          engage.standing = (engage.standing or 0) + 1
        end
      end
    end
  end
end

return engage
