-- Points of interest (the author, 2026-12-02 to hand-made templates placed by rules, C&C's way: a designed layout with
-- a purpose, its entry on the road, its garrison where it matters; variety by the template, not by a solver). A
-- template is laid out entry south (the road below it), in tiles from its middle; placed beside a road at any of four
-- turns, its entry toward the road, and on a generated map its image too (turned twice, through the middle). Its pieces
-- are the town sets' buildings (each a garrison, known to the AI's belief as a town's are) and props, Communal
-- Comforts' furniture and the hulks; its ground a yard of one tile (a dirt, concrete, or Communal Comforts' paving:
-- slabs at the checkpoint, hex pavers at the radio station).
--   storage.poi = {placed = {{name, x, y, turn}}, buildings = n}
local shared = require("shared")
local blockers = require("scripts.blockers")
local relief = require("scripts.missions.relief")

local poi = {}

local M32 = 4294967296
local function hash(ix, iy, seed)
  local h = (ix * 73856093 + iy * 19349663 + seed * 83492791) % M32
  h = (h * 1103515245 + 12345) % M32
  return h / M32
end

-- Each piece: {kind, name, x, y, facing, chance}; kind "b" a town building (set, key), "p" a town prop (set, key), "c" a
-- Communal Comforts piece or any entity by name. A building's facing names where its door looks; chance (default 1)
-- whether the piece is there at all, and a building with a wrecked variant (<key>_damaged) stands wrecked one time in
-- three: a template's variety by its place (the same at its image).
poi.TEMPLATES = {
  -- A farmstead: the farmhouse (its garrison) and its water tower, a corral of fence, barrels and an ore cart.
  farmstead = {set = "western", w = 18, h = 13, ground = "dirt-6", pieces = {
    {"b", "boarding", -4, -2, "south"}, {"b", "watertower", 4, -3, "south"},
    {"p", "fence", 4, 3, "south"}, {"p", "fence", 8, 3, "south"}, {"p", "fence", 8.5, 0.5, "east"},
    {"p", "barrels", -8, 2}, {"p", "barrels", -8, 3.5}, {"p", "orecart", -1, 4}, {"p", "lamp", 1, 2},
  }},
  -- A gas station: its forecourt on the road (concrete, wheel stops, a bin), the station (its garrison), a tank and drums.
  gasstation = {set = "oil", w = 18, h = 13, ground = "concrete", pieces = {
    {"b", "gasstation", -2, -2, "south"}, {"p", "tank", 6, -3}, {"p", "drums", 6, 1}, {"p", "drums", 7.2, 1},
    {"c", "cc-wheel-stop", -5, 4}, {"c", "cc-wheel-stop", -2, 4}, {"c", "cc-wheel-stop", 1, 4},
    {"c", "cc-litter-bin", 4, 3}, {"c", "cc-bollard", -8, 5}, {"c", "cc-bollard", 8, 5},
  }},
  -- A checkpoint: barricades astride its approach, a shop row held as the guard post (its garrison), a burnt car, a
  -- bus stop, a screen wall.
  checkpoint = {set = "city", w = 18, h = 12, ground = "cc-paving-slabs", pieces = {
    {"b", "shoprow", 0, -3, "south"}, {"p", "barricade", -5, 3, "south"}, {"p", "barricade", 5, 3, "south"},
    {"p", "burntcar", -7, 0, "east"}, {"p", "busstop", 7, 0, "south"},
    {"c", "cc-bollard", -2, 5}, {"c", "cc-bollard", 2, 5}, {"c", "cc-bench", 4, 1},
  }},
  -- A mining camp: the headframe over its shaft (its garrison), an ore bin, carts on the way between, a crusher, timber.
  miningcamp = {set = "mining", w = 20, h = 14, ground = "dirt-6", pieces = {
    {"b", "headframe", -5, -2, "south"}, {"b", "orebin", 4, -3, "south"},
    {"p", "orecart", 0, 2, "east"}, {"p", "orecart", 2, 3, "south"}, {"p", "crusher", 8, 2}, {"p", "timber", -8, 4},
  }},
}
  -- A ranch: the barn (its garrison) and a store, a big corral of fence, the water tower, a cart and barrels.
