-- Vehicles as the engine's cars, driven by script (shared.MOVER; the car model's gate, DESIGN.md, and its driver,
-- tests/ert-sim/drive.lua, measured there: 96% of orders arrived on the Trucks map, deterministic).
--   A car's way: the engine's pathfinder over the map's layers only (trees, buildings, water: traffic is the driver's),
--   its box padded PAD off shores (none from a start by water; once more with the box halved if that finds none);
--   followed by pure pursuit, turned at most its mover's `turn` a tick, slowed for a sharp turn and on the last tiles.
--   Traffic, the author's way: head-on, both drive on at a crawl, each slid to its own right ; catching a slower one
--   away from water, slid left past it; a parked car in its way asked to pull aside; two at a standoff past NUDGE_AFTER
--   ticks slid apart, slowly; braking for the rest in a cone ahead, the lower id first; stuck (no progress for STUCK
--   ticks): it backs off, turning, and asks again.
--   rec.dv = {state ("idle" | "wait-path" | "drive" | "back"), goal, radius, path, wp, mark, best, best_wp, waited, ...}
--   storage.drive = {req = {[request id] = rec id}, queue = {rec ids}, out}
local shared = require("shared")
local relief = require("scripts.missions.relief")
local registry = require("scripts.registry")

local drive = {}

local SLOW, ARRIVE, STUCK, BACK, WAIT = 0.035, 2, 120, 50, 240
local REVERSE = 15   -- tiles: a goal behind it within this, it backs there
local LOOK, CONE, GAP, PAD = 4, 0.11, 3.2, 0.8
local KEEP_RIGHT, ASIDE, MAKEWAY = 0.08, 4.5, 30
local SLIP, SLIP_NEAR = 0.05, 4.2
local NUDGE, NUDGE_AFTER, NUDGE_FOR = 0.04, 90, 20
local MAXREQ = 4
local NOPATH_TRIES = 3
local RUN_IN, COAST_ON = 6, 75
local WIDEN, WIDEN_MAX = 0.7, 3
local DETOUR, DETOUR_ADD, TIGHTER, TURNS_BACK = 1.6, 10, 0.8, 10

function drive.init() storage.drive = storage.drive or {req = {}, queue = {}, out = 0} end
local function D() return storage.drive end

