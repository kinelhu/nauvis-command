-- Stances and patrol (the mechanics consult's item 8; the units consult's 5 and 8). A unit's stance (rec.stance):
--   guard (nil, the default): it holds its slot and fires at what enters its range (orders.lua's stop); shot by an
--     enemy it sees beyond its own range, it goes for that one on the same leash, then back (C&C's guard: return fire;
--     the arena, 2026-11-29: three scorchers stood at their goal while 28 troopers shot them from 14, out of their 8);
--   aggressive: it chases what its side sees within LEASH of its slot, then goes back (Landing Party's leash, to the
--     slot, not to home);
--   hold_fire: it does not shoot (orders.lua builds its orders as an unarmed unit's; the car gunnery skips it).
-- Patrol (rec.patrol): attack-moves between two points, the leg swapped on arrival; any other order ends it.
local shared = require("shared")
local registry = require("scripts.registry")
local sight = require("scripts.sight")

local stances = {}

local LEASH, BACK = 12, 15

local function d2(a, b) return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 end

-- Whether a unit stands idle at its order's end (a hold, or a walk arrived).
local function idle(rec)
  local s = rec.spec
  if not s or s.kind == "hold" or s.kind == "guard" then return true end
  if (s.kind == "move" or s.kind == "attackmove") and s.pos then return d2(rec.e.position, s.pos) <= ((s.radius or 1) + 1.5) ^ 2 end
  return false
end

function stances.set(rec, stance)
  rec.stance = stance ~= "guard" and stance or nil
  rec.chase, rec.slot = nil, nil
  -- (Given again, so hold fire's undistracted orders take hold now.)
  if rec.spec then registry.order(rec.id, rec.spec) end
end

function stances.patrol(rec, to)
  local p = rec.e.position
  rec.patrol = {a = {x = p.x, y = p.y}, b = {x = to.x, y = to.y}, leg = "b", passes = {a = 0, b = 0}}
  registry.order(rec.id, {kind = "attackmove", pos = rec.patrol.b, radius = 2, patrol = true})
end

local function enemies_of(force)
  local out = {}
  for _, f in pairs(game.forces) do
    if f ~= force and f.name ~= "neutral" and not force.get_friend(f) and not force.get_cease_fire(f) then out[#out + 1] = f end
  end
  return out
end

-- A unit's hit (control.lua's on_entity_damaged): its attacker kept a moment, for the guard's return fire.
local RETURN = 90   -- ticks a hit is answered for
function stances.on_hit(ev)
  local en, c = ev.entity, ev.cause
  if not (c and c.valid and en.valid) or c.force == en.force then return end
  -- (Not across a cease-fire: an attack order ignores it, and a shotgun hand under one walked up to the trooper that
  -- shot it and killed it, scenario digin.)
  if en.force.get_cease_fire(c.force) or en.force.get_friend(c.force) then return end
  local id = registry.id(en)
  local rec = id and registry.rec(id)
  local cid = registry.id(c)
  if rec and cid then rec.hit = {by = cid, tick = game.tick} end
end

-- Each 30 ticks.
function stances.tick(tick, recs)
  if tick % 30 ~= 17 then return end
  for _, rec in ipairs(recs) do
    if rec.kind == "unit" and rec.e.valid then
      -- Patrol: on arrival at its leg's end, the other end.
      local pt = rec.patrol
      if pt then
        if not (rec.spec and rec.spec.patrol) then rec.patrol = nil
        elseif d2(rec.e.position, rec.spec.pos) <= 9 then
          pt.passes[pt.leg] = pt.passes[pt.leg] + 1
          pt.leg = pt.leg == "b" and "a" or "b"
          registry.order(rec.id, {kind = "attackmove", pos = pt[pt.leg], radius = 2, patrol = true})
        end
      end
      -- Aggressive: a chase on its leash. Guard: the same chase, of the one that shot it from beyond its reach.
      if (rec.stance == "aggressive" or (rec.stance == nil and rec.hit)) and not rec.patrol and not shared.UNARMED[rec.base] then
        local c = rec.chase
        if c then
          local t = registry.get(c.target)
          if not t or d2(t.position, c.slot) > (c.back or BACK) ^ 2 or not (rec.spec and rec.spec.chase) then
            rec.chase = nil
            registry.order(rec.id, {kind = "move", pos = c.slot, radius = 1})
          end
        elseif rec.stance == nil then
          local h = rec.hit
          rec.hit = nil
          local t = h and tick - h.tick <= RETURN and idle(rec) and registry.get(h.by)
          local st = shared.STATS[rec.base]
          if t and st and st.range and d2(t.position, rec.e.position) > (st.range + 1) ^ 2
              and sight.visible(rec.e.force.name, t.position.x, t.position.y) then
            local slot = rec.spec and rec.spec.pos or rec.e.position
            -- (Its leash from the shooter's distance: troopers shooting from 14 stood 16 from the scorchers' slot, past
            -- BACK, and the chase ended as it began.)
            rec.chase = {target = h.by, slot = {x = slot.x, y = slot.y}, back = math.sqrt(d2(t.position, slot)) + LEASH}
            registry.order(rec.id, {kind = "attack", target = h.by, chase = true})
          end
        elseif idle(rec) then
          local slot = rec.spec and rec.spec.pos or rec.e.position
          slot = {x = slot.x, y = slot.y}
          local best, bd
          for _, t in ipairs(rec.e.surface.find_entities_filtered{position = slot, radius = LEASH, force = enemies_of(rec.e.force), type = {"unit", "car"}}) do
            local tid = registry.id(t)
            local q = t.position
            if tid and sight.visible(rec.e.force.name, q.x, q.y) then
              local dd = d2(q, rec.e.position)
              if not bd or dd < bd then best, bd = tid, dd end
            end
          end
          if best then
            rec.chase = {target = best, slot = slot}
            registry.order(rec.id, {kind = "attack", target = best, chase = true})
          end
        end
      end
    end
  end
end

return stances
