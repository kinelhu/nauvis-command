-- Every unit and building of every side, under an id of our own that outlives its entity. A swap (fog.lua: an enemy out
-- of the player's sight becomes its invisible twin) destroys the entity and creates another, with a new unit_number;
-- what remembers a unit (selection, cards, control groups, the AI's squads) keeps its id, never its entity or number.
--   storage.reg = {next, rec = {[id] = rec}, of = {[unit_number] = id}, swaps}
--   rec = {id, e, base, kind ("unit" | "building"), hidden, sight (tiles or nil), spec (its order, orders.lua)}
local shared = require("shared")

local reg = {}
local SUF = shared.TWIN_SUFFIX

-- Set by control.lua: orders.build, which turns an order's spec into a command (registry does not require orders).
reg.builder = nil
-- Called with a rec after each swap (fog.lua's memory of buildings).
reg.on_swap = {}

function reg.init()
  storage.reg = storage.reg or {next = 1, rec = {}, of = {}, swaps = 0}
end

local function R() return storage.reg end

local function base_of(name)
  if name:sub(-#SUF) == SUF then return name:sub(1, -#SUF - 1), true end
  return name, false
end

function reg.add(e)
  local r = R()
  local un = e.unit_number
  if r.of[un] then return r.of[un] end
  local id = r.next
  r.next = id + 1
  local base, hidden = base_of(e.name)
  local class = shared.SIGHT_OF[base]
  -- (A car is a unit to everyone (selection, orders, sight, the AI); its mover says the driver moves it:
  -- scripts/drive.lua, shared.MOVER.)
  local car = e.type == "car"
  r.rec[id] = {id = id, e = e, base = base, hidden = hidden, kind = (e.type == "unit" or car) and "unit" or "building",
    mover = car and "car" or nil, sight = class and shared.SIGHT[class] or nil}
  r.of[un] = id
  if car then
    r.cars = r.cars or {}; r.cars[id] = true
    -- (Its force's colour: shared.TEAM, scripts/teamcolour.lua; a car takes its own colour, not its force's.)
    if e.force then e.color = e.force.color end
  end
  return id
end

-- The cars alone (shared.MOVER), for the driver and the guns each tick: listing every record each tick, buildings and
-- all, cost 0.45 ms a tick with no car on the map, scenario traffic.
function reg.each_car()
  local r = R()
  local out = {}
  if not r.cars then return out end
  for id in pairs(r.cars) do
    local rec = r.rec[id]
    if rec and rec.e.valid then out[#out + 1] = rec else r.cars[id] = nil end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- The entity and its record, or nil once it is gone.
function reg.get(id)
  local rec = R().rec[id]
  if rec and rec.e.valid then return rec.e, rec end
  return nil, rec
end

function reg.rec(id) return R().rec[id] end
-- Shut down (a favour's EMP or sabotage, favours.lua): rec.off_until, a tick.
function reg.off(id)
  local r = R().rec[id]
  return r ~= nil and r.off_until ~= nil and game.tick < r.off_until
end

-- An attack's target and its record, if any: an id of ours (spec.target), or any entity named outright (spec.entity:
-- force-fire, on a wall, a rock, a tree, a unit of one's own).
function reg.target(spec)
  if spec.entity then
    local e = spec.entity
    if e.valid then local id = reg.id(e); return e, id and R().rec[id] end
    return nil
  end
  if spec.target then return reg.get(spec.target) end
end
function reg.id(e) return e and e.valid and e.unit_number and R().of[e.unit_number] or nil end

-- A group's pace (the mechanics consult's item 8): an order's cap (tiles a second) is the unit's top speed while the
-- order stands, its slowest member's, so a mixed group arrives together; an order without one gives the unit back its
-- own. (A car's cap is the driver's to read: rec.cap.)
local function pace(e, rec, spec)
  rec.cap = spec and spec.cap or nil
  if rec.mover ~= "car" and e.type == "unit" then
    local own = prototypes.entity[e.name].speed
    e.speed = rec.cap and math.min(own, rec.cap / 60) or own
  end
end
reg.pace = pace

-- Its order: kept (a swap gives it again) and given.
function reg.order(id, spec)
  local e, rec = reg.get(id)
  if not e then return false end
  if reg.before_order and reg.before_order(rec, spec) then return true end
  -- (Its entity read again: a hook may have remade it, stand.lua's standing man set walking.)
  e = rec.e
  if not (e and e.valid) then return false end
  rec.spec, rec.retries, rec.queue = spec, 0, nil
  pace(e, rec, spec)
  if rec.mover == "car" then if reg.car_order then reg.car_order(rec, spec) end
  elseif e.commandable then e.commandable.set_command(reg.builder(spec, id)) end
  return true
end

function reg.forget_id(id)
  local r = R()
  local rec = r.rec[id]
  if not rec then return end
  for un, i in pairs(r.of) do if i == id then r.of[un] = nil end end
  r.rec[id] = nil
end

function reg.forget(un)
  local r = R()
  local id = r.of[un]
  if id then r.of[un] = nil; r.rec[id] = nil end
  return id
end

-- Every live record (dead ones dropped as met: an entity destroyed without an event leaves its record invalid).
function reg.each()
  local r = R()
  local out = {}
  for id, rec in pairs(r.rec) do
    if rec.e.valid then out[#out + 1] = rec else r.rec[id] = nil end
  end
  return out
end

-- A record's form changed (nil, or a suffix such as "-dug"): its entity remade under it, hidden or not as it was.
function reg.reform(rec, form)
  if rec.form == form then return rec.e end
  rec.form = form
  return reg.swap(rec, rec.hidden, true)
end
-- Set by a module that holds an order back (digin.lua: a dug-in man gets up first): returns true when it took the order.
reg.before_order = nil

-- The entity swapped for its twin (to_hidden) or back: same place, force, facing, health and order. force: remade even
-- as it is (a new form, reg.reform). at: remade there instead (orders.unstick's frozen walker).
function reg.swap(rec, to_hidden, force_, at)
  local r = R()
  local e = rec.e
  if not e.valid or (rec.hidden == to_hidden and not force_) then return e end
  local s, pos, force, health, dir, old = e.surface, at or e.position, e.force, e.health, e.direction, e.unit_number
  -- (A car's motion carried over: heading, speed, turret; scenario carswap: 0.000 tiles off a control after 10.)
  local car = e.type == "car"
  local o, sp, turret = car and e.orientation, car and e.speed, car and e.relative_turret_orientation
  local uo = e.type == "unit" and e.orientation
  e.destroy()
  r.of[old] = nil
  -- (No build smoke: a created building puffs dust by default, seen at every swap in fog probe v2.)
  -- (Its form, if it has one: the dug-in trooper is rec.base .. "-dug", and its twin that and the suffix.)
  local body = rec.base .. (rec.form or "")
  local n = s.create_entity{name = to_hidden and body .. SUF or body, position = pos, force = force, direction = dir,
    create_build_effect_smoke = false}
  if not n then r.rec[rec.id] = nil; return nil end
  n.health = health
  -- (And its force's colour: the twin is a new car, and it came back in the engine's default, red, the shot.)
  if car then n.orientation, n.speed, n.relative_turret_orientation = o, sp, turret; n.color = n.force.color end
  -- (A man's facing too: a unit's direction reads north whatever it faces, its orientation is its facing, the probe
  -- facingprobe; remade by its direction, every man swapped, standing or out of the fog, faced north, Fable's lineup.)
  if not car and uo then n.orientation = uo end
  rec.e, rec.hidden = n, to_hidden
  r.of[n.unit_number] = rec.id
  r.swaps = r.swaps + 1
  if rec.spec then pace(n, rec, rec.spec) end
  if rec.spec and n.commandable and rec.mover ~= "car" then n.commandable.set_command(reg.builder(rec.spec, rec.id)) end
  for _, f in pairs(reg.on_swap) do f(rec) end
  return n
end

return reg
