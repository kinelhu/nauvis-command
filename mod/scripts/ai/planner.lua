-- Layer 3, the base planner: the faction's template of slots (shared.AI_TEMPLATES), turned to face the enemy's start;
-- a ready structure goes to its kind's first free slot. A slot the ground refuses is dropped, never moved, so a
-- faction's base looks the same on every map.
--   a.slots[name] = {{x, y, state = nil | "used" | "dropped"}}
local shared = require("shared")
local production = require("scripts.production")
local own = require("scripts.own")
local base = require("scripts.base")
local ore = require("scripts.ore")
local belief = require("scripts.ai.belief")
-- (And its roof clear of its side's buildings, theirs of it: base.roof_clear, the author's play test, 2026-12-05.)
local function base_can(force, name, s)
  local q = {x = s.x, y = s.y}
  return (base.can_place(force, name, q)) and base.roof_clear(force, name, q)
end
local function base_place(force, name, s) return base.place(force, name, {x = s.x, y = s.y}) end
-- A refinery's spot with a lane round it: its footprint grown by LANE clear of its side's other buildings (walls and
-- defences aside), so its harvesters have a way in. Put where it fit, its dock stood among its base's buildings 2 to 3
-- tiles apart and its harvesters shuttled at a corner, corners 66 (tools/snap.py).
local LANE = 4
local function roomy(force, name, p)
  local F = shared.FOOTPRINT[name]
  if not F or (storage.off and storage.off.lane) then return true end
  -- (Its own buildings alone, by own.lua: the oracle's rule.)
  for _, b in ipairs(own.buildings(force)) do
    local G = b.e.valid and shared.FOOTPRINT[b.name]
    if G then
      local q = b.e.position
      if math.abs(q.x - p.x) < (F[1] + G[1]) / 2 + LANE and math.abs(q.y - p.y) < (F[2] + G[2]) / 2 + LANE then return false end
    end
  end
  return true
end
local function base_can_roomy(force, name, s) return base_can(force, name, s) and roomy(force, name, s) end

local planner = {}

-- The template laid on the map: +x of the template toward the enemy's start.
function planner.orient(ctx)
  local a = ctx.a
  local home = own.home(ctx.force)
  if not home then return end
  local dx, dy = a.enemy_home.x - home.x, a.enemy_home.y - home.y
  local len = math.sqrt(dx * dx + dy * dy)
  local fx, fy = len > 0 and dx / len or 1, len > 0 and dy / len or 0
  -- (Facing snapped to the nearest of the four: buildings are not rotated, and a base turned 30 degrees reads as noise.)
  if math.abs(fx) >= math.abs(fy) then fx, fy = fx > 0 and 1 or -1, 0 else fx, fy = 0, fy > 0 and 1 or -1 end
  a.facing = {x = fx, y = fy}
  a.home = {x = home.x, y = home.y}
  for name, list in pairs(shared.AI_TEMPLATES[a.faction] or {}) do
    a.slots[name] = {}
    for _, s in ipairs(list) do
      -- (Facing east or west, mirrored, not turned: its north stays north, so a building's roof, which rises north,
      -- falls on the same side of its neighbour on both sides of the map. Turned, the base facing west had its motor
      -- pool south of its claim office and each roof over the other's ground; the author's play test, 2026-12-05.)
      local x = home.x + s[1] * fx - s[2] * fy
      local y = home.y + s[1] * fy + (fx ~= 0 and s[2] or s[2] * fx)
      a.slots[name][#a.slots[name] + 1] = {x = math.floor(x) + 0.5, y = math.floor(y) + 0.5}
    end
  end
end

-- What it already stands in when it starts (a mission's base laid before the AI took it, as the Engineer's in a slice):
-- each building a used slot where it stands, ahead of its template's, so a lost one is rebuilt there and the order
-- counts it as had. (Only kinds with a template: its headquarters is no slot.)
function planner.adopt(ctx)
  local a = ctx.a
  for _, b in ipairs(own.buildings(ctx.force)) do
    local list = a.slots[b.name]
    if list then
      local p = b.e.position
      local taken = false
      for _, s in ipairs(list) do
        if not s.state and math.abs(s.x - p.x) < 1.5 and math.abs(s.y - p.y) < 1.5 then s.state = "used"; taken = true; break end
      end
      if not taken then table.insert(list, 1, {x = p.x, y = p.y, state = "used"}) end
    end
  end
end

-- A refinery's spot: by the field nearest its home that none of its refineries serves (16 tiles of its middle) and
-- that it believes held by under EXPAND_DEF of the enemy's, on the field's side toward its home. Ore is the map's,
-- known as derricks are. (2026-11-30: a refinery by its home field, then its expansions.)
local SERVES, EXPAND_DEF = shared.FIELD_SERVED, 300
function planner.refineries(force)
  local out = {}
  for _, b in ipairs(own.buildings(force)) do if shared.REFINERIES[b.name] and b.e.valid then out[#out + 1] = b.e.position end end
  return out
end
-- Where a refinery goes (a base's reach since 2026-11-30): by the nearest unserved field it believes it may take,
-- within its reach (its base's, a post's or a camp's); with none, and no refinery yet, the spot of its base nearest
-- that field (its harvesters drive). Nil with the field it would want an outpost at (economy.lua, military.lua's
-- outposts). Kept 10 s.
-- (Off every ore field: a refinery's footprint clear of each field's square; the fallback's spot nearest a field had
-- stood on it, scenario fields seed 777, 2026-12-05.)
local function off_fields(name, p)
  local F = shared.FOOTPRINT[name] or {6, 6}
  for _, f in ipairs(ore.fields()) do
    if p.x + F[1] / 2 > f.x0 and p.x - F[1] / 2 < f.x0 + f.size and p.y + F[2] / 2 > f.y0 and p.y - F[2] / 2 < f.y0 + f.size then return false end
  end
  return true
end

function planner.field_spot(ctx, name)
  local a = ctx.a
  a.fs = a.fs or {}
  local c = a.fs[name]
  if c and game.tick - c.tick < 600 then return c.q, c.f, c.want end
  local q, f, want
  local refs = planner.refineries(ctx.force)
  local first
  for _, fl in ipairs(ore.unserved(ctx.force, a.home, refs, SERVES)) do
    if belief.strength(ctx.force, fl.x, fl.y, 20) < EXPAND_DEF then
      first = first or fl
      q = ore.spot_by(fl, name, a.home, function(p) return base_can_roomy(ctx.force, name, p) end)
      if q then f = fl; break end
    end
  end
  if not q and first and #refs == 0 then
    -- (Its first: the base's spot nearest the field.)
    local best, bd
    for r = 8, 40, 3 do
      for k = 0, 23 do
        local an = k / 24 * 2 * math.pi
        local p = {x = math.floor(a.home.x + r * math.cos(an)) + 0.5, y = math.floor(a.home.y + r * math.sin(an)) + 0.5}
        local d = (p.x - first.x) ^ 2 + (p.y - first.y) ^ 2
        if (not bd or d < bd) and off_fields(name, p) and base_can_roomy(ctx.force, name, p) then best, bd = p, d end
      end
    end
    q, f = best, best and first
  end
  if not q then want = first end
  a.fs[name] = {tick = game.tick, q = q, f = f, want = want}
  return q, f, want
end

-- A building given at a mission's start: put at its kind's first free slot, no cost.
function planner.establish(ctx, name)
  if shared.REFINERIES[name] then
    local q = planner.field_spot(ctx, name)
    if q then base_place(ctx.force, name, q); return true end
  end
  for _, s in ipairs(ctx.a.slots[name] or {}) do
    if not s.state then
      local ok = base_can(ctx.force, name, s)
      if ok then
        base_place(ctx.force, name, s)
        s.state = "used"
        return true
      end
      s.state = "dropped"
    end
  end
  return false
end

-- A faction's start laid on its template for a side no AI runs (a player's Grubstake, 2026-12-04): the same slots,
-- turned the same way, as its AI's establish lays them, its headquarters already standing. Its slots are not kept: an
-- AI started on the side later adopts what stands (planner.adopt).
function planner.lay(force, faction, enemy_home, names)
  local ctx = {force = force, a = {force = force, faction = faction, enemy_home = enemy_home, slots = {}}}
  planner.orient(ctx)
  local n = 0
  for _, name in ipairs(names) do if planner.establish(ctx, name) then n = n + 1 end end
  return n
end

-- A kind with a slot still free (economy.lua buys only what has one).
function planner.has_slot(a, name)
  -- (A refinery's slots are the fields it can build by: planner.field_spot's.)
  if shared.REFINERIES[name] and a.force then
    return planner.field_spot({force = a.force, a = a}, name) ~= nil
  end
  local list = a.slots[name]
  if not list then return true end
  for _, s in ipairs(list) do if not s.state then return true end end
  return false
end

-- Slots whose building is gone: free again after shared.AI.rebuild_wait seconds (a rebuild then costs full price).
local function lost(ctx, tick)
  local a = ctx.a
  local stand = {}
  for _, b in ipairs(own.buildings(ctx.force)) do stand[#stand + 1] = b end
  for name, list in pairs(a.slots) do
    for _, s in ipairs(list) do
      if s.state == "used" then
        local there = false
        for _, b in ipairs(stand) do
          if b.name == name and math.abs(b.e.position.x - s.x) < 1.5 and math.abs(b.e.position.y - s.y) < 1.5 then there = true; break end
        end
        if there then s.lost = nil
        else
          s.lost = s.lost or tick
          if tick - s.lost >= shared.AI.rebuild_wait * 60 then
            s.state, s.lost = nil, nil
            ctx.log("slot free again for " .. name:gsub("^ert%-", "") .. " (lost " .. shared.AI.rebuild_wait .. " s ago)")
          end
        end
      end
    end
  end
end

function planner.tick(ctx, tick)
  local force, a = ctx.force, ctx.a
  if tick % 300 < 60 then lost(ctx, tick) end
  -- (Each building tab's ready one: the structures' and the defences'.)
  for tab in pairs(shared.STRUCTURE_TABS) do planner.place_ready(ctx, tab) end
end

function planner.place_ready(ctx, tab)
  local force, a = ctx.force, ctx.a
  local t = production.of(force)[tab]
  local name = t.ready
  if not name then return end
  -- (A defence for an outpost, economy.lua's: round it, 4 to 8 tiles out.)
  local od = a.outpost_defend
  if od and tab == "defenses" and name == ctx.f.spare then
    for r = 3, 8 do
      for k = 0, 15 do
        local an = k / 16 * 2 * math.pi
        local q = {x = math.floor(od.x + r * math.cos(an)) + 0.5, y = math.floor(od.y + r * math.sin(an)) + 0.5}
        if base_can(force, name, q) and production.place(force, tab, q) then
          a.outpost_defend = nil
          ctx.log(string.format("placed %s by its outpost at %d,%d", name:gsub("^ert%-", ""), math.floor(q.x), math.floor(q.y)))
          return
        end
      end
    end
    a.outpost_defend = nil
  end
  -- (A refinery by a field: its slots are the map's fields, not its template.)
  if shared.REFINERIES[name] then
    local q, f = planner.field_spot(ctx, name)
    local ok, why = false, "no field"
    if q then ok, why = production.place(force, tab, q) end
    if ok then
      -- (Its spots read again: kept 10 s, the spot just taken was offered for the next refinery, bought at once and
      -- sold back 40 s later, no field left in reach; a skirmish's bare start, 2026-12-05.)
      a.fs = nil
      ctx.log(string.format("placed %s by the %s field at %d,%d", name:gsub("^ert%-", ""), f.kind, math.floor(f.x), math.floor(f.y)))
      return
    end
    production.cancel(force, tab, name)
    ctx.log("no field for " .. name:gsub("^ert%-", "") .. " (" .. tostring(why) .. "): sold back")
    return
  end
  for _, s in ipairs(a.slots[name] or {}) do
    if not s.state then
      local ok, why = production.place(force, tab, {x = s.x, y = s.y})
      -- (Blocked: the nearest spot round the slot that takes it, rings 2 tiles apart out to 12. The buildings grew to
      -- C&C's scale, 2026-11-29, and a template's slots then overlapped: Rush's second bunkhouse was dropped.)
      if not ok and why ~= "nothing-ready" then
        for r = 2, 12, 2 do
          for k = 0, 15 do
            local an = k / 16 * 2 * math.pi
            local q = {x = math.floor(s.x + r * math.cos(an)) + 0.5, y = math.floor(s.y + r * math.sin(an)) + 0.5}
            if base_can(force, name, q) then
              ok, why = production.place(force, tab, q)
              if ok then s.x, s.y = q.x, q.y; break end
            end
          end
          if ok then break end
        end
      end
      if ok then
        s.state = "used"
        ctx.log("placed " .. name:gsub("^ert%-", "") .. " at its slot " .. math.floor(s.x) .. "," .. math.floor(s.y))
        return
      end
      s.state = "dropped"
      a.stats.dropped = a.stats.dropped + 1
      ctx.log("slot dropped for " .. name:gsub("^ert%-", "") .. " (" .. tostring(why) .. ")")
    end
  end
  -- No slot left: a power building (a base outgrowing its template's nine) on the nearest free ground round its home,
  -- 14 to 44 tiles out, a slot of its own from then on. (Sold back each time instead, Grubstake's AI bought a shack
  -- every 17 s from minute 13 and banked 29,000, a mirror game's after-action record.)
  -- (And a producer past its template's slots: its third bunkhouse or bay, economy.lua's factories.)
  if shared.BUILD[name].supply or shared.BUILD[name].opens then
    for r = 14, 44, 3 do
      for k = 0, 23 do
        local an = k / 24 * 2 * math.pi
        local q = {x = math.floor(a.home.x + r * math.cos(an)) + 0.5, y = math.floor(a.home.y + r * math.sin(an)) + 0.5}
        if base_can(force, name, q) and production.place(force, tab, q) then
          a.slots[name] = a.slots[name] or {}
          table.insert(a.slots[name], {x = q.x, y = q.y, state = "used"})
          ctx.log("placed " .. name:gsub("^ert%-", "") .. " past its template at " .. math.floor(q.x) .. "," .. math.floor(q.y))
          return
        end
      end
    end
  end
  -- No slot left: sold back, so the tab is free (the order's next).
  production.cancel(force, tab, name)
  ctx.log("no slot for " .. name:gsub("^ert%-", "") .. ": sold back")
end

return planner