poi.TEMPLATES.ranch = {set = "western", w = 22, h = 14, ground = "dirt-6", pieces = {
    {"b", "warehouse", -5, -2, "south"}, {"b", "store", 6, -4, "south", 0.6}, {"b", "watertower", 9, 2, "south", 0.7},
    {"p", "fence", -8, 4, "south"}, {"p", "fence", -4, 4, "south"}, {"p", "fence", 0, 4, "south"},
    {"p", "fence", -10.5, 1.5, "east"}, {"p", "fence", 2.5, 1.5, "east"},
    {"p", "orecart", 5, 4, "south", 0.6}, {"p", "barrels", 2, -4}, {"p", "barrels", 2, -2.8, nil, 0.5},
  }}
-- A radio station: its comms hut (its garrison) under two masts, solar panels, crates and a rover.
poi.TEMPLATES.radio = {set = "colony", w = 16, h = 12, ground = "cc-hex-pavers", pieces = {
    {"b", "comms", -3, -2, "south"}, {"p", "antenna", 4, -4, "south"}, {"p", "antenna", 4, -1, "south", 0.7},
    {"p", "solar", -5, 3}, {"p", "solar", -1, 3}, {"p", "crates", 5, 3, nil, 0.7}, {"p", "rover", 1, 3, "south", 0.5},
    {"c", "cc-bollard", -7, 5}, {"c", "cc-bollard", 7, 5},
  }}
-- A crash site: a ship come down, its wreckage strewn, a med module set up by it (its garrison) and the crates saved.
poi.TEMPLATES.crashsite = {set = "colony", w = 22, h = 16, ground = "dirt-6", pieces = {
    {"c", "crash-site-spaceship", -3, -2}, {"b", "medbay", 7, -3, "south"},
    {"c", "crash-site-spaceship-wreck-medium-1", 5, 3}, {"c", "crash-site-spaceship-wreck-medium-2", -8, 4, nil, 0.7},
    {"c", "crash-site-spaceship-wreck-small-1", 0, 5}, {"c", "crash-site-spaceship-wreck-small-2", 9, 5, nil, 0.6},
    {"c", "crash-site-spaceship-wreck-small-3", -10, 0, nil, 0.6}, {"p", "crates", 9, 1},
  }}
-- A pump yard: the pump house (its garrison), two pumpjacks, a tank, a pipe rack and drums.
poi.TEMPLATES.pumpyard = {set = "oil", w = 20, h = 14, ground = "dirt-6", pieces = {
    {"b", "pumphouse", -5, -2, "south"}, {"p", "pumpjack", 3, -3, "south"}, {"p", "pumpjack", 3, 1, "south", 0.7},
    {"p", "tank", 8, -2}, {"p", "piperack", -1, 4, "south"}, {"p", "drums", 8, 3}, {"p", "drums", 9.2, 3, nil, 0.6},
  }}
poi.ORDER = {"farmstead", "gasstation", "checkpoint", "miningcamp", "ranch", "radio", "crashsite", "pumpyard"}

local FACINGS = {"south", "west", "north", "east"}   -- a quarter turn clockwise each
local function turned_facing(f, turn)
  for i, x in ipairs(FACINGS) do if x == f then return FACINGS[(i - 1 + turn) % 4 + 1] end end
  return f
end
-- A point of the template's (entry south) at a turn: clockwise, x east and y south.
local function turned(x, y, turn)
  for _ = 1, turn % 4 do x, y = -y, x end
  return x, y
end
poi.turned = turned

-- The entity a piece places, and the facing it has (a prop rendered in fewer facings takes the nearest it has: south,
-- or east for a north or west).
local function entity_of(T, p, turn, wrecked)
  local kind, key = p[1], p[2]
  if kind == "c" or kind == "h" then return prototypes.entity[key] and key end
  if wrecked and kind == "b" then
    local wn = "ert-town-" .. T.set .. "-" .. key .. "_damaged-" .. turned_facing(p[5] or "south", turn)
    if prototypes.entity[wn] then return wn end
  end
  local f = turned_facing(p[5] or "south", turn)
  local name = "ert-town-" .. T.set .. "-" .. key .. "-" .. f
  if prototypes.entity[name] then return name end
  local alt = (f == "north") and "south" or (f == "west") and "east" or f
  name = "ert-town-" .. T.set .. "-" .. key .. "-" .. alt
  if prototypes.entity[name] then return name end
  name = "ert-town-" .. T.set .. "-" .. key .. "-south"
  return prototypes.entity[name] and name
end

