-- The map generator (Phase B, B6; the maps consult's section 4, a first version): a seed in, a layout out, for the
-- slice's start (missions/slice.lua) to lay as it lays its own. Point symmetric through the middle, as a fair map is.
--   1. Skeleton: the player's home, two lanes of two waypoints each (a waypoint and the lane's middle), jittered by the
--      seed; the AI's side the image of the player's.
--   2. Fields on the points (4i, 4j), each read at the canonical point (x < 0, or its image), so the map is its own
--      image: water where a noise field is high and the lanes far (24 tiles and more); high ground on two plateaus (the
--      bases) and on mesas where a second noise field is high, away from the lanes, the homes and the water.
--   3. Ramps: each plateau's rim where a lane leaves it (5 cells); each mesa one, at its rim nearest a lane (3 cells);
--      mesas of under 6 points flattened.
--   4. Sites: a derrick at each lane's middle, at each first waypoint, and a natural one 58 tiles out along the
--      home's second lane; an observation post and a repair yard on the two largest mesas; hulk fields by the lanes'
--      middles; a landmark a north quarter; the AI's ore in its half.
--   5. Checks on the grid, before anything is placed: the AI's home and every site reached from the player's home over
--      dry points, a step up or down only in a ramp; dry ground over 55%. A failed seed tries the next (seed + 1).
-- Pure Lua from the seed: the same seed gives the same layout, so a load regenerates it (nothing of it in storage).
local shared = require("shared")

local mapgen = {}

local HALF, STEP = 225, 4
local BASE_RAMP = 14
local N = math.floor(HALF / STEP)
mapgen.HALF = HALF

local M32 = 4294967296
-- Its kinds (the author, 2026-12-01): the valley, two or three lanes round a lake (the first, and the default); the
-- plain, no lake and no mesas, armies meeting in the open; the river, a band of water down the middle forded where the
-- lanes cross it (chokes, long ways home); the forest, the valley under thick woods (the dressing's forest field from
-- 0.5, not 0.64, and closer to the lanes: pathing); the corners, the bases at opposite corners and the lanes round the
-- diagonal (long ways, late expansion).
mapgen.KINDS = {
  valley = {},
  plain = {dry = true, flat = true},
  river = {river = 12, ford = 16},
  forest = {forest = 0.5, corridor = 5},
  corners = {corners = true},
  -- (The city, 2026-12-04: a grid of streets and blocks round the middle on flat dry ground, its outskirts fading into
  -- the plain; missions/city.lua lays it.)
  city = {city = true, dry = true, flat = true},
}
local function hash(ix, iy, seed)
  local h = (math.floor(ix) * 73856093 + math.floor(iy) * 19349663 + seed * 83492791) % M32
  h = (h * 1103515245 + 12345) % M32
  h = (h * 1103515245 + 12345) % M32
  return h / M32
end
local function smooth(t) return t * t * (3 - 2 * t) end
-- (Each seed's last two lattice squares and their corners' hashes kept, as terrain.lua's: snoise reads a point and its
-- image by turns, and the next point is mostly in one of them. The same hashes, so the same values to the bit; the
-- dressing made faster, 2026-12-04.)
local corners = {}
local function value(x, y, seed)
  local ix, iy = math.floor(x), math.floor(y)
  local fx, fy = smooth(x - ix), smooth(y - iy)
  local m = corners[seed]
  if not m then m = {false, false, 0, 0, 0, 0, false, false, 0, 0, 0, 0, 0}; corners[seed] = m end
  local a, b, c, d
  if m[1] == ix and m[2] == iy then
    a, b, c, d = m[3], m[4], m[5], m[6]
    m[13] = 0
  elseif m[7] == ix and m[8] == iy then
    a, b, c, d = m[9], m[10], m[11], m[12]
    m[13] = 6
  else
    a, b = hash(ix, iy, seed), hash(ix + 1, iy, seed)
    c, d = hash(ix, iy + 1, seed), hash(ix + 1, iy + 1, seed)
    local o = 6 - m[13]
    m[o + 1], m[o + 2], m[o + 3], m[o + 4], m[o + 5], m[o + 6], m[13] = ix, iy, a, b, c, d, o
  end
  return (a + (b - a) * fx) + ((c + (d - c) * fx) - (a + (b - a) * fx)) * fy
end
local function noise(x, y, scale, seed)
  return (value(x / scale, y / scale, seed) * 2 + value(x / scale * 2 + 17, y / scale * 2 - 31, seed + 1)) / 3
