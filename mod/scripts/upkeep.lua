-- A building's upkeep, C&C's way: sold back for half its price; repaired while its repair is on, shared.REPAIR.rate of
-- its health a second, paid as it mends (shared.REPAIR.cost of its price for full health), stopping when whole or when
-- the balance cannot pay. A side's headquarters is not sold.
--   storage.upkeep = {repairing = {[registry id] = render object}}
local shared = require("shared")
local registry = require("scripts.registry")
local ledger = require("scripts.ledger")
local base = require("scripts.base")
local upgrades = require("scripts.upgrades")

local upkeep = {}

function upkeep.init() storage.upkeep = storage.upkeep or {repairing = {}} end

local function price(name) local s = shared.BUILD[name]; return s and shared.PRICE[s.price].cost or 0 end

function upkeep.sell(force, id)
  local e, rec = registry.get(id)
  if not (e and e.force.name == force and rec.kind == "building") then return false, "not-yours" end
  if shared.HEADQUARTERS[rec.base] then return false, "headquarters" end
  ledger.add(force, math.floor(price(rec.base) * shared.REPAIR.sell * e.health / e.max_health), "sold")
  e.destroy{raise_destroy = false}
  storage.base[force][id] = nil
  registry.forget_id(id)
  return true
end

function upkeep.toggle_repair(force, id)
  local e, rec = registry.get(id)
  if not (e and e.force.name == force and rec.kind == "building") then return false end
  local r = storage.upkeep.repairing
  if r[id] then
    if r[id].valid then r[id].destroy() end
    r[id] = nil
    return false
  end
  r[id] = rendering.draw_sprite{sprite = "item/repair-pack", target = e, surface = e.surface, forces = {force},
    x_scale = 1, y_scale = 1, render_layer = "entity-info-icon-above"}
  return true
end

