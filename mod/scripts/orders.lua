-- An order's spec, and the command it becomes. Every order ends in a stop with shared.HOLD_DISTRACTION: the unit
-- stands, fires at what enters its range and never wanders (probe density idle: 0.8 tiles off its slot through a fight,
-- against 20 for the engine's idle).
--   spec = {kind = "move" | "attackmove" | "attack" | "capture" | "hold", pos, radius, target (an id)}
-- An unarmed unit (shared.UNARMED: the engineer) never engages: its stop and its walks are undistracted, and an
-- attack or attack-move becomes a move.
local shared = require("shared")
local registry = require("scripts.registry")

local orders = {}

local function hold(unarmed)
  return {type = defines.command.stop, distraction = unarmed and defines.distraction.none or defines.distraction[shared.HOLD_DISTRACTION]}
end
-- (logical_and: a walk that gives up fails the order, which on_completed hears and gives again. With return_last a
-- stale walk went on to the stop unheard: one trooper of 12 stood 5 tiles short of its slot, scenario hold.)
local function then_hold(first, unarmed)
  return {type = defines.command.compound, structure_type = defines.compound_command.logical_and, commands = {first, hold(unarmed)}}
end
local RETRIES = 3

-- (No cached paths: a path the engine kept for one walk was handed to the next on the same way, and where it was bad
-- every unit on it stood at the same spot, four engineers in turn by one cliff, valley 99; the given-up capture trips,
-- 34 in a batch of twenty.)
local NOCACHE = {cache = false}
-- (A dash: a man diving out of a crusher's path, scripts/scatter.lua.)
local STRAIGHT = {cache = false, prefer_straight_paths = true, no_break = true}
local LEG = shared.SCATTER.leg

function orders.build(spec, id)
  local rec = id and registry.rec(id)
  -- (Hold fire, a stance: its orders as an unarmed unit's, undistracted, an attack-move a move.)
  local unarmed = rec and (shared.UNARMED[rec.base] or rec.stance == "hold_fire")
  local kind = spec.kind
  if unarmed and kind == "attackmove" then kind = "move" end
  if kind == "guard" then return hold(unarmed) end
  if kind == "harvest" then
    -- (A truck's leg, scripts/trucks.lua: undistracted, to its point; no point yet, it holds.)
    if spec.pos then
      return then_hold({type = defines.command.go_to_location, destination = spec.pos, radius = spec.radius or 2,
        pathfind_flags = NOCACHE, distraction = defines.distraction.none}, true)
    end
    return hold(true)
  end
  if kind == "move" or kind == "attackmove" then
    -- (by_enemy, not by_anything, which also takes on what a force built that is no threat: walls, derricks.)
    local dist = kind == "move" and defines.distraction.none or defines.distraction.by_enemy
    if spec.dash and rec and rec.e.valid then
      -- (A dash in legs of LEG tiles from where he stands, each its own walk: the engine's path for one walk of 2 tiles
      -- ran a man 10 tiles round and back from a start on a multiple of 8 tiles, and round behind a tank beside him
      -- (the probe dashprobe, scenario scatter); for half a tile it is the straight line.)
      local f, t = rec.e.position, spec.pos
      local n = math.max(1, math.ceil(math.sqrt((t.x - f.x) ^ 2 + (t.y - f.y) ^ 2) / LEG))
      local cmds = {}
      for k = 1, n do
        cmds[k] = {type = defines.command.go_to_location, destination = {x = f.x + (t.x - f.x) * k / n, y = f.y + (t.y - f.y) * k / n},
          radius = k == n and (spec.radius or 0.3) or 0.2, pathfind_flags = STRAIGHT, distraction = defines.distraction.none}
      end
      cmds[n + 1] = hold(unarmed)
      return {type = defines.command.compound, structure_type = defines.compound_command.logical_and, commands = cmds}
    end
    local last = {type = defines.command.go_to_location, destination = spec.pos, radius = spec.radius or 1, pathfind_flags = NOCACHE, distraction = dist}
    return then_hold(last, unarmed)
  elseif kind == "garrison" and spec.pos then
    -- (To a town building's edge, undistracted: garrison.lua takes him in within reach.)
    return then_hold({type = defines.command.go_to_location, destination = spec.pos, radius = spec.radius or 3, pathfind_flags = NOCACHE, distraction = defines.distraction.none}, true)
  elseif kind == "board" then
    -- (To its carrier, undistracted: transport.lua takes it aboard within reach.)
    local t = spec.target and registry.get(spec.target)
    if t then
      return then_hold({type = defines.command.go_to_location, destination_entity = t, radius = 2, pathfind_flags = NOCACHE, distraction = defines.distraction.none}, true)
    end
  elseif kind == "capture" then
    -- (To within reach of its target and stand: scripts/derricks.lua counts the time it stands there.)
    local t = spec.target and registry.get(spec.target)
    if t then
      -- (To its edge: no path ends inside a building's box, the trucks taught; a derrick's is small, a bunkhouse's not.)
      local cb = t.prototype.collision_box
      local edge = math.max(cb.right_bottom.x, cb.right_bottom.y)
      return then_hold({type = defines.command.go_to_location, destination = t.position, radius = edge + shared.CAPTURE.reach - 1,
        pathfind_flags = NOCACHE, distraction = defines.distraction.none}, true)
    end
  elseif kind == "attack" and not unarmed then
    local t, trec = registry.target(spec)
    -- (A crusher told to attack infantry drives at it, C&C's way: shared.CRUSH; scripts/crush.lua kills it at its front.)
    if t and rec and shared.CRUSH.crushers[rec.base] and trec and shared.STATS[trec.base] and shared.STATS[trec.base].armour == "infantry" then
      return then_hold({type = defines.command.go_to_location, destination_entity = t, radius = 0.5, pathfind_flags = NOCACHE, distraction = defines.distraction.none})
    end
    if t then return then_hold({type = defines.command.attack, target = t, distraction = defines.distraction.by_enemy}) end
  end
  return hold(unarmed)
end

-- An order's command ended. Its closing stop never ends of itself, so it was a fight (the unit answered fire and its
-- stop counts done) or a walk that gave up. The order is given again: a move walks back to its slot and holds (as C&C's
-- units go back to their guard spot), an attack-move goes on, an attack goes on while its target lives. A walk that
-- failed counts against RETRIES; past them the unit holds where it stands.
-- (Holding where it stood after a fight left a squad 2 to 5 tiles forward of its slots, and an attack-move given up
-- left an enemy standing 15.3 tiles off, just out of the squad's range, both holding: scenario hold.)
-- (Not on `deleted`: a command replaced by a new order ends so, and acting then would cancel the new order.)
function orders.on_completed(e)
  if e.result == defines.behavior_result.deleted then return end
  local id = storage.reg.of[e.unit_number]
  if not id then return end
  local u, rec = registry.get(id)
  if not u then return end
  local spec = rec.spec or {kind = "hold"}
  -- (A truck keeps its round however its walks go: trucks.lua gives it its next leg.)
  if spec.kind == "harvest" then u.commandable.set_command(orders.build(spec, id)); return end
  if e.result == defines.behavior_result.fail and spec.pos then
    rec.retries = (rec.retries or 0) + 1
    storage.reg.retries = (storage.reg.retries or 0) + 1
    if rec.retries > RETRIES then spec = {kind = "hold"} end
  end
  if (spec.kind == "attack" and not registry.target(spec)) or (spec.kind == "capture" and not (spec.target and registry.get(spec.target))) then spec = {kind = "hold"} end
  rec.spec = spec
  u.commandable.set_command(orders.build(spec, id))
end

-- A unit stood still on a walk (the author, watching 8080, an ore truck stalled in front of a derrick, a prospector
-- wagon 33 tiles short of its spot for six minutes): one that has not moved a tile in UNSTICK_AFTER s while its order's
-- point is more than its radius and 3 off, and is not fighting, steps UNSTICK_STEP tiles aside (its sides in turn); the
-- step's end gives its order again (on_completed). Each second. (Large units stood still on a live walk with no failure
-- heard: four Engineer harvesters by an empty field from minute 10 to the end, valley 33.)
local UNSTICK_AFTER, UNSTICK_STEP = 6, 5
local WALKS = {move = true, attackmove = true, harvest = true, capture = true, garrison = true}
function orders.unstick(t, recs)
  for _, rec in ipairs(recs) do
    local e, spec = rec.e, rec.spec
    -- (A capture's point its site's: an engineer stood 13 tiles from its derrick among cliffs and trees from 0:10 to its
    -- death at 11:45, a path there found from where it stood, and the Engineer took no derrick all game, 31337.)
    local q = spec and spec.pos
    local near = spec and spec.radius
    if not q and spec and spec.kind == "capture" and spec.target then
      local t = registry.get(spec.target)
      q = t and t.valid and t.position
      -- (Its reach from the site's edge, as the capture counts it: by a plain radius a capturer at a large site's edge
      -- read as far, was stepped aside mid-capture and began again, and Grubstake held 3 derricks at 4:00 where 4,
      -- scenario plans.)
      if q then
        local cb = t.prototype.collision_box
        near = math.max(cb.right_bottom.x, cb.right_bottom.y) + shared.CAPTURE.reach + 1
      end
    end
    if rec.kind == "unit" and e.valid and e.type == "unit" and spec and WALKS[spec.kind] and q then
      local p = e.position
      local far = (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 > ((near or 1) + 3) ^ 2
      local c = e.commandable
      local st = rec.stall
      if not far or (c and c.distraction_command) then
        rec.stall = nil
      elseif not st or (p.x - st.x) ^ 2 + (p.y - st.y) ^ 2 > 1 then
        rec.stall = {x = p.x, y = p.y, since = t, side = st and st.side or 1}
      elseif t - st.since >= UNSTICK_AFTER * 60 then
        do
          -- (Aside, square to its way, the other side each time.)
          local dx, dy = q.x - p.x, q.y - p.y
          local n = math.sqrt(dx * dx + dy * dy)
          local side = -(st.side or 1)
          local from, stepped = p, true
          if st.stepped then
            -- (Its step aside not taken either: frozen. A man whose engine path cut a tree's corner (64.5,11.5 to
            -- 63.5,12.5 past a dead tree's box on seed 33) walked into it and stood "stale" for good: no new order,
            -- step aside or teleport moved him, while a man made fresh beside him walked. Each capture trip to the
            -- middle derrick from the east ended there, 30 s and the derrick lost, every game of seed 33. So he is made
            -- again 1.5 tiles back the way he came, and steps aside before his order, his next path from elsewhere.)
            local back = e.surface.find_non_colliding_position(e.name, {x = p.x - dx / n * 1.5, y = p.y - dy / n * 1.5}, 3, 0.25)
            -- (In his walking form: remade standing (stand.lua stands a man on a move who has not moved), he was
            -- remade walking the moment he moved, his order given again over the step, and he went back into the corner.)
            local ne
            if back then
              if rec.form == shared.STAND.suffix then rec.form, rec.still, rec.stood = nil, nil, nil end
              ne = registry.swap(rec, rec.hidden, true, back)
            end
            if ne and ne.valid and ne.commandable then
              e, c, from, stepped = ne, ne.commandable, ne.position, nil
              storage.remade = (storage.remade or 0) + 1
            end
          end
          if e.valid and c then
            local to = {x = from.x - dy / n * UNSTICK_STEP * side, y = from.y + dx / n * UNSTICK_STEP * side}
            c.set_command({type = defines.command.go_to_location, destination = to, radius = 1, pathfind_flags = NOCACHE, distraction = defines.distraction.none})
            rec.stall = {x = from.x, y = from.y, since = t, side = side, stepped = stepped}
          end
          storage.unstuck = (storage.unstuck or 0) + 1
        end
      end
    end
  end
end

return orders