end
-- A noise the same at (x, y) and (-x, -y) and continuous across the middle line x = 0 (the author's maps, 2026-12-02:
-- read at the canonical point alone, the field jumped at x = 0, and lakes, mesas and ground were cut there in straight
-- lines the whole map's height, the map tour). Within a band of the line it is the mean of the point's and its image's,
-- stretched back to the noise's spread; past the band the canonical point's own.
local function snoise(x, y, scale, seed)
  local a, b = noise(x, y, scale, seed), noise(-x, -y, scale, seed)
  local c = (x < 0 or (x == 0 and y <= 0)) and a or b
  local avg = 0.5 + ((a + b) / 2 - 0.5) * 1.41
  local t = smooth(math.min(1, math.abs(x) / (scale * 0.6 + 8)))
  return avg + (c - avg) * t
end
-- The canonical point: the west half, or the image of an east one.
local function canon(x, y) if x > 0 or (x == 0 and y > 0) then return -x, -y end return x, y end
local function key(i, j) return i .. "," .. j end

local function dseg(px, py, a, b)
  local dx, dy = b.x - a.x, b.y - a.y
  local l2 = dx * dx + dy * dy
  local t = l2 > 0 and math.max(0, math.min(1, ((px - a.x) * dx + (py - a.y) * dy) / l2)) or 0
  local qx, qy = a.x + t * dx - px, a.y + t * dy - py
  return math.sqrt(qx * qx + qy * qy)
end
local function along(a, b, d)
  local dx, dy = b.x - a.x, b.y - a.y
  local l = math.sqrt(dx * dx + dy * dy)
  return {x = a.x + dx / l * d, y = a.y + dy / l * d}
end
local function img(p) return {x = -p.x, y = -p.y} end

-- The city's grid (the kind "city"), from the seed: its street lines, each a road kit cell wide, on multiples of 4 (the
-- cells of terrain.lua's mirrored grid), the same through the middle. Columns: the middle's 20 tiles wide (lines at
-- +-12), then each 20 (two lots) or 32 (three) by the seed; rows: the boulevard's two carriageways at +-4, its median
-- between them, then as the columns. (One pitch everywhere read as a board from above, the first city's shots.)
local function city_grid(seed)
  local C = shared.CITY
  local cseed = seed * 7 + 401
  local function half(first, salt)
    local out, v, k = {first}, first, 0
    while true do
      k = k + 1
      local B = hash(k, salt, cseed) < C.big and C.wide or C.narrow
      if v + B + 4 > C.reach + 14 then break end
      v = v + B + 4
      out[#out + 1] = v
    end
    local all = {}
    for i = #out, 1, -1 do all[#all + 1] = -out[i] end
    for i = 1, #out do all[#all + 1] = out[i] end
    return all
  end
  local X = half(C.narrow / 2 + 2, 1)
  local Y = half(C.median / 2 + 2, 2)
  -- Its blocks' middles (the median's row apart), for the derricks and fields to stand on.
  local mids = {}
  for i = 1, #X - 1 do for j = 1, #Y - 1 do
    if not (Y[j] == -(C.median / 2 + 2) and Y[j + 1] == C.median / 2 + 2) then
      mids[#mids + 1] = {x = (X[i] + X[i + 1]) / 2, y = (Y[j] + Y[j + 1]) / 2}
    end
  end end
  local function snap(x, y)
    local best, bd
    for _, m in ipairs(mids) do
      local d = (m.x - x) ^ 2 + (m.y - y) ^ 2
      if not bd or d < bd then best, bd = m, d end
    end
    return best
  end
  return {X = X, Y = Y, mids = mids, snap = snap}
end

-- The city's plan on its grid: its blocks and streets, the same at each point's image. A block's zone by a rounded
-- square's norm wobbled by a noise: the core, the edge, or none (the plain). keeps: derricks and sites ({x, y}, images
-- too), whose block is a plaza; fields: ore boxes ({x0, y0, x1, y1}), whose block is an open lot, no street over ore.
-- A built block holds lots of shared.CITY.lot tiles, two or three a side, an alley between them and a ring of pavement
-- round them. Returns {blocks, cells, segments, inside, cost, block_at}:
--   a block {x, y (its middle), x0, y0, x1, y1, i, j, kind = "build" | "yard" | "park" | "plaza" | "field" | "median",
--   zone, old, keep, park (its layout), nx, ny (its lots a side), canon (the west half's or the middle's own)}
--   a cell {i, j, kind = "orth", mask, style, city = true}
local function city_plan(seed, grid, keeps, fields, homes)
  local C = shared.CITY
  local X, Y = grid.X, grid.Y
  local NX, NY = #X, #Y
  local cseed = seed * 7 + 401
  local MED = C.median / 2 + 2
  local blocks, all = {}, {}
  local function bk(i, j) return i .. "," .. j end
  local function lots(w) return w == C.wide and 3 or (w == C.narrow and 2 or 0) end
  for i = 1, NX - 1 do for j = 1, NY - 1 do
    local x0, x1, y0, y1 = X[i] + 2, X[i + 1] - 2, Y[j] + 2, Y[j + 1] - 2
    local bx, by = (x0 + x1) / 2, (y0 + y1) / 2
    local canon = bx < 0 or (bx == 0 and by <= 0)
    if canon then
      local q = ((math.abs(bx) / C.reach) ^ 3 + (math.abs(by) / C.reach) ^ 3) ^ (1 / 3) + (snoise(bx, by, 48, cseed) - 0.5) * 0.45
      local zone = q < C.core and "core" or (q < C.edge and "edge" or nil)
      for _, h in ipairs(homes) do
        local nx_, ny_ = math.max(x0, math.min(h.x, x1)), math.max(y0, math.min(h.y, y1))
        if (nx_ - h.x) ^ 2 + (ny_ - h.y) ^ 2 < C.home_clear ^ 2 then zone = nil end
      end
      local b = {x = bx, y = by, x0 = x0, x1 = x1, y0 = y0, y1 = y1, i = i, j = j, zone = zone, nx = lots(x1 - x0), ny = lots(y1 - y0),
        old = math.abs(bx) <= C.old and math.abs(by) <= C.old, h = hash(i * 31 + 7, j * 17 + 3, cseed), canon = true}
      for _, k in ipairs(keeps) do if k.x > x0 and k.x < x1 and k.y > y0 and k.y < y1 then b.keep = true end end
      local infield = false
      for _, f in ipairs(fields) do if f.x0 < x1 and f.x1 > x0 and f.y0 < y1 and f.y1 > y0 then infield = true end end
      if zone then
        if Y[j] == -MED and Y[j + 1] == MED then b.kind = "median"
        elseif b.keep then b.kind = "plaza"
        elseif infield then b.kind = "field"
        -- (The square: the middle column's block either side of the boulevard; every old-town block of that column a
        -- square stacked four fountains down the middle, the shots.)
        elseif b.old and bx == 0 and (y0 == MED + 2 or y1 == -(MED + 2)) then b.kind = "plaza"
        elseif zone == "core" then b.kind = "build"
        else b.kind = b.h < C.edge_built and "build" or "yard" end
      end
      blocks[bk(i, j)] = b
    end
  end end
  -- Parks: C.parks core blocks to build on (the west half's, out of the old town), none beside another, each its own
  -- layout by the seed.
  local cands = {}
  for _, b in pairs(blocks) do if b.kind == "build" and b.zone == "core" and not b.old and b.x < 0 then cands[#cands + 1] = b end end
  table.sort(cands, function(a, b) return a.h < b.h end)
  local parks, first_park = 0, nil
  for _, b in ipairs(cands) do
    if parks >= C.parks then break end
    local near = false
    for _, o in pairs(blocks) do if o.park and math.abs(o.i - b.i) <= 1 and math.abs(o.j - b.j) <= 1 then near = true end end
    if not near then
      parks = parks + 1
      b.kind = "park"
      -- (The first's layout by the seed, the next's another: by a block's hash each, two seeds in two had two ponds.)
      local n = #C.park_kinds
      first_park = first_park or math.floor(hash(seed, 7, 3) * n) % n
      b.park = C.park_kinds[1 + (first_park + parks - 1 + (parks > 1 and math.floor(hash(b.i, b.j, cseed + 61) * (n - 1)) or 0)) % n]
    end
  end
  -- The images.
  local canon_list = {}
  for _, b in pairs(blocks) do canon_list[#canon_list + 1] = b end
  for _, b in ipairs(canon_list) do
    local mi, mj = NX - b.i, NY - b.j
    if not blocks[bk(mi, mj)] then
      local m = {}
      for k, v in pairs(b) do m[k] = v end
      m.x, m.y, m.i, m.j, m.canon = 0 - b.x, 0 - b.y, mi, mj, false
      m.x0, m.x1, m.y0, m.y1 = -b.x1, -b.x0, -b.y1, -b.y0
      blocks[bk(mi, mj)] = m
    end
  end
  for _, b in pairs(blocks) do all[#all + 1] = b end
  table.sort(all, function(a, b) if a.i ~= b.i then return a.i < b.i end return a.j < b.j end)
  local function zoned(i, j) local b = blocks[bk(i, j)]; return b ~= nil and b.kind ~= nil end
  local function clear(x, y)
    for _, f in ipairs(fields) do
      if f.x0 < x + 2 and f.x1 > x - 2 and f.y0 < y + 2 and f.y1 > y - 2 then return false end
    end
    return true
  end
  -- (A street along the rim, a zoned block on one side only, by chance, the same at its image: a ring road round the
  -- whole read as a wall; without some, the streets run out into the plain.)
  local function rim(kind, a, b, ia, ib)
    if ia < a or (ia == a and ib < b) then a, b = ia, ib end
    return hash(a * 13 + (kind == "v" and 5 or 9), b * 7 + 3, cseed + 29) < C.rim
  end
  -- A segment: V(a, j) on the line X[a] across row j (between columns a - 1 and a); H(i, b) on Y[b] across column i.
  local seg = {}
  local function V(a, j)
    local k = "v," .. a .. "," .. j
    if seg[k] == nil then
      local za, zb = zoned(a - 1, j), zoned(a, j)
      local ok = (za and zb) or ((za or zb) and rim("v", a, j, NX + 1 - a, NY - j))
      if ok and Y[j] then for y = Y[j] + 4, Y[j + 1] - 4, 4 do if not clear(X[a], y) then ok = false end end end
      seg[k] = ok and true or false
    end
    return seg[k]
  end
  local function H(i, b)
    local k = "h," .. i .. "," .. b
    if seg[k] == nil then
      local za, zb = zoned(i, b - 1), zoned(i, b)
      local ok = (za and zb) or ((za or zb) and rim("h", i, b, NX - i, NY + 1 - b))
      if ok and X[i] then for x = X[i] + 4, X[i + 1] - 4, 4 do if not clear(x, Y[b]) then ok = false end end end
      seg[k] = ok and true or false
    end
    return seg[k]
  end
  local cells, at = {}, {}
  local GH = HALF + ((2 - HALF) % 4)
  local oldx, oldy = 0, 0
  for _, b in ipairs(all) do if b.old and b.kind then oldx = math.max(oldx, math.abs(b.x1) + 4); oldy = math.max(oldy, math.abs(b.y1) + 4) end end
  local function cell(x, y, mask)
    -- (The old town's streets cobbled, the boulevard through it asphalt.)
    local old = shared.CITY.cobble and math.abs(x) <= oldx and math.abs(y) <= oldy and math.abs(y) ~= MED
    local c = {i = math.floor((x + GH) / 4), j = math.floor((y + GH) / 4), kind = "orth", mask = mask, city = true,
      style = old and shared.CITY.cobble or C.street}
    cells[#cells + 1] = c
    at[x .. "," .. y] = c
  end
  for a = 1, NX do for b = 1, NY do
    local m = (V(a, b - 1) and 1 or 0) + (H(a, b) and 2 or 0) + (V(a, b) and 4 or 0) + (H(a - 1, b) and 8 or 0)
    if m ~= 0 then cell(X[a], Y[b], m) end
  end end
  for a = 1, NX do for j = 1, NY - 1 do
    if V(a, j) then for y = Y[j] + 4, Y[j + 1] - 4, 4 do cell(X[a], y, 5) end end
  end end
  for i = 1, NX - 1 do for b = 1, NY do
    if H(i, b) then for x = X[i] + 4, X[i + 1] - 4, 4 do cell(x, Y[b], 10) end end
  end end
  local function index(L, v)
    for k = 1, #L - 1 do if v >= L[k] and v < L[k + 1] then return k end end
  end
  local function block_at(x, y)
    local i, j = index(X, x), index(Y, y)
    return i and j and blocks[bk(i, j)]
  end
  local plan = {blocks = all, cells = cells, segments = seg, X = X, Y = Y, median = MED}
  -- Inside the city (no tree of the dressing's, no point of interest): a zoned block's square or a street's cell.
  plan.inside = function(x, y)
    local b = block_at(x, y)
    if b and b.kind then return true end
    return at[(math.floor((x + 2) / 4) * 4) .. "," .. (math.floor((y + 2) / 4) * 4)] ~= nil
  end
  -- A road's cost to cross a block (terrain.lua's router: roads keep to the streets).
  plan.cost = function(x, y)
    local b = block_at(x, y)
    if b and b.kind and x > b.x0 and x < b.x1 and y > b.y0 and y < b.y1 then return 30 end
    return 0
  end
  plan.block_at = block_at
  -- A street's side of a block: whether a street runs along it (n, s, w, e).
  plan.side = function(b)
    return {n = seg["h," .. b.i .. "," .. b.j] == true, s = seg["h," .. b.i .. "," .. (b.j + 1)] == true,
      w = seg["v," .. b.i .. "," .. b.j] == true, e = seg["v," .. (b.i + 1) .. "," .. b.j] == true}
  end
  return plan
end

local function attempt(seed, kind)
  local K = mapgen.KINDS[kind or "valley"] or {}
  local r = 0
  local function j(lo, hi) r = r + 1; return lo + hash(r, 7, seed) * (hi - lo) end
  -- 1. The skeleton.
  local P = {x = -170 + j(-8, 8), y = j(-24, 24)}
  local W1 = {x = -95 + j(-15, 15), y = -78 + j(-18, 14)}
  local W2 = {x = -95 + j(-15, 15), y = 78 + j(-14, 18)}
  local yc = 62 + j(-12, 10)
  local Cn, Cs = {x = 0, y = -yc}, {x = 0, y = yc}
  -- (The corners: its home in the north-west, its lanes along the top and down the west side to the diagonal's middles.)
  if K.corners then
    P = {x = -150 + j(-8, 8), y = -150 + j(-8, 8)}
    W1 = {x = -60 + j(-12, 12), y = -150 + j(-10, 10)}
    W2 = {x = -150 + j(-10, 10), y = -60 + j(-12, 12)}
    local m = 45 + j(-8, 8)
    Cn, Cs = {x = m, y = -m}, {x = -m, y = m}
  end
  local segs = {{P, W1}, {W1, Cn}, {P, W2}, {W2, Cs}}
  -- Its skeleton, by the seed: two lanes round a lake, or three, the third to the map's middle and the oil works
  -- there (three derricks' pay, the middle its own image: one prize for both).
  local three = not K.corners and hash(seed, 3, 17) < 0.5
  local W3 = {x = -82 + j(-10, 10), y = j(-10, 10)}
  local C0 = {x = 0, y = 0}
  if three then
    yc = 74 + j(-6, 8)
    Cn, Cs = {x = 0, y = -yc}, {x = 0, y = yc}
    W1.y, W2.y = -92 + j(-8, 8), 92 + j(-8, 8)
    segs = {{P, W1}, {W1, Cn}, {P, W2}, {W2, Cs}, {P, W3}, {W3, C0}}
  end
  -- (The city: the lanes' middles and a waypoint inside it on a block's middle, a derrick's plaza.)
  local grid = K.city and city_grid(seed)
  if grid then
    local c = grid.snap(0, -math.max(48, yc))
    Cn.x, Cn.y, Cs.x, Cs.y = c.x, c.y, -c.x, -c.y
    for _, w in ipairs({W1, W2}) do
      if math.max(math.abs(w.x), math.abs(w.y)) <= shared.CITY.reach then local m = grid.snap(w.x, w.y); w.x, w.y = m.x, m.y end
    end
  end
  local nseg = #segs
  for i = 1, nseg do segs[#segs + 1] = {img(segs[i][1]), img(segs[i][2])} end
  local function lane_d(x, y)
    local d = 1e9
    for _, g in ipairs(segs) do d = math.min(d, dseg(x, y, g[1], g[2])) end
    return d
  end
  local RH = 40 + j(-4, 6)
  -- The middle between two lanes, by the seed (every map had the same lake there, the map tour): a lake of its own size
  -- and lean, two ponds, or no water and a wood (the heart: terrain.dress thickens its trees there).
  local mid = hash(seed, 11, 23)
  local middle = (three or K.river or K.dry) and "none" or (mid < 0.45 and "lake" or (mid < 0.72 and "ponds" or "wood"))
  local lrx, lean = 70 + j(-14, 22), j(-0.35, 0.35)
  local wseed, mseed = seed * 3 + 101, seed * 5 + 211
  -- 2. The fields.
  local W, H, lane = {}, {}, {}
  -- (W again under numeric keys, for tile_at, the dressing's hottest call: its four string keys a call were most of the
  -- dressing's time, 2026-12-04. The same values; a key of -0, which the string key "-0,k" never matched, misses here too.)
  local WN = {}
  for i = -N - 1, N + 1 do for k = -N - 1, N + 1 do
    local x, y = i * STEP, k * STEP
    local cx, cy = canon(x, y)
    local d = lane_d(cx, cy)
    lane[key(i, k)] = d
    local dh = math.sqrt((cx - P.x) ^ 2 + (cy - P.y) ^ 2)
    local w
    if dh < 56 or K.dry then w = -1
    else
      -- (The noise leads, the lanes' distance only lifts it to 0.6: by distance first, two thirds of the map was water
      -- and every attempt failed its dry check, scenario mapgen.) None within 20 of a lane.
      -- (Less of it, 2026-12-02: a third of each map was sea, its corners all water, the map tour. And no hard edge: at
      -- 26 from a lane and 64 from home it was cut to dry outright, and its shores ran straight beside the lanes and round
      -- the homes in arcs, stepped tile by tile; now the cut eases in over 8 tiles, its line wobbled by a finer noise.)
      w = (snoise(x, y, 70, wseed) - 0.5) * 2.4 - 0.95 + math.min(0.6, math.max(0, d - 26) / 60)
      -- (Its wobble 24 tiles from crest to crest and 12 deep: at 6 deep the shore beside a lane still ran ruler-straight,
      -- seed 2024's wedge lakes.)
      local wob = (snoise(x, y, 24, wseed + 5) - 0.5) * 24 + (snoise(x, y, 9, wseed + 6) - 0.5) * 6
      local cap = math.min((d - 20 + math.max(0, wob)) / 10, (dh - 56 + math.max(0, wob)) / 10) - 1
      if d < 20 then w = -1 else w = math.min(w, cap) end
      if math.abs(cy) > 185 then w = w + 0.2 end
      -- (The middle between the lanes leans wet: on the first look the lanes met in one open plain, the water all at
      -- the map's edges, the points farthest from a lane.)
      local ry = math.max(12, yc - 30)
      local function bowl(ox, oy, rx, rr)
        local ux, uy = cx - ox, cy - oy
        local ex, ey = (ux + uy * lean) / rx, uy / rr
        -- (Lobed by a noise: unbroken, two ponds were two circles.)
        local q = (ex * ex + ey * ey) * (0.5 + snoise(x, y, 18, wseed + 13) * 1.1)
        if q < 1 then w = w + 0.8 * (1 - q) end
      end
      if middle == "lake" then bowl(0, 0, lrx, ry)
      elseif middle == "ponds" then bowl(-lrx * 0.55, -ry * 0.25, lrx * 0.5, ry * 0.9); bowl(lrx * 0.55, ry * 0.25, lrx * 0.5, ry * 0.9) end
    end
    -- (The river: water within K.river of the middle line, x = 0, but at the fords, within K.ford of where a lane
    -- crosses it; the lanes cross at their middles.)
    -- (Meandering, 2026-12-03: a band of x within K.river of 0 drew a canal, ruler-straight down the map, the map tour.
    -- Its middle line f(y) = sin(pi y / yc) times a noise even in y: odd, so the map stays its own image, and through
    -- x = 0 at y = 0 and at the fords, +-yc, where the lanes cross. Its width wobbles by an even noise too.)
    local rcx, rw = cx, K.river
    if K.river then
      local ev = noise(cy, 0, 40, wseed + 21) + noise(-cy, 0, 40, wseed + 21) - 1
      rcx = cx - math.sin(math.pi * cy / yc) * (22 + ev * 30)
      rw = K.river + (noise(cy, 0, 18, wseed + 22) + noise(-cy, 0, 18, wseed + 22) - 1) * 6
    end
    if K.river and dh >= 64 and math.abs(rcx) < rw then
      local ford = false
      for _, c in ipairs({Cn, Cs, three and C0 or Cn}) do if (cx - c.x) ^ 2 + (cy - c.y) ^ 2 < K.ford * K.ford then ford = true end end
      if not ford then w = 1 end
    end
    W[key(i, k)] = w
    WN[(i + 1024) * 2048 + k + 1024] = w
    if dh <= RH then H[key(i, k)] = "home"
    -- (Its distance from a lane wobbled too: at a flat 22 a mesa's rim beside a lane ran in one straight cliff.)
    elseif not K.flat and d > 22 + snoise(x, y, 20, mseed + 3) * 14 and dh > 70 and w < -0.3 and snoise(x, y, 62, mseed) > 0.62 then H[key(i, k)] = "mesa" end
  end end
  local function wet(i, k) return (W[key(i, k)] or 1) > 0 end
  -- 3. Ramps: each plateau's rim along both its lanes; each mesa's rim nearest a lane.
  local ramps = {}
  local function ramp(p, rr) ramps[#ramps + 1] = {x = p.x, y = p.y, r = rr}; ramps[#ramps + 1] = {x = -p.x, y = -p.y, r = rr} end
  -- (14 wide, not 10: a third of a batch's given-up capture trips, 14 of 37, stood 38 to 53 tiles from their home, at
  -- its plateau's rim, by the cliffs' ends at its ramps, 2026-12-01.)
  ramp(along(P, W1, RH), BASE_RAMP); ramp(along(P, W2, RH), BASE_RAMP)
  -- (Three lanes: a third ramp, toward the middle's.)
  if three then ramp(along(P, W3, RH), BASE_RAMP) end
  local seen, comps = {}, {}
  for i = -N, N do for k = -N, N do
    local kk = key(i, k)
    if H[kk] == "mesa" and not seen[kk] then
      local comp, stack = {}, {{i, k}}
      seen[kk] = true
      while #stack > 0 do
        local q = table.remove(stack)
        comp[#comp + 1] = q
        for _, o in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
          local nk = key(q[1] + o[1], q[2] + o[2])
          if H[nk] == "mesa" and not seen[nk] then seen[nk] = true; stack[#stack + 1] = {q[1] + o[1], q[2] + o[2]} end
        end
      end
      comps[#comps + 1] = comp
    end
  end end
  local mesas = {}
  for _, comp in ipairs(comps) do
    local sx, sy = 0, 0
    for _, q in ipairs(comp) do sx = sx + q[1]; sy = sy + q[2] end
    local mx, my = sx / #comp * STEP, sy / #comp * STEP
    -- (Under 14 points flattened: at 6 the first contact sheet showed a scatter of small hills, a ramp each.)
    if #comp < 14 then
      for _, q in ipairs(comp) do H[key(q[1], q[2])] = nil end
    elseif mx < 0 or (mx == 0 and my <= 0) then
      -- (The west half's, or one across the middle: its image is the east's, ramped by the same call.)
      local best, bd
      for _, q in ipairs(comp) do
        local edge = false
        for _, o in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do if H[key(q[1] + o[1], q[2] + o[2])] ~= "mesa" then edge = true end end
        if edge then
          local d = lane[key(q[1], q[2])]
          if not bd or d < bd then best, bd = q, d end
        end
      end
      -- (4 cells, its disc 8: at 6 a ramp beside a corner piece left one open square, still shut, seed 5's outposts.)
      if best then ramp({x = best[1] * STEP + 2, y = best[2] * STEP + 2}, 8) end
      -- (A big mesa a second ramp, at its rim farthest from the first: 9001's 160-point mesa had one ramp 62 tiles from
      -- its repair yard, in a pocket of its rim, and no tank reached the yard, scenario mapgen.)
      if best and #comp >= 80 then
        local far, fd
        for _, q in ipairs(comp) do
          local edge = false
          for _, o in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do if H[key(q[1] + o[1], q[2] + o[2])] ~= "mesa" then edge = true end end
          if edge then
            local d = (q[1] - best[1]) ^ 2 + (q[2] - best[2]) ^ 2
            if not fd or d > fd then far, fd = q, d end
          end
        end
        if far then ramp({x = far[1] * STEP + 2, y = far[2] * STEP + 2}, 8) end
      end
      -- (Ranked by size and nearness to a lane: by size alone the outposts went to the far corners.)
      local ld = lane[key(math.floor(mx / STEP + 0.5), math.floor(my / STEP + 0.5))] or 99
      mesas[#mesas + 1] = {n = #comp, x = mx, y = my, pts = comp, rank = #comp / (1 + ld / 20)}
    end
  end
  table.sort(mesas, function(a, b) return a.rank > b.rank end)
  -- 4. Sites.
  local derricks = {{Cn.x, Cn.y}, {Cs.x, Cs.y}, {W1.x, W1.y}, {-W1.x, -W1.y}}
  local nat = along(P, W2, 58)
  derricks[#derricks + 1] = {nat.x, nat.y}; derricks[#derricks + 1] = {-nat.x, -nat.y}
  local sites = {}
  if three then sites[#sites + 1] = {0, 0, "works"} end
  for _, me in ipairs(mesas) do
    -- (The mesa's point farthest in from its rim, then nearest its middle: at the point nearest its middle alone, corners
    -- 2024's repair yard stood a few tiles from a cliff, and every unit sent to mend there wedged between the two, an
    -- engine unit set beside it moving 2 tiles in 40 s, scenario stallsite. Its rim: the nearest point within RIM steps
    -- not on the mesa.)
    local RIM = 4
    local on = {}
    for _, q in ipairs(me.pts) do on[key(q[1], q[2])] = true end
    local best, bd, bc
    for _, q in ipairs(me.pts) do
      local c = RIM
      for di = -RIM, RIM do for dk = -RIM, RIM do
        if not on[key(q[1] + di, q[2] + dk)] then c = math.min(c, math.max(math.abs(di), math.abs(dk)) - 1) end
      end end
      local d = (q[1] * STEP - me.x) ^ 2 + (q[2] * STEP - me.y) ^ 2
      if not bc or c > bc or (c == bc and d < bd) then best, bd, bc = q, d, c end
    end
    me.site, me.clear = best, bc
  end
  -- (The two first by rank with ROOM steps between its site and the rim; then the roomiest. A thin mesa's point
  -- farthest in was still by its cliffs, and its repair yard filled the strip: no way off it, scenario siteexit on
  -- corners 66 and river 555, once the blockers stopped units being planned through the yard.)
  local ROOM = 2
  local pick = {}
  for _, me in ipairs(mesas) do if me.clear >= ROOM and #pick < 2 then pick[#pick + 1] = me end end
  -- (A mesa under ROOM takes the outpost only, never the yard: river 555's yard, the roomiest of thin mesas, stood in
  -- the mouth of a cliff pocket and shut it, scenario siteexit. A map with one roomy mesa has no yard.)
  if #pick < 1 then
    local rest = {}
    for _, me in ipairs(mesas) do if me.clear < ROOM then rest[#rest + 1] = me end end
    table.sort(rest, function(a, b) return a.clear > b.clear end)
    for _, me in ipairs(rest) do if #pick < 1 then pick[#pick + 1] = me end end
  end
  for m, me in ipairs(pick) do
    local best = me.site
    local kind = m == 1 and "outpost" or "yard"
    sites[#sites + 1] = {best[1] * STEP, best[2] * STEP, kind}; sites[#sites + 1] = {-best[1] * STEP, -best[2] * STEP, kind}
  end
  -- (The AI's ore out by its south lane, a fifth of the way from its waypoint to the lane's middle, 8 tiles off the
  -- lane, as Trucks has it (127 tiles from its base): 0.75 of its home's lane, 81 out, its trucks were never raided
  -- and the AI won 4 of 4, match.sh.)
  local q = {x = -W1.x + (-Cn.x + W1.x) * 0.2, y = -W1.y + (-Cn.y + W1.y) * 0.2}
  local ore = {x = math.floor(q.x), y = math.floor(q.y) + 8, size = 6, amount = 3000}
  -- A landmark a north quarter: the dry low point farthest from the lanes in each.
  local function quarter(x0, x1)
    local best, bd
    for i = math.floor(x0 / STEP), math.floor(x1 / STEP) do for k = math.floor(-205 / STEP), math.floor((K.city and -128 or -110) / STEP) do
      local kk = key(i, k)
      local d = lane[kk]
      local ok = not wet(i, k) and not H[kk] and (W[kk] or 1) < -0.4
      for _, s in ipairs(derricks) do if (i * STEP - s[1]) ^ 2 + (k * STEP - s[2]) ^ 2 < 900 then ok = false end end
      if ok and d > 20 and (not bd or d > bd) then best, bd = {i * STEP, k * STEP}, d end
    end end
    return best
  end
  local landmarks = {quarter(-150, -50), quarter(50, 150)}
  -- 5. Checks: a flood from the player's home over dry points, up or down only within a ramp.
  local function ramped(x, y)
    -- (Within its disc less a square's half: the flood allowed 4 tiles past it, where the relief opens nothing.)
    for _, rp in ipairs(ramps) do if (x - rp.x) ^ 2 + (y - rp.y) ^ 2 <= (rp.r - 2) ^ 2 then return true end end
    return false
  end
  local function high(i, k) return H[key(i, k)] ~= nil end
  local start = {math.floor(P.x / STEP + 0.5), math.floor(P.y / STEP + 0.5)}
  local reached, stack = {[key(start[1], start[2])] = true}, {start}
  while #stack > 0 do
    local q = table.remove(stack)
    for _, o2 in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
      local a, b = q[1] + o2[1], q[2] + o2[2]
      local nk = key(a, b)
      if not reached[nk] and math.abs(a) <= N and math.abs(b) <= N and not wet(a, b) then
        if high(a, b) == high(q[1], q[2]) or ramped(a * STEP, b * STEP) then reached[nk] = true; stack[#stack + 1] = {a, b} end
      end
    end
  end
  local function got(x, y)
    for _, o2 in ipairs({{0, 0}, {1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
      if reached[key(math.floor(x / STEP + 0.5) + o2[1], math.floor(y / STEP + 0.5) + o2[2])] then return true end
    end
    return false
  end
  local why
  if not got(-P.x, -P.y) then why = "the AI's home unreached" end
  for _, d in ipairs(derricks) do if not why and not got(d[1], d[2]) then why = "a derrick unreached" end end
  for _, s in ipairs(sites) do if not why and not got(s[1], s[2]) then why = "a site unreached" end end
  if not why and (wet(math.floor(ore.x / STEP), math.floor(ore.y / STEP)) or H[key(math.floor(ore.x / STEP), math.floor(ore.y / STEP))]) then why = "the ore wet or high" end
  -- Its other fields (ore.lua's kinds; 2026-11-30): a home field 28 tiles to a side of the AI's home on its plateau, and
  -- a rich one 34 tiles from the north lane's middle toward the AI's home, on low ground (its image by the south
  -- lane's): each at the dry point nearest its mark the flood reaches, its square on one level, 14 tiles from any site.
  local function field_at(tx, ty, size, level)
    local best, bd
    for i = math.floor((tx - 16) / STEP), math.floor((tx + 16) / STEP) do for k = math.floor((ty - 16) / STEP), math.floor((ty + 16) / STEP) do
      local x, y = i * STEP, k * STEP
      local ok = got(x, y)
      for _, c in ipairs({{-1, -1}, {1, -1}, {-1, 1}, {1, 1}, {0, 0}}) do
        local ci, ck = math.floor((x + c[1] * (size / 2 + 2)) / STEP + 0.5), math.floor((y + c[2] * (size / 2 + 2)) / STEP + 0.5)
        if wet(ci, ck) or (H[key(ci, ck)] ~= nil) ~= level then ok = false end
      end
      for _, d in ipairs(derricks) do if ok and (d[1] - x) ^ 2 + (d[2] - y) ^ 2 < 196 then ok = false end end
      for _, d in ipairs(sites) do if ok and (d[1] - x) ^ 2 + (d[2] - y) ^ 2 < 196 then ok = false end end
      local d2 = (x - tx) ^ 2 + (y - ty) ^ 2
      if ok and (not bd or d2 < bd) then best, bd = {x = x, y = y}, d2 end
    end end
    return best and {x = math.floor(best.x - size / 2), y = math.floor(best.y - size / 2)}
  end
  local AH = {x = -P.x, y = -P.y}
  local fl = math.sqrt(P.x * P.x + P.y * P.y)
  local px, py = -P.y / fl, P.x / fl
  local home_level = H[key(math.floor(AH.x / STEP + 0.5), math.floor(AH.y / STEP + 0.5))] ~= nil
  local hf = field_at(AH.x + px * 28, AH.y + py * 28, 5, home_level) or field_at(AH.x - px * 28, AH.y - py * 28, 5, home_level)
  local rich_mark = along(Cn, AH, 34)
  local rf = field_at(rich_mark.x, rich_mark.y, 7, false)
  if not why and not hf then why = "no home field" end
  if not why and not rf then why = "no rich field" end
  -- (The city: a field inside it on a block's middle, its blob's box within the block: an open lot, no street over it.
  -- A rich field's box is 11 tiles, 2 past its square each side; the far field's 10.)
  if grid then
    local taken = {}
    local function take(x, y) local m = grid.snap(x, y); taken[m.x .. "," .. m.y] = true; taken[(-m.x) .. "," .. (-m.y)] = true end
    for _, d in ipairs(derricks) do take(d[1], d[2]) end
    for _, d in ipairs(sites) do take(d[1], d[2]) end
    local function snap(f, size, off)
      if not f then return end
      local cx, cy = f.x + size / 2, f.y + size / 2
      if math.max(math.abs(cx), math.abs(cy)) > shared.CITY.reach then return end
      -- (The nearest free block's middle, the old town's and the boulevard's apart.)
      local order = {}
      for _, m in ipairs(grid.mids) do
        if not (math.abs(m.x) <= shared.CITY.old and math.abs(m.y) <= shared.CITY.old) then
          order[#order + 1] = {m = m, d = (m.x - cx) ^ 2 + (m.y - cy) ^ 2}
        end
      end
      table.sort(order, function(a, b) if a.d ~= b.d then return a.d < b.d end if a.m.x ~= b.m.x then return a.m.x < b.m.x end return a.m.y < b.m.y end)
      for k = 1, math.min(9, #order) do
        local m = order[k].m
        if not taken[m.x .. "," .. m.y] then
          taken[m.x .. "," .. m.y], taken[(-m.x) .. "," .. (-m.y)] = true, true
          f.x, f.y = m.x - off, m.y - off
          return
        end
      end
    end
    snap(rf, shared.ORE.rich.size, math.ceil(shared.ORE.rich.size / 2))
    snap(ore, shared.ORE.far.size, math.ceil(shared.ORE.far.size / 2))
  end
  local ores = {{kind = "far", x = ore.x, y = ore.y}}
  if hf then table.insert(ores, 1, {kind = "home", x = hf.x, y = hf.y}) end
  if rf then ores[#ores + 1] = {kind = "rich", x = rf.x, y = rf.y} end
  local dry, all = 0, 0
  for i = -N, N do for k = -N, N do all = all + 1; if not wet(i, k) then dry = dry + 1 end end end
  if not why and dry / all < 0.55 then why = string.format("dry ground %.0f%%", dry / all * 100) end
  -- The city's plan (the kind "city"): its derricks' and sites' blocks plazas, its fields' blocks open lots.
  local city
  if grid then
    local keeps, fields = {}, {}
    for _, d in ipairs(derricks) do keeps[#keeps + 1] = {x = d[1], y = d[2]}; keeps[#keeps + 1] = {x = -d[1], y = -d[2]} end
    for _, d in ipairs(sites) do keeps[#keeps + 1] = {x = d[1], y = d[2]}; keeps[#keeps + 1] = {x = -d[1], y = -d[2]} end
    for _, f in ipairs(ores) do
      local sz = shared.ORE[f.kind].size
      local B = sz + 2 * math.floor(sz / 4 + 0.5)
      local x0, y0 = f.x - (B - sz) / 2, f.y - (B - sz) / 2
      fields[#fields + 1] = {x0 = x0, y0 = y0, x1 = x0 + B, y1 = y0 + B}
      local mx, my = -f.x - sz - (B - sz) / 2, -f.y - sz - (B - sz) / 2
      fields[#fields + 1] = {x0 = mx, y0 = my, x1 = mx + B, y1 = my + B}
    end
    city = city_plan(seed, grid, keeps, fields, {P, {x = -P.x, y = -P.y}})
  end
  local L = {seed = seed, half = HALF, home = {x = math.floor(P.x), y = math.floor(P.y)}, ai = {x = -math.floor(P.x), y = -math.floor(P.y)},
    derricks = derricks, sites = sites, ore = ore, ores = ores, ramps = ramps,
    lanes = three and {{x = Cn.x, y = Cn.y}, {x = Cs.x, y = Cs.y}, {x = C0.x, y = C0.y}} or {{x = Cn.x, y = Cn.y}, {x = Cs.x, y = Cs.y}},
    skeleton = three and "three lanes" or "two lanes", kind = kind or "valley", forest = K.forest, corridor = K.corridor,
    middle = middle, heart = middle == "wood" and {x = 0, y = 0, rx = lrx, ry = math.max(12, yc - 30)} or nil,
    segs = segs,
    -- (The AI's push picks among the lanes' middles: the third's too on three.)
    hulks = {{x = Cn.x - 14, y = Cn.y}, {x = Cn.x + 14, y = Cn.y}}, landmarks = landmarks, mesas = #mesas,
    -- (A derelict town at the north lane's middle, its image at the south's: missions/town.lua, 3 by 3 lots.)
    towns = not K.city and {{x = Cn.x, y = Cn.y}} or {}, city = city, no_yard = K.city,
    dry = dry / all, W = W}
  L.high = function(x, y) return H[key(math.floor(x / STEP + 0.5), math.floor(y / STEP + 0.5))] ~= nil end
  -- A tile's ground: water where the field, read between its four points and broken by a fine noise, is past 0.
  local function wn(i, k)
    if (i == 0 and 1 / i < 0) or (k == 0 and 1 / k < 0) then return nil end
    return WN[(i + 1024) * 2048 + k + 1024]
  end
  L.tile_at = function(x, y)
    if math.abs(x) > HALF or math.abs(y) > HALF then return "out-of-map" end
    local fx, fy = x / STEP, y / STEP
    local i, k = math.floor(fx), math.floor(fy)
    local tx, ty = fx - i, fy - k
    local a, b = wn(i, k) or 1, wn(i + 1, k) or 1
    local c, d = wn(i, k + 1) or 1, wn(i + 1, k + 1) or 1
    -- (Ground for certain where the field is too low for the noises to lift it to the shallows: w is the four corners'
    -- weighted mean, so at most their highest; each snoise lies within 0.5 +- 0.705 (its mean's stretch of 1.41), so
    -- the two breaks add at most 0.705 * (0.3 + 0.2) = 0.3525; under -0.06 - 0.3525 the tile is grass-1 whatever the
    -- noise. The same answer without the noise, for most of the land: the dressing made faster, 2026-12-04.)
    if a < -0.43 and b < -0.43 and c < -0.43 and d < -0.43 then return "grass-1" end
    local w = (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * ty
    -- (Its shore broken at two scales, 14 tiles and 5: at one, 6, the bilinear field drew it as long stepped lines.)
    local w14 = w + (snoise(x, y, 14, wseed + 7) - 0.5) * 0.3
    w = w14 + (snoise(x, y, 5, wseed + 9) - 0.5) * 0.2
    -- (Deep water in a lake's body, shallows at its rim: one pale cyan field edged with sand read as a paint fill. Deep
    -- by the smoother field: by the finest, deep water came speckled.)
    -- (Not vanilla's green water: tried in one zone of each map, 2026-12-03, at the game's zoom a green lake read as a
    -- grassy field, the map tour's 2024.)
    if w14 > 0.45 then return "deepwater" end
    if w > 0.04 then return "water" end
    if w > -0.06 then return "water-shallow" end
    return "grass-1"
  end
  return L, why
end

local cache = {}
-- The layout for a seed: its first attempt to pass the checks (seed, seed + 1, ...; at most 16).
local last_seed, last_kind, last_L
function mapgen.generate(seed, kind)
  -- (The same layout as the last call's without its key built: slice.tile_at asks for it on every tile.)
  if seed == last_seed and kind == last_kind and last_L then return last_L end
  local ck = seed .. ":" .. (kind or "valley")
  if cache[ck] then last_seed, last_kind, last_L = seed, kind, cache[ck] end
  if cache[ck] then return cache[ck] end
  local L, why
  for a = 0, 15 do
    L, why = attempt(seed + a, kind)
    L.attempts = a + 1
    if not why then break end
    log("ert mapgen: seed " .. (seed + a) .. " refused, " .. why)
  end
  L.refused = why
  cache[ck] = L
  last_seed, last_kind, last_L = seed, kind, L
  return L
end

return mapgen
