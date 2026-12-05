-- What each force sees, at the grain of shared.FOG.cell tiles: the only source of sight in the game, for the player's fog
-- and for the AI's belief alike (headless runs chart nothing: DESIGN.md, findings).
-- A seer is a registered unit or building with a sight radius (shared.SIGHT_OF): it stamps the cells whose centres
-- stand within its radius, and is stamped again only once it has moved MOVE tiles.
--   storage.sight[force name] = {count = {[cell key] = seers covering it}, seers = {[id] = seer}, buckets = {[key] = {[id] = true}}}
--   seer = {x, y, r, cells = {keys}, b (its bucket's key)}
local shared = require("shared")
local registry = require("scripts.registry")
local relief = require("scripts.missions.relief")

local sight = {}

local CELL = shared.FOG.cell
-- (2 tiles: at 1 the stamping cost 0.16 ms a tick for 80 moving units, scenario perf.)
local MOVE = 2
local BUCKET = 32
-- How far a margin is looked for: the widest sight and the fog's ramp beyond it.
local REACH = 0
for _, r in pairs(shared.SIGHT) do if r > REACH then REACH = r end end
REACH = REACH + shared.HIGH_GROUND.sight + shared.FOG.soft + CELL
local BUCKETS = math.ceil(REACH / BUCKET)


local function key(cx, cy) return (cx + 32768) * 65536 + (cy + 32768) end
sight.key = key
function sight.cell_of(x, y) return math.floor(x / CELL), math.floor(y / CELL) end

function sight.init() storage.sight = storage.sight or {} end

local function force_of(name)
  local f = storage.sight[name]
  if not f then f = {count = {}, seers = {}, buckets = {}}; storage.sight[name] = f end
  return f
end

local function bucket_of(x, y) return key(math.floor(x / BUCKET), math.floor(y / BUCKET)) end

local function unstamp(f, id, s)
  local count = f.count
  for _, k in ipairs(s.cells) do
    local n = count[k] - 1
    count[k] = n > 0 and n or nil
  end
  local b = f.buckets[s.b]
  if b then b[id] = nil; if next(b) == nil then f.buckets[s.b] = nil end end
end

local function stamp(f, id, x, y, r)
  local cells, count = {}, f.count
  local cx0, cy0 = sight.cell_of(x, y)
  local n = math.ceil(r / CELL) + 1
  local r2 = r * r
  for cx = cx0 - n, cx0 + n do
    local dx = (cx + 0.5) * CELL - x
    for cy = cy0 - n, cy0 + n do
      local dy = (cy + 0.5) * CELL - y
      if dx * dx + dy * dy <= r2 then
        local k = key(cx, cy)
        cells[#cells + 1] = k
        count[k] = (count[k] or 0) + 1
      end
    end
  end
  local b = bucket_of(x, y)
  f.buckets[b] = f.buckets[b] or {}
  f.buckets[b][id] = true
  return {x = x, y = y, r = r, cells = cells, b = b}
end

local function moved(f, name, id, old, x, y, r)
  if old then unstamp(f, id, old) end
  local s = r and stamp(f, id, x, y, r) or nil
  f.seers[id] = s
end

-- Every seer, stamped again where it has moved (control.lua, each shared.FOG.every ticks, with registry.each()'s list).
-- A timed seer with no entity (a power's scan): it sees round its point until its tick.
--   storage.sight_timed = {{force, x, y, r, until, id}}
function sight.timed(force, x, y, r, until_tick)
  storage.sight_timed = storage.sight_timed or {}
  storage.sight_seq = (storage.sight_seq or 0) + 1
  table.insert(storage.sight_timed, {force = force, x = x, y = y, r = r, until_tick = until_tick, id = "timed-" .. storage.sight_seq})
end

-- Returns how many seers were stamped again, by force name.
function sight.update(recs)
  local present, moves = {}, {}
  -- The timed seers first: present while their time runs, then gone as a dead unit's are.
  local live = {}
  for _, t in ipairs(storage.sight_timed or {}) do
    if game.tick < t.until_tick then
      live[#live + 1] = t
      local f = force_of(t.force)
      present[t.force] = present[t.force] or {}
      present[t.force][t.id] = true
      if not f.seers[t.id] then moved(f, t.force, t.id, nil, t.x, t.y, t.r); moves[t.force] = (moves[t.force] or 0) + 1 end
    end
  end
  storage.sight_timed = live
  for _, rec in ipairs(recs) do
    if rec.sight then
      local name = rec.e.force.name
      local f = force_of(name)
      present[name] = present[name] or {}
      present[name][rec.id] = true
      local p = rec.e.position
      local s = f.seers[rec.id]
      -- (On high ground it sees farther: up a ramp, its radius changes and it is stamped again.)
      local r = rec.sight + (relief.height_at(p.x, p.y) == 1 and shared.HIGH_GROUND.sight or 0)
      if not s or s.r ~= r or math.abs(s.x - p.x) >= MOVE or math.abs(s.y - p.y) >= MOVE then
        moved(f, name, rec.id, s, p.x, p.y, r)
        moves[name] = (moves[name] or 0) + 1
      end
    end
  end
  -- A held building sees as its men would from its edge (they are out of the world inside it, and it saw nothing: the
  -- author's play test, 2026-12-05). Seer "gar<unit number>".
  for un, g in pairs(storage.garrisons or {}) do
    if g.e and g.e.valid and #g.men > 0 then
      local name = type(g.force) == "string" and g.force or g.force.name
      local f = force_of(name)
      local id = "gar" .. un
      present[name] = present[name] or {}
      present[name][id] = true
      local p = g.e.position
      local box = g.e.prototype.collision_box
      local r = shared.SIGHT.unit + math.max(box.right_bottom.x - box.left_top.x, box.right_bottom.y - box.left_top.y) / 2
      local s = f.seers[id]
      if not s or s.r ~= r or s.x ~= p.x or s.y ~= p.y then
        moved(f, name, id, s, p.x, p.y, r)
        moves[name] = (moves[name] or 0) + 1
      end
    end
  end
  for name, f in pairs(storage.sight) do
    local here = present[name] or {}
    for id, s in pairs(f.seers) do
      if not here[id] then moved(f, name, id, s, nil, nil, nil); moves[name] = (moves[name] or 0) + 1 end
    end
  end
  return moves
end

-- Blinds (a favour's smoke screen or dust storm, favours.lua): inside one, no side but its owner sees anything.
--   storage.blinds = {{owner, x, y, r, until_}}
function sight.blinded(force_name, x, y)
  for _, z in ipairs(storage.blinds) do
    if z.owner ~= force_name and game.tick < z.until_ and (x - z.x) ^ 2 + (y - z.y) ^ 2 <= z.r * z.r then return true end
  end
  return false
end
local function blind(force_name, x, y) return storage.blinds ~= nil and #storage.blinds > 0 and sight.blinded(force_name, x, y) end

function sight.visible(force_name, x, y)
  local f = storage.sight[force_name]
  return f ~= nil and f.count[key(sight.cell_of(x, y))] ~= nil and not blind(force_name, x, y)
end

function sight.cell_visible(force_name, cx, cy)
  local f = storage.sight[force_name]
  return f ~= nil and f.count[key(cx, cy)] ~= nil and not blind(force_name, (cx + 0.5) * CELL, (cy + 0.5) * CELL)
end
sight.blind = blind

-- How far (x, y) stands past the edge of the nearest sight of the force, in tiles: below 0 inside it; math.huge with no
-- seer within REACH.
function sight.margin(force_name, x, y)
  local f = storage.sight[force_name]
  if not f then return math.huge end
  local best = math.huge
  local bx, by = math.floor(x / BUCKET), math.floor(y / BUCKET)
  local buckets, seers = f.buckets, f.seers
  for i = bx - BUCKETS, bx + BUCKETS do
    for j = by - BUCKETS, by + BUCKETS do
      local b = buckets[key(i, j)]
      if b then
        for id in pairs(b) do
          local s = seers[id]
          local dx, dy = s.x - x, s.y - y
          local d = math.sqrt(dx * dx + dy * dy) - s.r
          if d < best then best = d end
        end
      end
    end
  end
  return best
end

return sight
