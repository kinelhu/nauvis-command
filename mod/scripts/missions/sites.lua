-- Sites (Phase B, B2; the maps consult's item 2): stamps of neutral things a mission places after its dressing, each
-- with its image through the middle when the map is point symmetric. A hulk field (Landing Party's wrecks, ours as
-- props: prototypes/scenery.lua), a landmark (one large thing: Space Age's Fulgoran vault, the crashed ship), a
-- derrick yard (crash-site wrecks round a derrick). Nothing on a road, a spot's keep-clear or a cliff; seeded by
-- position hash, never math.random.
--   storage.sites = {placed = n, kinds = {[kind] = n}}
local relief = require("scripts.missions.relief")
local blockers = require("scripts.blockers")

local sites = {}

local M32 = 4294967296
local function hash(ix, iy, seed)
  local h = (ix * 73856093 + iy * 19349663 + seed * 83492791) % M32
  h = (h * 1103515245 + 12345) % M32
  return h / M32
end

local function hulks()
  local out = {}
  for name in pairs(prototypes.get_entity_filtered({{filter = "type", type = "simple-entity"}})) do
    if name:find("^ert%-hulk%-") then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

local function dist_seg(px, py, a, b)
  local dx, dy = b.x - a.x, b.y - a.y
  local l2 = dx * dx + dy * dy
  local t = l2 > 0 and math.max(0, math.min(1, ((px - a.x) * dx + (py - a.y) * dy) / l2)) or 0
  local qx, qy = a.x + t * dx - px, a.y + t * dy - py
  return math.sqrt(qx * qx + qy * qy)
end

-- Whether a point is free for scenery: off every road by 5, off each kept spot, off a cliff's square.
local function free(x, y, keep)
  if relief.walled(x, y) then return false end
  for _, g in ipairs((storage.terrain and storage.terrain.roads) or {}) do
    if dist_seg(x, y, g[1], g[2]) < 5 then return false end
  end
  for _, k in ipairs(keep or {}) do if (x - k.x) ^ 2 + (y - k.y) ^ 2 < k.r * k.r then return false end end
  return true
end

local function count(kind)
  storage.sites = storage.sites or {placed = 0, kinds = {}}
  storage.sites.placed = storage.sites.placed + 1
  storage.sites.kinds[kind] = (storage.sites.kinds[kind] or 0) + 1
end

-- One entity, and its image when the map is point symmetric (a hulk's facing turned round: variation + 2).
local function put(s, name, x, y, variation, point, keep, kind)
  local spots = {{x, y, variation}}
  if point then spots[2] = {-x, -y, variation and ((variation + 1) % 4 + 1)} end
  -- (Both or neither: a field with half its images is not a fair map.)
  for _, q in ipairs(spots) do
    if not free(q[1], q[2], keep) or not s.can_place_entity{name = name, position = {q[1], q[2]}, force = "neutral"} then return 0 end
  end
  local n = 0
  for _, q in ipairs(spots) do
    local e = s.create_entity{name = name, position = {q[1], q[2]}, force = "neutral"}
    if e then
      -- (Its box kept for the driver's clearance grid, as a cliff's square: a hulk field it could not see was a slalom
      -- where 4 of 39 orders timed out, scenario traffic.)
      local bb = e.bounding_box
      if q[3] and e.type == "simple-entity" then e.graphics_variation = q[3] end
      -- (A hulk stays destructible, a tank may shoot one away, with its blocker; vanilla's landmarks and junk, which
      -- have none, indestructible from their making, as the rocks: the pathfinder plans through what can be destroyed.)
      local b = blockers.add(e)
      e.destructible, e.minable_flag = e.type == "simple-entity" and b ~= nil, false
      n = n + 1
      count(kind)
      local list = storage.sites.boxes or {}
      storage.sites.boxes = list
      list[#list + 1] = {bb.left_top.x, bb.left_top.y, bb.right_bottom.x, bb.right_bottom.y}
    end
  end
  return n
end

-- A hulk field: up to n hulks within r of (cx, cy), as a battle left them (a cluster of 2 to 4 a spot).
function sites.hulk_field(s, cx, cy, r, n, seed, point, keep)
  local list = hulks()
  if #list == 0 then return 0 end
  local placed, tries = 0, 0
  while placed < n and tries < n * 12 do
    tries = tries + 1
    local a, d = hash(tries, cx, seed) * 2 * math.pi, math.sqrt(hash(cy, tries, seed + 3)) * r
    local x, y = cx + math.cos(a) * d, cy + math.sin(a) * d
    local name = list[1 + math.floor(hash(tries, tries, seed + 7) * #list) % #list]
    placed = placed + put(s, name, x, y, 1 + math.floor(hash(x, y, seed + 11) * 4) % 4, point, keep, "hulk") / (point and 2 or 1)
  end
  return placed
end

-- A landmark: one large thing (the first name that exists), with its image.
function sites.landmark(s, names, x, y, point, keep)
  for _, name in ipairs(names) do
    if prototypes.entity[name] then
      -- (Its ground cleared of the dressing's trees and rocks first: the vault, 14 by 8, found one in its way.)
      local box = prototypes.entity[name].collision_box
      local r = math.max(box.right_bottom.x - box.left_top.x, box.right_bottom.y - box.left_top.y) / 2 + 2
      for _, q in ipairs(point and {{x, y}, {-x, -y}} or {{x, y}}) do
        for _, e in ipairs(s.find_entities_filtered{position = q, radius = r, type = {"tree", "simple-entity"}}) do
          if not e.name:find("^ert%-") then e.destroy() end
        end
      end
      return put(s, name, x, y, nil, point, keep, "landmark") > 0
    end
  end
  return false
end

-- A derrick yard: vanilla's crash-site wrecks in a ring of 8 to 12 tiles round a derrick, its 6 nearest left clear.
function sites.derrick_yard(s, d, seed, point, keep)
  local small = {}
  for _, n in ipairs({"crash-site-spaceship-wreck-medium-1", "crash-site-spaceship-wreck-medium-2",
      "crash-site-spaceship-wreck-small-1", "crash-site-spaceship-wreck-small-2", "crash-site-spaceship-wreck-small-3"}) do
    if prototypes.entity[n] then small[#small + 1] = n end
  end
  if #small == 0 then return 0 end
  local placed = 0
  for k = 1, 7 do
    local a = (k / 7 + hash(d.x, d.y, seed + k) * 0.1) * 2 * math.pi
    local rr = 8 + hash(k, d.x, seed) * 4
    placed = placed + put(s, small[1 + (k % #small)], d.x + math.cos(a) * rr, d.y + math.sin(a) * rr, nil, point, keep, "yard")
  end
  return placed
end

return sites
