-- The sidebar's model (DESIGN.md, The sidebar): C&C's rules.
--   A tab a kind of producer, open while the force has one (shared.BUILD's `opens`).
--   What a tab offers is what the force has the buildings for (shared.BUILD's `needs`).
--   An item is paid as it builds: each step takes its share of the price from the ledger, and waits while the balance
--   cannot pay it. Under low power a units' tab builds at 1 / shared.LOW_POWER_TIME the speed; structures and defences
--   at full speed (shared.FULL_SPEED_TABS).
--   A structure tab builds one at a time and holds it ready until placed; a unit tab queues up to shared.QUEUE_MAX and
--   trains the queue's first items at once, one a producer (up to shared.PRODUCERS.max: Generals' factories, the
--   author's pick, 2026-11-29), each unit leaving by the next producer's door in turn, the primary's first.
--   storage.prod[force name] = {[tab] = {queue = {names}, prog = {s each item in a line}, pay = {credits each}, ready
--   (a name or nil), stalled, door (the last door used)}}
local shared = require("shared")
local rules = require("scripts.rules")
local registry = require("scripts.registry")
local ledger = require("scripts.ledger")
local upgrades = require("scripts.upgrades")
local base = require("scripts.base")
local fog = require("scripts.fog")

local production = {}

local STEP = 10   -- ticks a step

function production.init() storage.prod = storage.prod or {}; storage.faction = storage.faction or {} end

-- The force's faction (a mission's or a test's word; the Engineer's by default).
function production.set_faction(force, faction) storage.faction[force] = faction end
local function faction_of(force) return storage.faction[force] or "engineer" end
production.faction = faction_of

local function of(force)
  local p = storage.prod[force]
  if not p then p = {}; storage.prod[force] = p end
  -- (Each tab made when first asked: a tab added later, defenses, is there for a force made before it.)
  for _, tab in ipairs(shared.TABS) do if not p[tab] then p[tab] = {queue = {}, prog = {}, pay = {}} end end
  -- (A save from before the lines: its one item's progress and payment the first line's.)
  for _, t in pairs(p) do
    if not t.prog then t.prog, t.pay = {t.progress or 0}, {t.paid or 0}; t.progress, t.paid = nil, nil end
  end
  return p
end
production.of = of

local function price(name) return shared.PRICE[shared.BUILD[name].price] end

-- The tab's producers (its opening buildings), oldest first.
local function producers(force, tab)
  local out = {}
  for _, b in ipairs(base.list(force)) do
    local spec = shared.BUILD[b.name]
    if spec and (spec.opens == tab or spec.also_opens == tab) then out[#out + 1] = b end
  end
  return out
end

function production.open(force, tab) return #producers(force, tab) > 0 end

-- (A producer taken from another faction builds its own faction's: C&C's captured factory.)
local function has_faction_producer(force, faction, tab)
  for _, b in ipairs(base.list(force)) do
    local s = shared.BUILD[b.name]
    if s and (s.opens == tab or s.also_opens == tab) and (s.faction or "engineer") == faction then return true end
  end
  return false
end
function production.available(force, name)
  local spec = shared.BUILD[name]
  if not (spec and spec.tab and production.open(force, spec.tab)) then return false end
  -- (A skirmish's rules may keep the superweapons out: the setup screen's switch, scripts/rules.lua.)
  if shared.UPLINKS[name] and not rules.on("superweapons") then return false end
  local faction = spec.faction or "engineer"
  if faction ~= faction_of(force) and not has_faction_producer(force, faction, spec.tab) then return false end
  -- What a mission allows its player (its sidebar's items; DESIGN.md: each mission adds one).
  local m = storage.mission
  if m and m.allowed and force == m.player and not m.allowed[name] then return false end
  for _, need in ipairs(spec.needs or {}) do if base.count(force, need) == 0 then return false end end
  -- An upgrade: once only (not bought, not queued), and a level only after the one before it.
  if shared.UPGRADE[name] then
    if upgrades.has(force, name) then return false end
    if spec.after and not upgrades.has(force, spec.after) then return false end
    for _, q in ipairs(of(force)[spec.tab].queue) do if q == name then return false end end
  end
  return true
end

-- What a tab offers the force, in shared.BUILD's order of names (sorted, for a stable sidebar).
function production.offers(force, tab)
  local out = {}
  for name, spec in pairs(shared.BUILD) do
    if spec.tab == tab and production.available(force, name) then out[#out + 1] = name end
  end
  table.sort(out, function(a, b)
    local pa, pb = price(a).cost, price(b).cost
    if pa ~= pb then return pa < pb end
    return a < b
  end)
  return out
end

-- Bought: queued (a structure only into an empty tab with nothing ready). Returns ok, why not.
-- The supply its units take, standing and queued, what the cap counts (the sidebar shows it; shared.supply_of).
function production.headcount(force)
  local n = 0
  -- (A deployable is a building on its way, supply 0: a side at its cap may still expand.)
  -- (A favour's spent drones not counted: rec.spent.)
  for _, rec in ipairs(registry.each()) do if rec.kind == "unit" and rec.e.force.name == force and not rec.spent then n = n + shared.supply_of(rec.base) end end
  for tab_, tt in pairs(of(force)) do
    if not shared.STRUCTURE_TABS[tab_] and not shared.ITEM_TABS[tab_] then
      for _, q in ipairs(tt.queue) do n = n + shared.supply_of(q) end
    end
  end
  -- (And those aboard a carrier: out of the world, still the side's.)
  for _, rec in ipairs(registry.each()) do
    if rec.cargo and rec.e.force.name == force then for _, c in ipairs(rec.cargo) do n = n + shared.supply_of(c.base or c[1]) end end
  end
  -- (And those in a garrison: infantry, 1 each.)
  if production.garrisoned then n = n + production.garrisoned(force) end
  return n
end

function production.buy(force, name)
  local spec = shared.BUILD[name]
  if not production.available(force, name) then return false, "unavailable" end
  local t = of(force)[spec.tab]
  local units = not shared.STRUCTURE_TABS[spec.tab] and not shared.ITEM_TABS[spec.tab]
  if shared.ITEM_TABS[spec.tab] then
    if #t.queue >= shared.QUEUE_MAX then return false, "queue-full" end
  elseif units then
    if #t.queue >= shared.QUEUE_MAX then return false, "queue-full" end
    -- The cap binds every side (DESIGN.md: a hard cap of 60 the AI obeys too): units standing and queued. (Unbound,
    -- the scripted Engineer stood at 96, match.sh.)
    -- (What takes no supply is never refused: a refinery's free harvester may take a side past the cap, and a deployable
    -- was refused at 103 of 100, the outposts scenario.)
    local need = shared.supply_of(name)
    if need > 0 and production.headcount(force) + need > rules.cap() then return false, "cap" end
  elseif #t.queue > 0 or t.ready then
    return false, "busy"
  end
  -- (A deployable to the front: behind a unit stalled for credits it never started, the AI's outposts scenario.)
  if shared.DEPLOYS[name] and units then
    table.insert(t.queue, 1, name)
    if #t.prog > 0 then table.insert(t.prog, 1, 0) end
    if #t.pay > 0 then table.insert(t.pay, 1, 0) end
  else
    t.queue[#t.queue + 1] = name
  end
  if storage.diary then
    storage.diary[#storage.diary + 1] = string.format("%d:%02d buy %s: %s", math.floor(game.tick / 3600), math.floor(game.tick / 60) % 60, force, name:gsub("^ert%-", ""))
  end
  return true
end

-- The tab's last item of `name` taken off its queue (the one in progress last of all), what it paid refunded; or the
-- ready structure given back for its full price.
function production.cancel(force, tab, name)
  local t = of(force)[tab]
  if t.ready and (not name or t.ready == name) then
    ledger.add(force, price(t.ready).cost, "refund")
    t.ready = nil
    return true
  end
  for i = #t.queue, 1, -1 do
    if not name or t.queue[i] == name then
      if (t.pay[i] or 0) > 0 then ledger.add(force, t.pay[i], "refund") end
      table.remove(t.queue, i)
      if i <= #t.prog then table.remove(t.prog, i) end
      if i <= #t.pay then table.remove(t.pay, i) end
      return true
    end
  end
  return false
end

-- Hooks set by control.lua (command.lua's, which production does not require): the primary producer of a tab and a
-- producer's rally point.
production.primary_of = nil
production.rally_of = nil

local function spawn(force, tab, name)
  local list = producers(force, tab)
  local p = list[1]
  local primary = production.primary_of and production.primary_of(force, tab)
  local first = 1
  if primary then for i, b in ipairs(list) do if b.id == primary then p, first = b, i end end end
  if not p then return nil end
  -- (Lines at once: each unit by the next door in turn, from the primary's, among the producers counted.)
  local t = of(force)[tab]
  local n = math.min(#list, shared.PRODUCERS.max)
  if n > 1 and not shared.STRUCTURE_TABS[tab] then
    t.door = ((t.door or 0) % n) + 1
    p = list[((first - 1 + t.door - 1) % #list) + 1]
  end
  local pos = p.e.position
  local s = game.surfaces.nauvis
  -- (Out of the side facing away from its headquarters, then the others: always south, a motor pool north of its claim
  -- office put its cars in the slot between the two and they never got out; the author's play test, 2026-12-05. Each
  -- side's door a tile and a half past its wall, taken if free ground is within 2 of it; south as before if none.)
  local hq
  for _, b in ipairs(base.list(force)) do
    local spec = shared.BUILD[b.name]
    if spec and spec.opens == "structures" and b.e.valid then hq = b.e.position; break end
  end
  local ox, oy = 0, 1
  if hq and (hq.x ~= pos.x or hq.y ~= pos.y) then ox, oy = pos.x - hq.x, pos.y - hq.y end
  local sides = {{0, 1, 0.5}, {1, 0, 0.25}, {-1, 0, 0.75}, {0, -1, 0}}
  table.sort(sides, function(u, v) return u[1] * ox + u[2] * oy > v[1] * ox + v[2] * oy end)
  local bb = p.e.bounding_box
  local at, face, dir
  for _, d in ipairs(sides) do
    local reach = (d[1] > 0 and bb.right_bottom.x - pos.x) or (d[1] < 0 and pos.x - bb.left_top.x)
      or (d[2] > 0 and bb.right_bottom.y - pos.y) or (pos.y - bb.left_top.y)
    local door = {pos.x + d[1] * (reach + 1.5), pos.y + d[2] * (reach + 1.5)}
    local q = s.find_non_colliding_position(name, door, 2, 0.5)
    if q then at, face, dir = q, d[3], d; break end
  end
  if not at then
    at = s.find_non_colliding_position(name, {pos.x, pos.y + shared.EXIT}, 8, 0.5) or {pos.x, pos.y + shared.EXIT}
    face, dir = 0.5, {0, 1}
  end
  local e = s.create_entity{name = fog.born_as(force, name, at), position = at, force = force}
  if not e then return nil end
  -- (A car out of the door facing away from it: born facing into its own bay, it turned on the spot and wound out
  -- through the base, the author from play.)
  if e.type == "car" then e.orientation = face end
  local id = registry.add(e)
  if production.on_spawn then production.on_spawn(force, name, id) end
  local rally = production.rally_of and production.rally_of(p.id)
  if shared.HARVESTERS[name] then registry.order(id, {kind = "harvest"})
  elseif rally then
    -- (A slot each on a square spiral round the rally point, 2.5 apart, the next free in turn (16 then round again):
    -- on six spots by its number, units heaped there.)
    storage.prod_rally = storage.prod_rally or {}
    local k = (storage.prod_rally[p.id] or 0) % 16
    storage.prod_rally[p.id] = k + 1
    local slot = production.spiral(k)
    registry.order(id, {kind = "move", pos = {x = rally.x + slot[1] * 2.5, y = rally.y + slot[2] * 2.5}, radius = 0.6})
  else
    local ax, ay = at.x or at[1], at.y or at[2]
    registry.order(id, {kind = "move", pos = {x = ax + dir[1] * 2, y = ay + dir[2] * 2}, radius = 1})
  end
  return id
end

-- The k-th cell of a square spiral from the middle (0: the middle, 1 to 8 the first ring, 9 to 15 the second's start).
local SPIRAL = {{0, 0}, {1, 0}, {1, 1}, {0, 1}, {-1, 1}, {-1, 0}, {-1, -1}, {0, -1}, {1, -1},
  {2, -1}, {2, 0}, {2, 1}, {2, 2}, {1, 2}, {0, 2}, {-1, 2}}
function production.spiral(k) return SPIRAL[k % #SPIRAL + 1] end

-- A unit out of the tab's producer now, free (a mission's start).
function production.spawn_now(force, tab, name) return spawn(force, tab, name) end

-- Each STEP ticks, every force's tabs.
function production.tick(tick)
  if tick % STEP ~= 0 then return end
  for force, tabs in pairs(storage.prod) do
    local _, _, low = base.power(force)
    for tab, t in pairs(tabs) do
      -- (Low power slows the units' tabs alone: buildings and defences build at full speed, so a generator can always
      -- be had at once, the author's play test, 2026-12-05)
      local speed = (low and not shared.FULL_SPEED_TABS[tab]) and 1 / shared.LOW_POWER_TIME or 1
      t.stalled = nil
      -- (On hold, the player's right-click: no progress and no spending until it is taken off.)
      -- (Every producer of its tab shut down, an EMP's or sabotage: no progress till one is back.)
      local up = false
      for _, b in ipairs(producers(force, tab)) do if not registry.off(b.id) then up = true end end
      if t.queue[1] and not t.ready and not t.held and up then
        -- (A test's off.speed builds at the grid's own times: its scenarios count seconds and credits to the unit.)
        local fast = (storage.off and storage.off.speed) and 1 or (shared.BUILD_SPEED[tab] or 1)
        local lines = production.capacity(force, tab)
        local dt = STEP / 60 * speed * fast
        local done = {}
        for k = 1, math.min(lines, #t.queue) do
          local name = t.queue[k]
          local pr = price(name)
          t.prog[k], t.pay[k] = t.prog[k] or 0, t.pay[k] or 0
          local cost = math.min(pr.cost * dt / pr.time, pr.cost - t.pay[k])
          if cost <= 0 or ledger.spend(force, cost, name) then
            t.pay[k] = t.pay[k] + math.max(cost, 0)
            t.prog[k] = t.prog[k] + dt
            if t.prog[k] >= pr.time - 1e-6 then done[#done + 1] = k end
          else
            t.stalled = "credits"
            if production.on_stall then production.on_stall(force, tab, name) end
          end
        end
        -- (The finished out of the queue, the last first so the places hold.)
        for d = #done, 1, -1 do
          local k = done[d]
          local name = t.queue[k]
          table.remove(t.queue, k); table.remove(t.prog, k); table.remove(t.pay, k)
          if shared.UPGRADE[name] then upgrades.apply(force, name)
          elseif shared.STRUCTURE_TABS[tab] then t.ready = name else spawn(force, tab, name) end
          if production.on_done then production.on_done(force, tab, name) end
        end
      end
    end
  end
end

-- A ready structure placed at pos: checked, put down, the tab freed. Returns ok, why not.
function production.place(force, tab, pos)
  local t = of(force)[tab]
  if not t.ready then return false, "nothing-ready" end
  local ok, why = base.can_place(force, t.ready, pos)
  if not ok then return false, why end
  local name = t.ready
  base.place(force, name, pos)
  t.ready = nil
  production.with_harvester(force, name, pos)
  return true
end

-- A wall line's segment (shared.WALL_LINE): the first the one bought, each after it its price now. Returns ok, why,
-- what it cost.
function production.place_line(force, tab, pos)
  local t = of(force)[tab]
  if not (t.ready and shared.WALL_LINE[t.ready]) then return production.place(force, tab, pos) end
  local name = t.ready
  local ok, why = base.can_place(force, name, pos)
  if not ok then return false, why end
  local cost = 0
  if t.line_laid then
    cost = price(name).cost
    if not ledger.spend(force, cost, name) then return false, "funds" end
  end
  base.place(force, name, pos)
  t.line_laid = (t.line_laid or 0) + 1
  return true, nil, cost
end
-- A wall line ended (its cursor cleared): the bought wall spent if any segment was laid.
function production.end_line(force, tab)
  local t = of(force)[tab]
  if t.ready and shared.WALL_LINE[t.ready] and t.line_laid then t.ready = nil end
  t.line_laid = nil
end

-- How far the tab's current item is, 0 to 1.
function production.share(force, tab)
  local t = of(force)[tab]
  if t.ready then return 1 end
  local name = t.queue[1]
  if not name then return 0 end
  return (t.prog[1] or 0) / price(name).time
end

-- How many of a tab's queue train at once: its producers, up to shared.PRODUCERS.max (one for a structure or item tab).
-- (A buyer keeps its queue this deep at least: the AI held one a tab when short and its second bunkhouse stood idle,
-- its rush gone from 3.5 minutes to none, match.sh seed 101.)
function production.capacity(force, tab)
  if shared.STRUCTURE_TABS[tab] or shared.ITEM_TABS[tab] then return 1 end
  return math.max(1, math.min(#producers(force, tab), shared.PRODUCERS.max))
end

-- The items in a line now: {name, share} each, the queue's first (as many as the tab's producers counted).
function production.lines(force, tab)
  local t = of(force)[tab]
  local out = {}
  local n = production.capacity(force, tab)
  for k = 1, math.min(n, #t.queue) do out[k] = {name = t.queue[k], share = (t.prog[k] or 0) / price(t.queue[k]).time} end
  return out
end

-- A refinery comes with its first harvester (C&C's rule): its side's own (shared.REFINERIES). Also a mission's start.
function production.with_harvester(force, name, pos)
  local hv = shared.REFINERIES[name]
  if hv and shared.HARVESTERS[hv] then
    local s = game.surfaces.nauvis
    local at = s.find_non_colliding_position(hv, {pos.x, pos.y + 5}, 10, 0.5)
    if at then
      local e = s.create_entity{name = fog.born_as(force, hv, at), position = at, force = force}
      if e then
        local id = registry.add(e)
        registry.order(id, {kind = "harvest"})
        if production.on_spawn then production.on_spawn(force, hv) end
      end
    end
  end
end

return production
