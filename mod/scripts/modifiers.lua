-- The one place where damage is changed (the mechanics consult's item 2): a hit's damage times the dealer's rank and
-- its side's upgrades for its class and warhead (dealt), then times the taker's rank and its side's for its class and
-- the hit's warhead (taken). Ranks are shared.VETERANCY's (veterancy.lua keeps them); upgrades shared.UPGRADE's.
-- What it adds is a second hit of its own (passed through untouched); what it takes back, health given back.
local shared = require("shared")
local registry = require("scripts.registry")
local upgrades = require("scripts.upgrades")

local modifiers = {}

local V = shared.VETERANCY

-- A unit's class for upgrades: "vehicle" (a car), "infantry" (its armour), or nil (a building).
local function class_of(rec)
  if rec.mover == "car" then return "vehicle" end
  local st = shared.STATS[rec.base]
  if rec.kind == "unit" and st and st.armour == "infantry" then return "infantry" end
end
modifiers.class_of = class_of

-- The warhead of a hit: our damage types are "ert-<warhead>".
local function warhead_of(e) local n = e.damage_type and e.damage_type.name; return n and n:match("^ert%-(.+)$") end

-- Its multipliers, for a test or a card: the dealt one of a dealer at a warhead, the taken one of a taker from one.
function modifiers.dealt(rec, warhead)
  local m = (rec.vet and rec.vet.rank > 0) and V.ranks[rec.vet.rank].dealt or 1
  -- (In a horde: upkeep.lua sets rec.horde each second.)
  if rec.horde then m = m * (1 + rec.horde) end
  -- (A favour's while it lasts: the moonshine's.)
  if rec.fx_dealt and rec.fx_until and game.tick < rec.fx_until then m = m * rec.fx_dealt end
  local cls = class_of(rec)
  for _, u in ipairs(upgrades.of(rec.e.force.name)) do
    if u.dealt and (not u.class or u.class == cls) and (not u.warheads or (warhead and u.warheads[warhead])) then m = m * (1 + u.dealt) end
  end
  return m
end
function modifiers.taken(rec, warhead)
  local m = (rec.vet and rec.vet.rank > 0) and V.ranks[rec.vet.rank].taken or 1
  -- (Dug in: shared.DIG.taken of it.)
  if rec.form == "-dug" then m = m * shared.DIG.taken end
  if rec.fx_taken and rec.fx_until and game.tick < rec.fx_until then m = m * rec.fx_taken end
  local cls = class_of(rec)
  for _, u in ipairs(upgrades.of(rec.e.force.name)) do
    if u.taken and (not u.class or u.class == cls) and (not u.warheads or (warhead and u.warheads[warhead])) then m = m * (1 - u.taken) end
  end
  return m
end

local busy = false
function modifiers.on_damaged(e)
  if busy then return end
  local en = e.entity
  if not en.valid then return end
  local wh = warhead_of(e)
  local c = e.cause
  local did = c and c.valid and registry.id(c)
  local drec = did and registry.rec(did)
  if drec and drec.e.valid and e.final_health > 0 then
    local extra = e.final_damage_amount * (modifiers.dealt(drec, wh) - 1)
    if extra > 0 then busy = true; en.damage(extra, c.force, e.damage_type.name, c); busy = false end
  end
  if not en.valid then return end
  local tid = registry.id(en)
  local trec = tid and registry.rec(tid)
  if trec and en.health > 0 then
    local back = e.final_damage_amount * (1 - modifiers.taken(trec, wh))
    if back > 0 then en.health = math.min(en.max_health, en.health + back) end
  end
end

return modifiers