local function ang(dx, dy) return (math.atan2(dx, -dy) / (2 * math.pi)) % 1 end
local function diff(a, b) return ((a - b + 0.5) % 1) - 0.5 end
local function max_speed(rec)
  local s = shared.STATS[rec.base]
  local v = s and s.speed or 6
  -- (A group's pace: its order's cap, its slowest member's.)
  if rec.cap and rec.cap < v then v = rec.cap end
  return shared.per_tick(v)
end
local function mover(rec) return shared.MOVER[rec.base] end

function drive.is_car(rec) return rec and rec.mover == "car" end

local function dv(rec)
  rec.dv = rec.dv or {state = "idle", waited = 0}
  return rec.dv
end

local function water_near(s, p, r)
  return s.count_tiles_filtered{position = p, radius = r, collision_mask = "water_tile", limit = 1} > 0
end

-- The clearance grid (docs/reviews/2026-11-28-rts-traffic-research.md, C): each tile's distance to the nearest water,
-- capped at CLEAR_CAP, made once per map on first use by a two-pass chamfer over the water tiles (derived from the
-- tiles alone, so every machine makes the same; kept out of storage, made again after a load).
local CLEAR_CAP = 12
local clear = nil
local function build_clear(s)
  if storage.off and storage.off.profile then drive.profile = helpers.create_profiler() end
  local h = (storage.mission and storage.mission.half) or 225
  local n = 2 * h
  local g = {}
  for i = 0, n * n - 1 do g[i] = CLEAR_CAP end
  for _, t in pairs(s.find_tiles_filtered{area = {{-h, -h}, {h, h}}, collision_mask = "water_tile"}) do
    local x, y = t.position.x + h, t.position.y + h
    if x >= 0 and y >= 0 and x < n and y < n then g[y * n + x] = 0 end
  end
  -- (A cliff's square a wall as water is: the driver's 0.8 off a shore, off a cliff too; the maps consult.)
  relief.each_wall(function(x0, y0, size)
    for dx = 0, size - 1 do for dy = 0, size - 1 do
      local x, y = x0 + dx + h, y0 + dy + h
      if x >= 0 and y >= 0 and x < n and y < n then g[y * n + x] = 0 end
    end end
  end)
  for _, b in ipairs((storage.sites and storage.sites.boxes) or {}) do
    for x = math.floor(b[1]), math.ceil(b[3]) - 1 do for y = math.floor(b[2]), math.ceil(b[4]) - 1 do
      local ix, iy = x + h, y + h
      if ix >= 0 and iy >= 0 and ix < n and iy < n then g[iy * n + ix] = 0 end
    end end
  end
  local D2 = 1.41
  for y = 0, n - 1 do for x = 0, n - 1 do
    local k = y * n + x
    local v = g[k]
    if x > 0 then v = math.min(v, g[k - 1] + 1) end
    if y > 0 then
      v = math.min(v, g[k - n] + 1)
      if x > 0 then v = math.min(v, g[k - n - 1] + D2) end
      if x < n - 1 then v = math.min(v, g[k - n + 1] + D2) end
    end
    g[k] = v
  end end
  for y = n - 1, 0, -1 do for x = n - 1, 0, -1 do
    local k = y * n + x
    local v = g[k]
    if x < n - 1 then v = math.min(v, g[k + 1] + 1) end
    if y < n - 1 then
      v = math.min(v, g[k + n] + 1)
      if x < n - 1 then v = math.min(v, g[k + n + 1] + D2) end
      if x > 0 then v = math.min(v, g[k + n - 1] + D2) end
    end
    g[k] = v
  end end
  clear = {g = g, h = h, n = n, tick = game.tick}
  if drive.profile then drive.profile.stop(); log({"", "ert clearance grid built: ", drive.profile}) end
end
function drive.clearance(s, x, y)
  if not clear then build_clear(s) end
  local ix, iy = math.floor(x) + clear.h, math.floor(y) + clear.h
  if ix < 0 or iy < 0 or ix >= clear.n or iy >= clear.n then return 0 end
  return clear.g[iy * clear.n + ix]
end
function drive.reset_clearance() clear = nil end
-- Made at a mission's start, with the map's dressing (133 ms once: made on a car's first drive, it was a hitch).
function drive.prepare(s) clear = nil; build_clear(s) end

-- A hull's need: its half-width and a margin.
local function need(e)
  local b = e.prototype.collision_box
  return math.max(b.right_bottom.x - b.left_top.x, b.right_bottom.y - b.left_top.y) / 2 + 1.5
end

-- A point moved to the nearest with the clearance its hull needs, searched in rings (goals on a shore pinned their
-- car: round four).
-- (Where a hull can stand, too: the grid knows water, not trees or buildings, and points moved into a copse left
-- their cars with no path, 82 to 111 in 5 minutes, scenario traffic.)
local function stands(s, name, q) return s.can_place_entity{name = name, position = q, force = "player"} end

local function snap(s, p, want, name)
  -- (Where the hull stands, too, not only off the water: a goal at a site's middle, inside its blocker since the
  -- blockers, had no way to it, and Squatter's Rights' buggy, sent at the derrick, stood "no-path" for good.)
  if drive.clearance(s, p.x, p.y) >= want and stands(s, name, p) then return p end
  for r = 1, 10 do
    local best, bc
    for i = 0, 15 do
      local a = i / 16 * 2 * math.pi
      local q = {x = p.x + math.cos(a) * r, y = p.y + math.sin(a) * r}
      local c = drive.clearance(s, q.x, q.y)
      if c >= want and (not bc or c > bc) and stands(s, name, q) then best, bc = q, c end
    end
    if best then return best end
  end
  return p
end

-- The path's waypoints pushed off shores along the clearance's rise, to the hull's need; and where there is room
-- for two hulls, a lane: a step to the right of the way, so two-way traffic meets apart (C.1, C.2).
local function shape(s, path, e)
  local want = need(e)
  local lane = want * 2 + 1
  local out = {}
  for i, w in ipairs(path) do
    local p = {x = w.position.x, y = w.position.y}
    for _ = 1, 6 do
      local c = drive.clearance(s, p.x, p.y)
      if c >= want then break end
      local gx = drive.clearance(s, p.x + 1, p.y) - drive.clearance(s, p.x - 1, p.y)
      local gy = drive.clearance(s, p.x, p.y + 1) - drive.clearance(s, p.x, p.y - 1)
      local gl = math.sqrt(gx * gx + gy * gy)
      if gl < 0.01 then break end
      local q = {x = p.x + gx / gl, y = p.y + gy / gl}
      if not stands(s, e.name, q) then break end
      p = q
    end
    local nx = path[math.min(#path, i + 1)].position
    local pv = path[math.max(1, i - 1)].position
    local dx, dy = nx.x - pv.x, nx.y - pv.y
    local dl = math.sqrt(dx * dx + dy * dy)
    if dl > 0.1 and i > 1 and i < #path and drive.clearance(s, p.x, p.y) >= lane and not (storage.off and storage.off.lanes) then
      -- (Right of the way: the way turned a quarter clockwise, Factorio's y down.)
      local rx, ry = -dy / dl, dx / dl
      local off = math.min(2, drive.clearance(s, p.x, p.y) - want - 1)
      local q = {x = p.x + rx * off, y = p.y + ry * off}
      -- (Where the hull stands shifted at its neighbours too, two either side: shifted at one waypoint and not at the
      -- next, by a gap's edge, the way cut across the gap's corner and the hull stuck on it, scenario roadspin.)
      local ok = drive.clearance(s, q.x, q.y) >= want and stands(s, e.name, q)
      for j = math.max(1, i - 2), math.min(#path, i + 2) do
        if not ok then break end
        if j ~= i then
          local w2 = path[j].position
          ok = stands(s, e.name, {x = w2.x + rx * off, y = w2.y + ry * off})
        end
      end
      if ok then p = q end
    end
    out[i] = {position = p}
  end
  return out
end

local function send(rec, tick)
  local e, v = rec.e, rec.dv
  local b = e.prototype.collision_box
  local pad = water_near(e.surface, e.position, 3) and 0 or PAD
  -- (Its second ask, the first finding none: its own box as it lies, no pad. Halved, as it was, the way went through
  -- slits a hull cannot pass, a harvester's 2.6 tiles between its base's buildings, and it pressed on a corner, backed
  -- and asked the same way for 50 s, corners 66, tools/snap.py.)
  local k = (v.shrink and storage.off and storage.off.trueshrink) and 0.5 or 1
  -- (Stuck again at a spot: each time a wider berth, WIDEN a step, up to WIDEN_MAX steps; the same way asked again
  -- stuck it at the same corner: 71% of the cars' time at a stand was backing off, tools/drivelog.py.)
  if not v.shrink then pad = pad + math.min(WIDEN_MAX, v.widen or 0) * WIDEN end
  if v.shrink or v.nopad then pad = 0 end
  -- (A square as wide as its hull's diagonal, not its box as it lies: the pathfinder's box does not turn, and a long
  -- hull turning on a way's corner swept past it into the building: 2,315 of 11,900 stalls in four mirror games stood
  -- by a base building, the vehicle bay and the command post the most, tools/drivelog.py.)
  local r = math.sqrt(math.max(b.left_top.x ^ 2, b.right_bottom.x ^ 2) + math.max(b.left_top.y ^ 2, b.right_bottom.y ^ 2))
  if (storage.off and storage.off.square) or v.shrink then r = nil end
  local box = r and {{-r * k - pad, -r * k - pad}, {r * k + pad, r * k + pad}}
    or {{b.left_top.x * k - pad, b.left_top.y * k - pad}, {b.right_bottom.x * k + pad, b.right_bottom.y * k + pad}}
  local start = e.surface.find_non_colliding_position(e.name, e.position, 6, 0.5) or e.position
  local id = e.surface.request_path{
    bounding_box = box,
    collision_mask = {layers = {object = true, water_tile = true}}, start = start, goal = v.goal, force = e.force,
    radius = math.max(0.5, (v.radius or ARRIVE) - 0.5), entity_to_ignore = e,
    pathfind_flags = {cache = false, prefer_straight_paths = true, low_priority = false}}
  D().req[id] = rec.id
  D().out = D().out + 1
  D().reqs = (D().reqs or 0) + 1
  D().req_wait = (D().req_wait or 0) + (tick - (v.asked_at or tick))
  v.asked = tick
end

-- The driver's diary (storage.drive.log, the newest LOG_MAX; the author, spectating forest 4242: harvesters jittering
-- by a building, vehicles stuck in crammed bases): each back-off, no-way and make-way, with its car, goal, place and
-- what stands nearest it that is no car; and each kind's ticks under way at a standstill (storage.drive.lost).
local LOG_MAX = 20000
local function note(rec, kind)
  local d = D()
  d.log = d.log or {}
  if #d.log >= LOG_MAX then return end
  local e, v = rec.e, rec.dv or {}
  local p = e.position
  local near, nd
  for _, o in pairs(e.surface.find_entities_filtered{position = p, radius = 5}) do
    if o ~= e and o.valid and o.type ~= "car" and o.type ~= "resource" and o.type ~= "corpse" and o.name ~= "ert-fog-eye" then
      local q = o.position
      local dd = (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2
      if not nd or dd < nd then near, nd = o.name, dd end
    end
  end
  d.log[#d.log + 1] = {t = game.tick, id = rec.id, base = rec.base, force = e.force.name, kind = kind, x = p.x, y = p.y,
    gx = v.goal and v.goal.x, gy = v.goal and v.goal.y, order = rec.spec and rec.spec.kind, near = near}
end
drive.note = note

local function ask(rec)
  local v = rec.dv
  v.state = "wait-path"
  v.asked_at = game.tick
  local q = D().queue
  q[#q + 1] = rec.id
end

local function pump(tick)
  local d = D()
  while d.out < MAXREQ and #d.queue > 0 do
    local id = table.remove(d.queue, 1)
    local e, rec = registry.get(id)
    if e and rec.dv and rec.dv.state == "wait-path" and rec.dv.goal then send(rec, tick) end
  end
end

-- A drive to a point (an order's walk): its goal, how near counts, and why (the order's kind: gunnery reads it).
function drive.go(rec, pos, radius)
  local v = dv(rec)
  v.last = nil
  if rec.e.valid and not (storage.off and storage.off.shape) then pos = snap(rec.e.surface, pos, need(rec.e), rec.e.name) end
  v.goal, v.radius, v.path, v.wp, v.shrink, v.nopad, v.detour = {x = pos.x, y = pos.y}, radius or ARRIVE, nil, 1, nil, nil, nil
  -- (Reverse: a goal within REVERSE tiles behind it, more than a third of a turn off its heading, it backs there, its
  -- turret its own: the mechanics consult's item 4, a tank backing off rocket troopers with its gun on them.)
  local e = rec.e
  v.reverse = nil
  if e.valid then
    local q = e.position
    local dx, dy = pos.x - q.x, pos.y - q.y
    if dx * dx + dy * dy <= REVERSE * REVERSE and math.abs(diff(ang(dx, dy), e.orientation)) > 1 / 3 then
      -- (Only with the straight line clear: backing, it steers at its goal, not along a path.)
      local ok = true
      for k = 1, 6 do
        if drive.clearance(e.surface, q.x + dx * k / 6, q.y + dy * k / 6) < 1.5 then ok = false; break end
      end
      v.reverse = ok or nil
    end
  end
  v.mark, v.best, v.best_wp, v.waited, v.since = game.tick, math.huge, 0, 0, game.tick
  v.widen = nil
  ask(rec)
end

function drive.stop(rec)
  local v = dv(rec)
  v.goal, v.path, v.state = nil, nil, "idle"
  if rec.e.valid then rec.e.speed = 0 end
end
-- Its target gone: it rolls on and slows (shared.CRUSH.coast a tick), as a tank does, not halts on the spot.
function drive.coast(rec)
  local v = dv(rec)
  -- (On at a running pace COAST_ON ticks first: from its run-in's slow pace a coast alone stopped it a tile short of
  -- the man it had just crushed, scenario crush.)
  v.goal, v.path, v.state, v.coast_on = nil, nil, "coast", game.tick + COAST_ON
end

-- An order (registry.order's, for a car): its spec becomes a drive, or a stand.
function drive.order(rec, spec)
  local kind = spec.kind
  -- (A harvester's leg, trucks.lua's, is a move: the Engineer's harvester is a car, Grubstake's truck a unit.)
  if (kind == "move" or kind == "attackmove" or kind == "harvest") and spec.pos then
    drive.go(rec, spec.pos, math.max(ARRIVE, spec.radius or 1))
  elseif kind == "attack" and (spec.target or spec.entity) then
    local t = registry.target(spec)
    if t then drive.go(rec, t.position, ARRIVE) else drive.stop(rec) end
  else
    drive.stop(rec)
  end
end

-- A path's length from p, along its waypoints.
local function length(path, p)
  local L, q = 0, p
  for _, w in ipairs(path) do
    local r = w.position
    L = L + math.sqrt((r.x - q.x) ^ 2 + (r.y - q.y) ^ 2)
    q = r
  end
  return L
end

function drive.on_path(ev)
  local d = D()
  local id = d.req[ev.id]
  if not id then return end
  d.req[ev.id] = nil
  d.out = math.max(0, d.out - 1)
  local e, rec = registry.get(id)
  if not (e and rec.dv) then return end
  local v = rec.dv
  -- (A late answer: stopped, coasting or given a new goal since, it is not this path's. One that set "drive" with no
  -- goal left crashed the driver, match.sh on a generated map, seed 31337.)
  if v.state ~= "wait-path" or not v.goal then return end
  if ev.try_again_later then ask(rec); return end
  local way = ev.path
  -- (A long way round that turns back, more than DETOUR times the straight line and DETOUR_ADD tiles, and farther from
  -- the goal TURNS_BACK tiles along it than at its start: asked once more with its square unpadded, and that way taken
  -- if it is shorter by a fifth. (Any long way so asked, the bench's base drives arrived 79% for 90%: through the slits
  -- between buildings the padding keeps them out of.) The padded square found no way through a gap a hull passes, a
  -- column's tanks on a wooded road turned back into their own infantry for a way 150 tiles round, backed and turned
  -- there, and asked again: the trailer's napalm shot, the author; scenario roadspin.)
  if v.nopad then
    v.nopad = nil
    local keep = v.detour
    v.detour = nil
    if keep and not (way and length(way, e.position) < keep.len * TIGHTER) then way = keep.path end
  elseif way and not v.shrink and (v.widen or 0) == 0 and not (storage.off and storage.off.detour) then
    local q = e.position
    local L = length(way, q)
    local d0 = math.sqrt((v.goal.x - q.x) ^ 2 + (v.goal.y - q.y) ^ 2)
    -- (Where it is TURNS_BACK tiles along the way.)
    local back, run, prev = false, 0, q
    for _, w in ipairs(way) do
      local r = w.position
      run = run + math.sqrt((r.x - prev.x) ^ 2 + (r.y - prev.y) ^ 2)
      prev = r
      if run >= TURNS_BACK then back = (r.x - v.goal.x) ^ 2 + (r.y - v.goal.y) ^ 2 > d0 * d0; break end
    end
    if back and L > DETOUR * d0 + DETOUR_ADD then
      v.detour, v.nopad = {path = way, len = L}, true
      ask(rec)
      return
    end
  end
  -- (None with a wider berth: the plain one again first, then its own box.)
  if not way and (v.widen or 0) > 0 then v.widen = 0; ask(rec); return end
  if not way and not v.shrink and v.goal then v.shrink = true; ask(rec); return end
  v.shrink = nil
  if not way then
    -- (No way there: it backs off and asks again, NOPATH_TRIES times, each back longer; then it stands, and the order
    -- is done, as a unit's walk that gives up. Standing at the first no-path, a harvester whose leg never changed stood
    -- for good, the author watching 8080.)
    v.nopath = (v.nopath or 0) + 1
    note(rec, v.nopath <= NOPATH_TRIES and "no-way" or "no-way, given up")
    if v.nopath <= NOPATH_TRIES then
      v.state, v.back_until = "back", game.tick + BACK * v.nopath
      return
    end
    v.state, v.goal, v.path, v.last, v.nopath = "idle", nil, nil, "no-path", nil
    D().gave_up = (D().gave_up or 0) + 1
    e.speed = 0
    return
  end
  v.nopath = nil
  local shaped = (storage.off and storage.off.shape) and way or shape(e.surface, way, e)
  v.path, v.wp, v.state, v.best_wp, v.mark = shaped, 1, "drive", 0, game.tick
end

-- Cars by cells, each second tick, for traffic.
local CELL = 8
local grid = {}
local function regrid(cars)
  grid = {}
  for _, rec in ipairs(cars) do
    local p = rec.e.position
    local k = math.floor(p.x / CELL) * 4096 + math.floor(p.y / CELL)
    local g = grid[k]
    if not g then g = {}; grid[k] = g end
    g[#g + 1] = rec
  end
end
local function near(p)
  local out = {}
  local cx, cy = math.floor(p.x / CELL), math.floor(p.y / CELL)
  for dx = -1, 1 do for dy = -1, 1 do
    local g = grid[(cx + dx) * 4096 + cy + dy]
    if g then for _, d in ipairs(g) do out[#out + 1] = d end end
  end end
  return out
end

local function blocker(rec)
  local e = rec.e
  local p, o = e.position, e.orientation
  local best, bd
  for _, d in ipairs(near(p)) do
    if d ~= rec and d.e.valid then
      local q = d.e.position
      local dx, dy = q.x - p.x, q.y - p.y
      local dist = math.sqrt(dx * dx + dy * dy)
      if dist < GAP + 2.5 and math.abs(diff(ang(dx, dy), o)) < CONE + (dist < GAP and 0.12 or 0) then
        if not bd or dist < bd then best, bd = d, dist end
      end
    end
  end
  local away = false
  if best then
    local q, od = best.e.position, best.e.orientation * 2 * math.pi
    away = math.sin(od) * best.e.speed * (q.x - p.x) - math.cos(od) * best.e.speed * (q.y - p.y) > 0.01
  end
  return best, bd, away
end

local function make_way(d, rec)
  local p, q = rec.e.position, d.e.position
  local o = rec.e.orientation * 2 * math.pi
  local rx, ry = math.cos(o), math.sin(o)
  local side = (q.x - p.x) * rx + (q.y - p.y) * ry >= 0 and 1 or -1
  for _, sgn in ipairs({side, -side}) do
    local to = {x = q.x + rx * ASIDE * sgn, y = q.y + ry * ASIDE * sgn}
    if d.e.surface.can_place_entity{name = d.e.name, position = to, force = d.e.force} then
      drive.go(d, to, ARRIVE)
      d.dv.aside = true
      return
    end
  end
end

-- A slide by teleport, which no collision stops: only onto dry ground and where no other vehicle stands within its
-- box's reach (unchecked, slid hulls stood inside each other: 2 pairs in scenario jam A).
local function slide(e, p, dx, dy)
  local to = {x = p.x + dx, y = p.y + dy}
  local tile = e.surface.get_tile(to.x, to.y)
  if not tile.valid or tile.collides_with("water_tile") then return end
  local b = e.prototype.collision_box
  local r = math.max(b.right_bottom.x - b.left_top.x, b.right_bottom.y - b.left_top.y)
  for _, o in pairs(e.surface.find_entities_filtered{position = to, radius = r, type = "car"}) do
    if o ~= e and o.valid then
      local q = o.position
      if (q.x - to.x) ^ 2 + (q.y - to.y) ^ 2 < (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 then return end
    end
  end
  -- (Nor into a building or a prop: its blocker, the building itself or the prop. Unchecked, a buggy jammed at skirmish
  -- 2024's crossroads slid into a petrol station's lot and stood drawn over its roof, scenario lots.)
  for _, o in pairs(e.surface.find_entities_filtered{area = {{to.x + b.left_top.x, to.y + b.left_top.y}, {to.x + b.right_bottom.x, to.y + b.right_bottom.y}},
    type = {"simple-entity", "simple-entity-with-force"}}) do
    if o.valid and (o.type == "simple-entity-with-force" or o.name:find("^ert%-block%-") or o.prototype.collision_mask.layers.object) then return end
  end
  e.teleport(to)
end

-- Its own infantry step aside (C&C's): each YIELD_EVERY ticks under way, every man of its side or a friend's in a circle
-- just before its front is slid YIELD_STEP across its way, away from its line, where he fits. Unmoved, a man in a
-- car's way stood his ground, the car stuck, backed, asked the same way and stuck again: 2,943 of 11,900 stalls in four
-- mirror games had a man nearest, tools/drivelog.py.
local YIELD_EVERY, YIELD_STEP, YIELD_R = 4, 0.3, 1.7
local function yield(rec, e, p, tick)
  if tick % YIELD_EVERY ~= rec.id % YIELD_EVERY or (storage.off and storage.off.yield) then return end
  local b = e.prototype.collision_box
  local o = e.orientation * 2 * math.pi
  local fx, fy = math.sin(o), -math.cos(o)
  local back = e.speed < 0
  if back then fx, fy = -fx, -fy end
  local lead = math.max(b.right_bottom.y, -b.left_top.y) + YIELD_R * 0.6
  local c = {x = p.x + fx * lead, y = p.y + fy * lead}
  for _, m in pairs(e.surface.find_entities_filtered{position = c, radius = YIELD_R, type = "unit"}) do
    if m.valid and (m.force == e.force or m.force.get_friend(e.force)) then
      local mid = registry.id(m)
      local mr = mid and registry.rec(mid)
      local st = mr and shared.STATS[mr.base]
      if st and st.armour == "infantry" and not shared.AIR[mr.base] then
        local q = m.position
        -- (Across the car's way, to the side he already stands on.)
        local side = (q.x - p.x) * -fy + (q.y - p.y) * fx >= 0 and 1 or -1
        local to = {x = q.x - fy * side * YIELD_STEP, y = q.y + fx * side * YIELD_STEP}
        if e.surface.can_place_entity{name = m.name, position = to, force = m.force} then
          m.teleport(to)
          D().yielded = (D().yielded or 0) + 1
        end
      end
    end
  end
end

local function step(rec, tick)
  local e, v = rec.e, rec.dv
  if not v or v.state == "idle" then if v then e.speed = 0 end return end
  if v.state == "coast" then
    if tick < (v.coast_on or 0) then e.speed = math.max(e.speed, max_speed(rec) * 0.6); return end
    e.speed = e.speed * shared.CRUSH.coast
    if math.abs(e.speed) < 0.01 then e.speed = 0; v.state = "idle" end
    return
  end
  if v.state == "wait-path" then e.speed = 0; return end
  local m = mover(rec)
  local TURN, MAX = m.turn, max_speed(rec)
  local p = e.position
  if v.state == "back" then
    e.speed = -SLOW
    e.orientation = (e.orientation + TURN * (rec.id % 2 == 0 and 1 or -1)) % 1
    if tick >= v.back_until then if v.goal then ask(rec) else v.state = "idle"; e.speed = 0 end end
    return
  end
  local gx, gy = v.goal.x - p.x, v.goal.y - p.y
  local gd = math.sqrt(gx * gx + gy * gy)
  -- (An attack's goal is its target, followed: within range it stops, gunnery firing; a crusher on infantry drives in.)
  local spec = rec.spec
  if spec and spec.kind == "attack" then
    local t, trec = registry.target(spec)
    if not t then drive.coast(rec); return end
    local crush = shared.CRUSH.crushers[rec.base] and trec and shared.STATS[trec.base] and shared.STATS[trec.base].armour == "infantry"
    local tp = t.position
    if not crush and (tp.x - p.x) ^ 2 + (tp.y - p.y) ^ 2 <= ((shared.STATS[rec.base].range or 10) - 1) ^ 2 then e.speed = 0; return end
    if (tp.x - v.goal.x) ^ 2 + (tp.y - v.goal.y) ^ 2 > 25 and tick - (v.since or 0) > 60 then drive.go(rec, tp, ARRIVE); return end
    -- (A crusher within RUN_IN of its man drives straight at him and on, no path, no arrival: stopping within ARRIVE of
    -- him, as any drive does, it stood at his side and never had him at its front, film-crush.)
    if crush and (tp.x - p.x) ^ 2 + (tp.y - p.y) ^ 2 < RUN_IN * RUN_IN then
      local m = mover(rec)
      local turn = diff(ang(tp.x - p.x, tp.y - p.y), e.orientation)
      e.orientation = (e.orientation + math.max(-m.turn * 1.5, math.min(m.turn * 1.5, turn))) % 1
      e.speed = math.abs(turn) > 0.15 and SLOW or math.max(SLOW, max_speed(rec) * 0.6)
      v.mark = tick
      return
    end
  end
  -- (A lobber on an attack-move halts for a target in its range, to set up and fire: on the move it never fires.)
  local lst = shared.STATS[rec.base]
  if lst and lst.setup and spec and spec.kind == "attackmove" and rec.gun and rec.gun.target and rec.gun.target.valid then
    e.speed = 0
    v.mark = tick
    return
  end
  if gd <= (v.radius or ARRIVE) then
    e.speed = 0; v.state, v.goal, v.aside, v.last = "idle", nil, nil, "arrived"
    D().arrived = (D().arrived or 0) + 1
    return
  end
  local path = v.path
  -- (Close on its path for 5 s after it was stuck: following LOOK ahead it cut the corner of a town's ruin, backed,
  -- asked again and cut it again, for good, scenario crossing on seed 4242.)
  local look = tick < (v.tight_until or 0) and 1.5 or LOOK
  while v.wp < #path do
    local w = path[v.wp].position
    if (w.x - p.x) ^ 2 + (w.y - p.y) ^ 2 < look * look then v.wp = v.wp + 1 else break end
  end
  local t = path[v.wp].position
  local turn = diff(ang(t.x - p.x, t.y - p.y), e.orientation)
  if v.reverse then
    -- (Backing no nearer in STUCK ticks: it drives its path forward instead. Backing had no such check, and a harvester
    -- backing from its ore toward its dock pressed against its refinery's corner for good, scenario harvestpark.)
    if gd < v.best - 0.5 then v.best, v.mark = gd, tick end
    if tick - v.mark > STUCK then
      note(rec, "backing stuck")
      v.reverse, v.mark, v.best = nil, tick, math.huge
      return
    end
    -- Backing: its rear turned at its goal (within REVERSE: its path's waypoints, off the line by a cell, swung it 0.05
    -- turns, scenario reverse), at half speed at most.
    local gx2, gy2 = v.goal.x - p.x, v.goal.y - p.y
    local rt = diff((ang(gx2, gy2) + 0.5) % 1, e.orientation)
    e.orientation = (e.orientation + math.max(-TURN, math.min(TURN, rt))) % 1
    e.speed = -math.min(MAX * 0.5, math.max(SLOW, gd * 0.03))
    return
  end
  local d, dist, away
  if tick % 2 == rec.id % 2 then d, dist, away = blocker(rec); v.bl, v.bd, v.ba = d and d.id, dist, away
  else d = v.bl and registry.rec(v.bl); dist, away = v.bd, v.ba end
  if d and not (d.e and d.e.valid and d.dv) then d = nil end
  local parked = d and (d.dv.state == "idle" or d.dv.state == "wait-path")
  if parked then
    local q = d.e.position
    local side = math.sin(e.orientation * 2 * math.pi) * (q.y - p.y) + math.cos(e.orientation * 2 * math.pi) * (q.x - p.x)
    turn = turn + (side >= 0 and -1 or 1) * 0.09
    v.parked_for = (v.parked_for or 0) + 1
    if v.parked_for > MAKEWAY and d.dv.state == "idle" and dist < GAP * 1.3 and d.e.force == e.force then
      v.parked_for = 0
      note(d, "made way")
      make_way(d, rec)
    end
  else
    v.parked_for = 0
  end
  local headon = d and not parked and not away and d.e.speed > 0.01 and math.abs(diff(d.e.orientation, e.orientation)) > 0.3
  if headon then turn = turn + KEEP_RIGHT end
  e.orientation = (e.orientation + math.max(-TURN, math.min(TURN, turn))) % 1
  local speed = math.abs(turn) > 0.08 and SLOW or MAX
  speed = math.min(speed, math.max(SLOW, gd * 0.03))
  if parked and dist > GAP * 0.75 then d = nil; speed = SLOW end
  local o = e.orientation * 2 * math.pi
  if headon then
    speed = SLOW
    if dist < SLIP_NEAR then slide(e, p, math.cos(o) * SLIP, math.sin(o) * SLIP) end
    d = nil
  elseif d and away and d.e.speed < MAX * 0.8 and dist < SLIP_NEAR and not parked and not water_near(e.surface, p, 5) then
    speed = math.min(MAX, math.abs(d.e.speed) + 0.03)
    slide(e, p, -math.cos(o) * SLIP, -math.sin(o) * SLIP)
    d = nil
  end
  if d and away and dist >= GAP * 0.8 then speed = math.min(speed, math.max(SLOW, math.abs(d.e.speed))); d = nil end
  -- (Each the other's blocker, the lower id drives on at half speed and only the other waits: two side by side, a tank
  -- and a buggy 2 to 3 tiles apart, each saw the other in its cone, both stopped inside GAP, backed, asked again and met
  -- again, 25 s, scenario crossing on seed 4242.)
  if d and d.dv.bl == rec.id and rec.id < d.id then speed = math.min(speed, MAX * 0.5); d = nil end
  if d then
    if d.id < rec.id or dist < GAP then
      speed = dist < GAP and 0 or math.min(speed, math.max(0, math.abs(d.e.speed) - 0.01))
      v.waited = v.waited + 1
      if v.waited > NUDGE_AFTER and v.waited <= NUDGE_AFTER + NUDGE_FOR and dist < GAP + 1 then
        local q = d.e.position
        local ux, uy = (p.x - q.x) / math.max(dist, 0.1), (p.y - q.y) / math.max(dist, 0.1)
        slide(e, p, (ux * 0.7 + math.cos(o) * 0.3) * NUDGE, (uy * 0.7 + math.sin(o) * 0.3) * NUDGE)
      end
      if v.waited > WAIT then v.waited = 0; note(rec, "waited, backs"); v.state, v.back_until = "back", tick + BACK; return end
    end
  else
    v.waited = 0
  end
  e.speed = speed
  yield(rec, e, p, tick)
  if v.wp > (v.best_wp or 0) then v.best_wp, v.mark = v.wp, tick end
  if gd < v.best - 0.5 then v.best, v.mark = gd, tick end
  if not d and tick - v.mark > STUCK then
    -- (Stuck again within 6 tiles of where it last was: backed three times as long, so its next path starts elsewhere.
    -- Against a building or an engine unit, not a car's traffic, it backed, asked the same path and stuck again.)
    local again = v.stuck_at and (p.x - v.stuck_at.x) ^ 2 + (p.y - v.stuck_at.y) ^ 2 <= 36 and tick - v.stuck_at.t < 1800
    -- (Again: the same short back, its next way the wider berth's; backed three times as long, as it was before the
    -- berth, 64% of the cars' time at a stand went backing off, tools/drivelog.py.)
    local back = (again and storage.off and storage.off.widen) and BACK * 3 or BACK
    note(rec, again and "stuck again" or "stuck")
    if again and not (storage.off and storage.off.widen) then v.widen = (v.widen or 0) + 1 end
    v.stuck_at = {x = p.x, y = p.y, t = tick}
    v.state, v.back_until, v.mark, v.best = "back", tick + back, tick + back, math.huge
    v.tight_until = tick + back + 300
  end
end

function drive.tick(tick, recs)
  local cars = {}
  for _, rec in ipairs(recs) do if rec.mover == "car" and rec.e.valid then cars[#cars + 1] = rec end end
  if #cars == 0 then return end
  pump(tick)
  -- (Made each tick, kept nowhere: made each second tick it was a module's local carried over a tick, empty after a
  -- load, and a reloaded game went another way than the one that never saved, scripts/saveload.sh.)
  regrid(cars)
  local d = D()
  d.lost = d.lost or {}
  d.under = d.under or {}
  for _, rec in ipairs(cars) do
    step(rec, tick)
    local st = rec.dv and rec.dv.state
    if st and st ~= "idle" and st ~= "coast" then
      d.under[rec.base] = (d.under[rec.base] or 0) + 1
      if st == "back" or st == "wait-path" or math.abs(rec.e.speed) < 0.005 then
        d.lost[rec.base] = (d.lost[rec.base] or 0) + 1
        -- (By why: backing, waiting for its way, braking for a car, or stopped with its way clear.)
        local why = st == "drive" and (rec.dv.waited and rec.dv.waited > 0 and "braking" or "stopped") or st
        d.lost_by = d.lost_by or {}
        d.lost_by[why] = (d.lost_by[why] or 0) + 1
      end
    end
  end
end

return drive