-- Each second: every repair under way.
-- The tab a unit is trained on, by its car-ness or its armour: "vehicles" or "infantry" (the mending zones' kinds).
local function mend_kind(rec)
  if rec.mover == "car" then return "vehicles" end
  local st = shared.STATS[rec.base]
  if st and st.armour == "infantry" then return "infantry" end
end
upkeep.mend_kind = mend_kind

-- A force's mending buildings of a kind: those of its own that open that tab.
function upkeep.menders(force, kind)
  local out = {}
  for _, b in ipairs(base.list(force)) do
    local spec = shared.BUILD[b.name]
    if spec and spec.opens == kind and b.e.valid then out[#out + 1] = b end
  end
  return out
end

-- Each second: every unit within shared.MEND.radius of its side's mender mends its kind's share, paid as it mends.
local function mend()
  local R2 = shared.MEND.radius ^ 2
  local by = {}
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "unit" and rec.e.valid and rec.e.health and rec.e.health < rec.e.max_health then
      local kind = mend_kind(rec)
      if kind then
        local force = rec.e.force.name
        local key = force .. "/" .. kind
        by[key] = by[key] or upkeep.menders(force, kind)
        local p = rec.e.position
        for _, b in ipairs(by[key]) do
          -- (From the building's edge, not its middle: a bay is 6 tiles across.)
          local bb = b.e.bounding_box
          local dx = math.max(bb.left_top.x - p.x, 0, p.x - bb.right_bottom.x)
          local dy = math.max(bb.left_top.y - p.y, 0, p.y - bb.right_bottom.y)
          if dx * dx + dy * dy <= R2 then
            local m = shared.MEND[kind]
            local e = rec.e
            local hp = math.min(e.max_health - e.health, e.max_health * m.rate)
            local cost = price(rec.base) * m.cost * hp / e.max_health
            if cost <= 0 or ledger.spend(force, cost, "mend") then
              e.health = e.health + hp
              rec.mended = (rec.mended or 0) + hp
            end
            break
          end
        end
      end
    end
  end
end

-- Toolkits (an upgrade, shared.UPGRADE_UNIQUES): each engineer of a side that has them mends that side's vehicles and
-- buildings within its radius of him, its rate a second, free.
-- Horde (an upgrade): each of its kinds with `count` of them (itself among them) within `radius` deals more, a mark
-- over it for its own side while it does; rec.horde = the share more, or nil.
local function horde()
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "unit" and rec.e.valid then
      local u = upgrades.unique(rec.e.force.name, "horde")
      local on = nil
      if u and u.kinds[rec.base] then
        local names = {}
        for k in pairs(u.kinds) do for _, n in ipairs(shared.forms_of(k)) do names[#names + 1] = n end end
        local n = rec.e.surface.count_entities_filtered{position = rec.e.position, radius = u.horde.radius, force = rec.e.force, name = names}
        if n >= u.horde.count then on = u.horde.dealt end
      end
      rec.horde = on
      if on and not (rec.horde_mark and rec.horde_mark.valid) then
        rec.horde_mark = rendering.draw_sprite{sprite = "ert-up-military", surface = rec.e.surface, target = {entity = rec.e, offset = {0, -2.1}},
          x_scale = 0.06, y_scale = 0.06, forces = {rec.e.force}}
      elseif not on and rec.horde_mark then
        if rec.horde_mark.valid then rec.horde_mark.destroy() end
        rec.horde_mark = nil
      end
    end
  end
end

-- Junk repair (an upgrade): its side's vehicles mend `self_mend` of their health a second.
local function junk_repair()
  for _, rec in ipairs(registry.each_car()) do
    local e = rec.e
    if e.valid and e.health and e.health < e.max_health then
      local u = upgrades.unique(e.force.name, "junk_repair")
      if u then e.health = math.min(e.max_health, e.health + e.max_health * u.self_mend) end
    end
  end
end

local function toolkits()
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "unit" and shared.TAKES_BUILDINGS[rec.base] and rec.e.valid then
      local u = upgrades.unique(rec.e.force.name, "toolkits")
      if u then
        local p = rec.e.position
        for _, en in ipairs(rec.e.surface.find_entities_filtered{position = p, radius = u.mend.radius + 3, force = rec.e.force}) do
          if en.valid and en ~= rec.e and en.health and en.max_health and en.health < en.max_health and (en.type == "car" or en.type == "simple-entity-with-force" or en.type == "ammo-turret") then
            local bb = en.bounding_box
            local dx = math.max(bb.left_top.x - p.x, 0, p.x - bb.right_bottom.x)
            local dy = math.max(bb.left_top.y - p.y, 0, p.y - bb.right_bottom.y)
            if dx * dx + dy * dy <= u.mend.radius ^ 2 then en.health = math.min(en.max_health, en.health + en.max_health * u.mend.rate) end
          end
        end
      end
    end
  end
end

-- The roboport: each second, its side's structures within its reach mend its rate, free (one roboport's, however many
-- stand by it).
local function roboports()
  local R = shared.ROBOPORT
  for _, f in pairs(game.forces) do
    local ports = {}
    for _, b in ipairs(base.list(f.name)) do if b.name == "ert-roboport" and b.e.valid then ports[#ports + 1] = b.e.position end end
    if #ports > 0 then
      for _, b in ipairs(base.list(f.name)) do
        local e = b.e
        if e.valid and e.health and e.health < e.max_health then
          local p = e.position
          for _, q in ipairs(ports) do
            if (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 <= R.radius * R.radius then
              e.health = math.min(e.max_health, e.health + e.max_health * R.rate)
              break
            end
          end
        end
      end
    end
  end
end

-- Gates (the Engineer's): open, and shut while an enemy is within 8 tiles. (The engine opens a gate for a player or a
-- car, not a unit, and a unit's path is planned against the gate as it stands: opened when its own came near, the
-- defences scenario's trooper had no path in and never set off. Open by default, its own path through it; an enemy
-- that plans through it finds it shut on arrival and has to break it, C&C's gate.)
local function gates()
  local all = {}
  for _, f in pairs(game.forces) do
    for _, b in ipairs(base.list(f.name)) do if b.name == "ert-gate" then all[#all + 1] = b.e end end
  end
  for _, g in ipairs(all) do
    if g.valid then
      local foe = false
      for _, e in ipairs(g.surface.find_entities_filtered{position = g.position, radius = 8, type = {"unit", "car"}}) do
        if e.force ~= g.force and not g.force.get_friend(e.force) and e.force.name ~= "neutral" then foe = true; break end
      end
      if foe then g.request_to_close(g.force) else g.request_to_open(g.force, 30) end
    end
  end
end

-- The scrapyard: each `every` seconds, the nearest wreck within its reach hauled off for credits (a hulk of the map's
-- more), a flying text of its pay for its side.
local function salvage()
  local Y = shared.SCRAPYARD
  for _, f in pairs(game.forces) do
    for _, b in ipairs(base.list(f.name)) do
      if b.name == "ert-scrapyard" and b.e.valid then
        local p = b.e.position
        local best, bd, pay
        for _, w in ipairs(b.e.surface.find_entities_filtered{position = p, radius = Y.reach, type = {"corpse", "simple-entity"}}) do
          local worth = (w.type == "corpse" and Y.wrecks[w.name] and Y.wreck) or (w.name:find("^ert%-hulk%-") and Y.hulk) or nil
          if worth then
            local d = (w.position.x - p.x) ^ 2 + (w.position.y - p.y) ^ 2
            if not bd or d < bd then best, bd, pay = w, d, worth end
          end
        end
        if best then
          local at = best.position
          best.destroy()
          ledger.add(f.name, pay, "salvage")
          for _, pl in pairs(f.players) do pl.create_local_flying_text{text = "+" .. pay, position = at, color = {1, 0.8, 0.3}} end
        end
      end
    end
  end
end

function upkeep.tick(tick)
  if tick % (shared.SCRAPYARD.every * 60) == 50 then salvage() end
  if tick % 10 == 3 then gates() end
  if tick % 60 == 20 then mend(); toolkits(); roboports(); horde(); junk_repair() end
  if tick % 60 ~= 40 then return end
  local r = storage.upkeep.repairing
  for id, icon in pairs(r) do
    local e, rec = registry.get(id)
    local done = not e or e.health >= e.max_health
    if not done then
      local hp = math.min(e.max_health - e.health, e.max_health * shared.REPAIR.rate)
      local cost = price(rec.base) * shared.REPAIR.cost * hp / e.max_health
      if ledger.spend(e.force.name, cost, "repair") then e.health = e.health + hp else done = true end
    end
    if done then
      if icon.valid then icon.destroy() end
      r[id] = nil
    end
  end
end

return upkeep