-- Its box at (cx, cy) and turn.
function poi.box(T, cx, cy, turn)
  local w, h = T.w, T.h
  if turn % 2 == 1 then w, h = h, w end
  return {cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2}
end

-- Lay a template at (cx, cy), its entry turned `turn` quarter turns from south. Returns the count placed.
function poi.lay(s, name, cx, cy, turn)
  local T = poi.TEMPLATES[name]
  local b = poi.box(T, cx, cy, turn)
  for _, e in pairs(s.find_entities_filtered{area = {{b[1] - 1, b[2] - 1}, {b[3] + 1, b[4] + 1}}, type = {"tree", "simple-entity"}}) do
    if e.valid and not e.name:find("^ert%-") then e.destroy() end
  end
  s.destroy_decoratives{area = {{b[1], b[2]}, {b[3], b[4]}}}
  -- Its yard: to the road on its entry side (the gap of a tile it is placed back by), and, a dirt yard, its other edges
  -- broken (a hard rectangle of dirt read as stamped, the shot); a concrete pad stays square.
  local ex, ey = turned(0, 1, turn)
  local yb = {b[1] + math.min(0, ex) * 2, b[2] + math.min(0, ey) * 2, b[3] + math.max(0, ex) * 2, b[4] + math.max(0, ey) * 2}
  -- (A pad's edge square: concrete, and Communal Comforts' paving, its kerb drawn round it.)
  local soft = T.ground:find("dirt") ~= nil
  local tiles = {}
  for x = math.floor(yb[1]), math.ceil(yb[3]) - 1 do for y = math.floor(yb[2]), math.ceil(yb[4]) - 1 do
    local keep = true
    if soft then
      local d = math.min(x - yb[1], yb[3] - 1 - x, y - yb[2], yb[4] - 1 - y)
      local entry = (ex > 0 and x >= yb[3] - 3) or (ex < 0 and x < yb[1] + 3) or (ey > 0 and y >= yb[4] - 3) or (ey < 0 and y < yb[2] + 3)
      if d < 2 and not entry and hash(x, y, 91) < (d < 1 and 0.6 or 0.3) then keep = false end
    end
    if keep and not relief.walled(x + 0.5, y + 0.5) then tiles[#tiles + 1] = {name = T.ground, position = {x, y}} end
  end end
  -- (A pad in a worn yard: round its square, dry dirt up to 3 tiles out, thinning outward. A paved square set straight on
  -- the grass read as a tile dropped from the sky, the map tour's radio station.)
  if not soft then
    for x = math.floor(yb[1]) - 3, math.ceil(yb[3]) + 2 do for y = math.floor(yb[2]) - 3, math.ceil(yb[4]) + 2 do
      local d = math.max(yb[1] - x - 0.5, x + 0.5 - yb[3], yb[2] - y - 0.5, y + 0.5 - yb[4])
      if d > 0 and hash(x, y, 97) < 0.95 - d * 0.28 and not relief.walled(x + 0.5, y + 0.5) then
        local t = s.get_tile(x, y).name
        if not (t:find("water") or t:find("concrete") or t:find("^cc%-") or t == "out-of-map") then
          tiles[#tiles + 1] = {name = hash(x, y, 98) < 0.3 and "dirt-3" or "dry-dirt", position = {x, y}}
        end
      end
    end end
  end
  s.set_tiles(tiles, true, false)
  local n = 0
  storage.poi = storage.poi or {placed = {}, buildings = 0}
  local ax, ay = math.abs(cx), math.abs(cy)
  for k, p in ipairs(T.pieces) do
    local here = hash(ax + k, ay, 301) < (p[6] or 1)
    local ename = here and entity_of(T, p, turn, hash(ay, ax + k, 307) < 0.33)
    if ename then
      local dx, dy = turned(p[3], p[4], turn)
      local pos = s.find_non_colliding_position(ename, {cx + dx, cy + dy}, 2, 0.5)
      if pos then
        local e = s.create_entity{name = ename, position = pos, force = "neutral", raise_built = p[1] == "c", create_build_effect_smoke = false}
        if e then
          e.minable_flag = false
          if p[1] == "b" then
            -- (As a town's building: a garrison, its blocker, known to the AI's belief.)
            e.destructible = true
            blockers.add(e)
            storage.town_buildings = storage.town_buildings or {}
            storage.town_buildings[e.unit_number] = e
            storage.poi.buildings = storage.poi.buildings + 1
          else
            -- (Props indestructible from their making: the pathfinder plans through what can be destroyed.)
            e.destructible = false
          end
          n = n + 1
        end
      end
    end
  end
  storage.poi.placed[#storage.poi.placed + 1] = {name = name, x = cx, y = cy, turn = turn}
  return n
end

-- Beside a generated map's roads (its cells: storage.terrain), on the player's half and its image through the middle:
-- up to `want` a half, a template each by the seed, each beside a straight road cell, its entry toward the road, its box
-- on dry open ground clear of every road cell, of `keep` (points with r) and of the others by `gap`.
function poi.place(s, tile_at, home, keep, seed, want, gap)
  local T0 = storage.terrain
  if not (T0 and T0.cells) then return 0 end
  local C, half = shared.ROADS.cell, T0.half
  local road = {}
  for _, c in ipairs(T0.cells) do road[c.i .. "," .. c.j] = true end
  local function middle(c) return -half + (c.i + 0.5) * C, -half + (c.j + 0.5) * C end
  local function clear_box(b)
    for x = math.floor(b[1]) - 1, math.ceil(b[3]) do for y = math.floor(b[2]) - 1, math.ceil(b[4]) do
      local t = tile_at(x + 0.5, y + 0.5)
      if t:find("water") or t == "out-of-map" or relief.walled(x + 0.5, y + 0.5) then return false end
      if road[math.floor((x + half) / C) .. "," .. math.floor((y + half) / C)] then return false end
    end end
    for _, k in ipairs(keep) do
      local nx, ny = math.max(b[1], math.min(k.x, b[3])), math.max(b[2], math.min(k.y, b[4]))
      if (nx - k.x) ^ 2 + (ny - k.y) ^ 2 < k.r * k.r then return false end
    end
    return true
  end
  -- Candidates: each straight cell on the player's half, either side of it.
  local cands = {}
  for _, c in ipairs(T0.cells) do
    if c.kind == "orth" and (c.mask == 10 or c.mask == 5) then
      local x, y = middle(c)
      if (x - home.x) ^ 2 + (y - home.y) ^ 2 < (x + home.x) ^ 2 + (y + home.y) ^ 2 then
        cands[#cands + 1] = {x = x, y = y, horiz = c.mask == 10, k = hash(c.i, c.j, seed)}
      end
    end
  end
  table.sort(cands, function(a, b) return a.k < b.k end)
  local placed, out = {}, 0
  local t0 = math.floor(hash(seed, 7, 3) * #poi.ORDER)
  for _, cd in ipairs(cands) do
    if #placed >= want then break end
    local name = poi.ORDER[(t0 + #placed) % #poi.ORDER + 1]
    local T = poi.TEMPLATES[name]
    -- Its side of the road by the seed, then the other.
    local sides = cd.horiz and {{0, -1, 0}, {0, 1, 2}} or {{1, 0, 1}, {-1, 0, 3}}
    if hash(cd.x, cd.y, seed + 5) < 0.5 then sides = {sides[2], sides[1]} end
    for _, sd in ipairs(sides) do
      local turn = sd[3]
      local w, h = T.w, T.h
      if turn % 2 == 1 then w, h = h, w end
      local depth = (cd.horiz and h or w) / 2 + C / 2 + 1
      local cx, cy = math.floor(cd.x + sd[1] * depth + 0.5), math.floor(cd.y + sd[2] * depth + 0.5)
      local b = poi.box(T, cx, cy, turn)
      local mb = poi.box(T, -cx, -cy, turn + 2)
      local ok = clear_box(b) and clear_box(mb) and (cx * cx + cy * cy) > (T.w + T.h) ^ 2
      for _, q in ipairs(placed) do
        if ok and ((q.x - cx) ^ 2 + (q.y - cy) ^ 2 < gap * gap or (q.x + cx) ^ 2 + (q.y + cy) ^ 2 < gap * gap) then ok = false end
      end
      if ok then
        out = out + poi.lay(s, name, cx, cy, turn) + poi.lay(s, name, -cx, -cy, turn + 2)
        placed[#placed + 1] = {x = cx, y = cy}
        keep[#keep + 1] = {x = cx, y = cy, r = 6}
        break
      end
    end
  end
  log("ert poi: " .. #placed .. " a half, " .. out .. " pieces")
  return #placed
end

return poi
