-- A mission's map dressed from its seed, over the layout its tile_at lays (the author, 2026-11-28, without hand
-- design). The layout stays the mission's (water, lanes, where bases and derricks stand); this adds, all from noise
-- keyed by the seed:
--   ground: grass of four kinds, dry patches, dirt, sand along the shores;
--   roads: worn tracks between the bases, the derricks and the passes (a mission's lanes or fords), so the routes read;
--   forests and rocks: in patches the noise picks, never on a base, a derrick, the ore, an entity of a side or a road's
--     corridor, so they make flanks and cover and close no route (scenario terrain: a battle tank's path from each base
--     to the other and to every derrick);
--   the engine's decoratives over the new ground.
-- Deterministic: the noise is a hash of the cell and the seed (no math.random), and the order of placing is fixed.
local shared = require("shared")
local relief = require("scripts.missions.relief")

local terrain = {}

local M32 = 4294967296
-- (The library's functions held as locals, the lattice's corners remembered and the octaves written out: the same
-- arithmetic in the same order, so the same values to the bit, about three times as fast; the dressing made faster,
-- 2026-12-04, DESIGN.md.)
local bxor, rshift, floor = bit32.bxor, bit32.rshift, math.floor
local function hash(ix, iy, seed)
  local h = bxor((ix * 73856093) % M32, (iy * 19349663) % M32, (seed * 83492791) % M32)
  h = bxor(h, rshift(h, 13))
  h = (h * 1103515) % M32
  h = bxor(h, rshift(h, 16))
  return h / M32
end
terrain.hash = hash

-- Value noise, 0 to 1: the lattice's hashes, smoothly interpolated; three octaves, each on a lattice turned its own
-- way (on one square lattice its patches stood square to the map: a grass block with straight sides, the screenshots
-- showed), the finest breaking the edges.
local function smooth(t) return t * t * (3 - 2 * t) end
-- (Each seed's last two lattice squares and their four corners' hashes: the next point read is mostly in one of them,
-- snoise reading a point and its image by turns.)
local corners = {}
local function value(x, y, seed)
  local ix, iy = floor(x), floor(y)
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
    -- (Over the one not read last.)
    local o = 6 - m[13]
    m[o + 1], m[o + 2], m[o + 3], m[o + 4], m[o + 5], m[o + 6], m[13] = ix, iy, a, b, c, d, o
  end
  return (a + (b - a) * fx) + ((c + (d - c) * fx) - (a + (b - a) * fx)) * fy
end
local TURNS = {{math.cos(0.5), math.sin(0.5)}, {math.cos(1.7), math.sin(1.7)}, {math.cos(2.9), math.sin(2.9)}}
local OCTAVES = {{1, 0.6}, {0.42, 0.28}, {0.17, 0.12}}   -- {scale share, weight}
local C1, S1, C2, S2, C3, S3 = TURNS[1][1], TURNS[1][2], TURNS[2][1], TURNS[2][2], TURNS[3][1], TURNS[3][2]
local K1, K2, K3, W1, W2, W3 = OCTAVES[1][1], OCTAVES[2][1], OCTAVES[3][1], OCTAVES[1][2], OCTAVES[2][2], OCTAVES[3][2]
local function noise(x, y, scale, seed)
  local v = 0
  local k = scale * K1
  v = v + W1 * value((x * C1 - y * S1) / k, (x * S1 + y * C1) / k, seed)
  k = scale * K2
  v = v + W2 * value((x * C2 - y * S2) / k, (x * S2 + y * C2) / k, seed + 101)
  k = scale * K3
  v = v + W3 * value((x * C3 - y * S3) / k, (x * S3 + y * C3) / k, seed + 202)
  return v
end
terrain.noise = noise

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

-- (Any water: water, deep, shallow, mud and the green pair.)
local function wet(name) return name:find("water") ~= nil end

local function dist_seg(px, py, a, b)
  local dx, dy = b.x - a.x, b.y - a.y
  local l2 = dx * dx + dy * dy
  local t = l2 > 0 and math.max(0, math.min(1, ((px - a.x) * dx + (py - a.y) * dy) / l2)) or 0
  local qx, qy = a.x + t * dx - px, a.y + t * dy - py
  return math.sqrt(qx * qx + qy * qy)
end

local function dry_line(tile_at, a, b)
  local d = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
  local n = math.max(1, math.ceil(d / 2))
  for i = 0, n do
    local t = i / n
    local tl = tile_at(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)
    if wet(tl) or tl == "out-of-map" then return false end
  end
  return true
end

-- The roads: the shortest dry way on a grid of CELL tiles (A*, 8 ways, dearer by water so a road keeps off the shore),
-- then pulled straight wherever a straight run is dry. No pass is needed: a lake or a river is gone round, and a road
-- crosses a ford because the ford is dry.
local CELL = 4
-- (A binary heap on two arrays, its nodes and their keys, and its size, h.n: the swaps of one of {node, key} pairs, so
-- the same order of pops, ties and all, without a table a push; the corners map's roads took 2 s, 2026-12-04.)
local function heap_new() return {n = 0, nodes = {}, keys = {}} end
local function heap_push(h, node, f)
  local i = h.n + 1
  local hn, hf = h.nodes, h.keys
  h.n = i
  hn[i], hf[i] = node, f
  while i > 1 do
    local j = floor(i / 2)
    if hf[j] <= hf[i] then break end
    hn[i], hn[j] = hn[j], hn[i]; hf[i], hf[j] = hf[j], hf[i]; i = j
  end
end
local function heap_pop(h)
  local hn, hf = h.nodes, h.keys
  local top, n = hn[1], h.n
  local ln, lf = hn[n], hf[n]
  hn[n], hf[n] = nil, nil
  n = n - 1
  h.n = n
  if n > 0 then
    hn[1], hf[1] = ln, lf
    local i = 1
    while true do
      local l, r, m = 2 * i, 2 * i + 1, i
      if l <= n and hf[l] < hf[m] then m = l end
      if r <= n and hf[r] < hf[m] then m = r end
      if m == i then break end
      hn[i], hn[m] = hn[m], hn[i]; hf[i], hf[m] = hf[m], hf[i]; i = m
    end
  end
  return top
end

local function grid_path(tile_at, a, b, half)
  local n = math.floor(2 * half / CELL)
  local function cell(p) return math.max(0, math.min(n - 1, math.floor((p.x + half) / CELL))), math.max(0, math.min(n - 1, math.floor((p.y + half) / CELL))) end
  local function centre(i, j) return -half + (i + 0.5) * CELL, -half + (j + 0.5) * CELL end
  local dry, near = {}, {}
  local function is_dry(i, j)
    local k = j * n + i
    if dry[k] == nil then
      local x, y = centre(i, j)
      local ok = true
      for _, o in ipairs({{0, 0}, {-1.5, -1.5}, {1.5, -1.5}, {-1.5, 1.5}, {1.5, 1.5}}) do
        local t = tile_at(x + o[1], y + o[2])
        if wet(t) or t == "out-of-map" then ok = false; break end
      end
      dry[k] = ok
    end
    return dry[k]
  end
  local function by_water(i, j)
    local k = j * n + i
    if near[k] == nil then
      near[k] = false
      for di = -2, 2 do for dj = -2, 2 do
        local ii, jj = i + di, j + dj
        if ii >= 0 and jj >= 0 and ii < n and jj < n and not is_dry(ii, jj) then near[k] = true end
      end end
    end
    return near[k]
  end
  local si, sj = cell(a)
  local gi, gj = cell(b)
  local start, goal = sj * n + si, gj * n + gi
  local g, from, closed = {[start] = 0}, {}, {}
  local h = heap_new()
  local function est(i, j) local dx, dy = math.abs(i - gi), math.abs(j - gj); return math.max(dx, dy) + 0.414 * math.min(dx, dy) end
  heap_push(h, start, est(si, sj))
  while h.n > 0 do
    local k = heap_pop(h)
    if k == goal then break end
    if not closed[k] then
      closed[k] = true
      local i, j = k % n, math.floor(k / n)
      for di = -1, 1 do for dj = -1, 1 do
        if di ~= 0 or dj ~= 0 then
          local ii, jj = i + di, j + dj
          local kk = jj * n + ii
          if ii >= 0 and jj >= 0 and ii < n and jj < n and not closed[kk] and (is_dry(ii, jj) or kk == goal) then
            local c = g[k] + ((di ~= 0 and dj ~= 0) and 1.414 or 1) * (by_water(ii, jj) and 3 or 1)
            if not g[kk] or c < g[kk] then
              g[kk], from[kk] = c, k
              heap_push(h, kk, c + est(ii, jj))
            end
          end
        end
      end end
    end
  end
  if not g[goal] then return nil end
  local cells = {}
  local k = goal
  while k do
    local x, y = centre(k % n, math.floor(k / n))
    table.insert(cells, 1, {x = x, y = y})
    k = from[k]
  end
  cells[1], cells[#cells] = {x = a.x, y = a.y}, {x = b.x, y = b.y}
  -- Pulled straight: from each kept point, the farthest point a dry line reaches.
  local out, i = {cells[1]}, 1
  while i < #cells do
    local j = #cells
    while j > i + 1 and not dry_line(tile_at, cells[i], cells[j]) do j = j - 1 end
    out[#out + 1] = cells[j]
    i = j
  end
  return out
end

local function route(tile_at, a, b, half, out)
  local pts = grid_path(tile_at, a, b, half)
  if not pts then return end
  for i = 1, #pts - 1 do out[#out + 1] = {pts[i], pts[i + 1]} end
end

local function pt(p) return {x = p.x or p[1], y = p.y or p[2]} end

-- Roads on the road kit's grid (spots.grid: scripts/roads.lua lays a piece a cell; the author, 2026-12-02). A* over
-- CELL-tile cells, each cell entered by a side and left by another, in one of these ways (a state machine: its phase):
--   on a straight run: straight on; a corner (a quarter turn, dear: GRID_TURN); or the first half of a bend onto a
--   diagonal (bend-a, straight on but curving: GRID_BEND), whose next cell is its second half (bend-b, left by the side
--   a quarter turn over: the diagonal's first step);
--   on a diagonal: a chord (left by the side the other way from the one before, a staircase whose chords make one
--   straight line: 0.707 a cell); or a bend off it (bend-b, left a quarter turn over, then bend-a straight on: a run).
-- A road keeps off water as above. A branch (a derrick's) ends at a cell of the roads laid that is on a straight run
-- (a straight, a corner or an end there: a tee or a crossing made; never a chord or a bend), arriving on a straight run.
-- Returns the segments (from the side a cell is entered by to the side it is left by, for the corridors and the
-- yards) and the cells: {i, j, kind = "orth" (mask of its sides) | "chord" | "bend-a" | "bend-b", a, b (the sides)}.
local GRID_TURN, GRID_BEND = 6, 2
local NS, ES, SS, WS = 1, 2, 4, 8
local SIDE_STEP = {[1] = {0, -1}, [2] = {1, 0}, [4] = {0, 1}, [8] = {-1, 0}}
local OPP = {[1] = 4, [2] = 8, [4] = 1, [8] = 2}
local CW = {[1] = 2, [2] = 4, [4] = 8, [8] = 1}
local CCW = {[1] = 8, [2] = 1, [4] = 2, [8] = 4}
local SIDE_IX = {[1] = 0, [2] = 1, [4] = 2, [8] = 3}
local IX_SIDE = {[0] = 1, 2, 4, 8}
-- Phases: what the cell entered is to be.
local ORTH, A_CCW, A_CW, D_CCW, D_CW, R_CCW, R_CW = 0, 1, 2, 3, 4, 5, 6
-- spots.mirror (a point-symmetric map, the generated skirmish's): the grid's origin moved so the map's middle is a cell's
-- middle (its half side 2 past a multiple of CELL: a cell's image through the middle is a cell, i to n - 1 - i), the
-- roads routed on the player's half alone (home to the nearer of spots.towns, the other towns branching to them, each
-- derrick on the player's side, d or its image, branching), and every cell laid again at its image (its sides turned
-- round): the two halves the same, joined at the towns. Returns segs, cells and the grid's half side.
local GRID_TURN_SIDE = {[1] = 4, [2] = 8, [4] = 1, [8] = 2}
local PROBES = {{0, 0}, {-1.5, -1.5}, {1.5, -1.5}, {-1.5, 1.5}, {1.5, 1.5}}
local function grid_roads(tile_at, spots, half)
  if spots.mirror then half = half + ((2 - half) % CELL) end
  local n = math.floor(2 * half / CELL)
  local function cell(p) return math.max(0, math.min(n - 1, math.floor((p.x + half) / CELL))), math.max(0, math.min(n - 1, math.floor((p.y + half) / CELL))) end
  local function centre(i, j) return {x = -half + (i + 0.5) * CELL, y = -half + (j + 0.5) * CELL} end
  local function mid(i, j, side)
    local c = centre(i, j)
    local o = SIDE_STEP[side]
    return {x = c.x + o[1] * CELL / 2, y = c.y + o[2] * CELL / 2}
  end
  local cost = {}
  -- (A cell's middle's tile kept: read by itself and by the 24 cells round it, the corners map's net took 3 s.)
  local mids = {}
  local function mid_tile(i, j)
    local k = i * 65536 + j
    local t = mids[k]
    if t == nil then local q = centre(i, j); t = tile_at(q.x, q.y); mids[k] = t end
    return t
  end
  local function step_cost(i, j)
    if i < 0 or j < 0 or i >= n or j >= n then return false end
    local k = j * n + i
    if cost[k] == nil then
      local c = centre(i, j)
      local v = 1
      for oi, o in ipairs(PROBES) do
        local t = oi == 1 and mid_tile(i, j) or tile_at(c.x + o[1], c.y + o[2])
        if wet(t) or t == "out-of-map" then v = false; break end
      end
      if v then
        for di = -2, 2 do for dj = -2, 2 do
          local t = mid_tile(i + di, j + dj)
          if wet(t) or t == "out-of-map" then v = 3 end
        end end
        -- (An ore field's ground dear too: a road laid across the rich field, the shot.)
        for _, f in ipairs(spots.ores or {}) do
          local q = pt(f)
          local r = (f.size or 6) / 2 + 5
          if math.abs(c.x - q.x) < r and math.abs(c.y - q.y) < r then v = v + 12 end
        end
        -- (A mirrored net's far half dear: a road of the player's half that strayed past the middle line came back as its
        -- own image a few cells off, two roads side by side through seed 555's town.)
        if spots.mirror and c.x > 6 then v = v + 40 end
        -- (And a road that runs along the middle drawn onto its column, which is its own image, off the three beside it
        -- on the west: a branch from the south town north 12 tiles west of the middle came back 12 tiles east of it.)
        if spots.mirror and c.x >= -14 and c.x < -2 then v = v + 3 end
        if spots.mirror and math.abs(c.x) <= 2 then v = v * 0.6 end
        -- (spots.city_cost: a city's blocks dear, so the roads keep to its streets.)
        if spots.city_cost then v = v + spots.city_cost(c.x, c.y) end
        -- (spots.base_r: a base's ground dear, so roads go round it: drawn through, they ran under its buildings.)
        local R = spots.base_r
        if R then
          for _, b in ipairs({spots.player, spots.ai}) do
            local q = pt(b)
            if math.abs(c.x - q.x) < R and math.abs(c.y - q.y) < R then v = v + 12 end
          end
        end
      end
      cost[k] = v
    end
    return cost[k]
  end
  local laid = {}   -- [cell key] = the cell laid ({i, j, kind, ...})
  local cells_out, segs = {}, {}
  local function key(i, j) return j * n + i end
  local function sk(i, j, side, ph) return ((key(i, j) * 4 + SIDE_IX[side]) * 7) + ph end
  local function unsk(k)
    local ph = k % 7; k = (k - ph) / 7
    local si = k % 4; k = (k - si) / 4
    return k % n, math.floor(k / n), IX_SIDE[si], ph
  end
  -- From a's cell to goal (a cell key, with its heuristic) or to any laid cell on a straight run.
  local function search(a, goal, branch)
    local si, sj = cell(a)
    local gi, gj
    if goal then gi, gj = goal % n, math.floor(goal / n) end
    local g, from, how, closed, h = {}, {}, {}, {}, heap_new()
    local function est(i, j)
      if not gi then return 0 end
      local dx, dy = math.abs(i - gi), math.abs(j - gj)
      return math.max(dx, dy) + 0.414 * math.min(dx, dy)
    end
    -- (The piece, the cell (pi, pj) laid as kind, made only for a push kept: orth with its mask p1, else sides p1, p2.)
    local function push(i, j, side, ph, gg, parent, pi, pj, kind, p1, p2)
      local c = step_cost(i, j)
      local lk = laid[key(i, j)]
      local is_goal = (goal and key(i, j) == goal) or (branch and lk and lk.kind == "orth")
      if not c and not is_goal then return end
      if lk and not (is_goal and ph == ORTH) then return end
      local k = sk(i, j, side, ph)
      if closed[k] or (g[k] and g[k] <= gg) then return end
      g[k], from[k] = gg, parent
      if kind == "orth" then how[k] = {i = pi, j = pj, kind = kind, mask = p1} else how[k] = {i = pi, j = pj, kind = kind, a = p1, b = p2} end
      heap_push(h, k, gg + est(i, j))
    end
    -- From the cell (i, j), state k at cost base, out by side x.
    local function go(i, j, k, base, x, nph, extra, kind, p1, p2)
      local o = SIDE_STEP[x]
      local ii, jj = i + o[1], j + o[2]
      local c = step_cost(ii, jj) or 1
      push(ii, jj, OPP[x], nph, base + c * extra, k, i, j, kind, p1, p2)
    end
    -- The start: an end, left by any side.
    for _, x in ipairs({1, 2, 4, 8}) do
      local o = SIDE_STEP[x]
      push(si + o[1], sj + o[2], OPP[x], ORTH, 1, false, si, sj, "orth", x)
    end
    local found
    while h.n > 0 do
      local k = heap_pop(h)
      if not closed[k] then
        closed[k] = true
        local i, j, e, ph = unsk(k)
        local lk = laid[key(i, j)]
        if ph == ORTH and ((goal and key(i, j) == goal) or (branch and lk and lk.kind == "orth")) then found = k; break end
        local m = OPP[e]   -- the way it moves
        local base = g[k]
        if ph == ORTH then
          go(i, j, k, base, m, ORTH, 1, "orth", e + m)
          go(i, j, k, base, CW[m], ORTH, 1 + GRID_TURN, "orth", e + CW[m])
          go(i, j, k, base, CCW[m], ORTH, 1 + GRID_TURN, "orth", e + CCW[m])
          go(i, j, k, base, m, A_CCW, 1 + GRID_BEND, "bend-a", e, CCW[m])
          go(i, j, k, base, m, A_CW, 1 + GRID_BEND, "bend-a", e, CW[m])
        elseif ph == A_CCW or ph == A_CW then
          -- bend-b: left a quarter turn over; the chords after it leave by the way the road came.
          local x = ph == A_CCW and CCW[m] or CW[m]
          go(i, j, k, base, x, ph == A_CCW and D_CW or D_CCW, 1, "bend-b", e, x)
        elseif ph == D_CCW or ph == D_CW then
          local x = ph == D_CCW and CCW[m] or CW[m]
          go(i, j, k, base, x, ph == D_CCW and D_CW or D_CCW, 0.707, "chord", e, x)
          -- Off the diagonal: bend-b, its straight side the one it leaves by, then bend-a straight on.
          go(i, j, k, base, x, ph == D_CCW and R_CCW or R_CW, 1 + GRID_BEND, "bend-b", x, e)
        elseif ph == R_CCW or ph == R_CW then
          -- bend-a after a bend off: its far side the one it leaves by, its turn side toward the diagonal.
          go(i, j, k, base, m, ORTH, 1, "bend-a", m, ph == R_CCW and CCW[m] or CW[m])
        end
      end
    end
    if not found then return nil end
    local list = {}
    local k = found
    local gi2, gj2, ge = unsk(found)
    list[1] = {i = gi2, j = gj2, kind = "orth", mask = ge, goal = true}
    while k do
      if how[k] then table.insert(list, 1, how[k]) end
      k = from[k]
    end
    return list
  end
  local function add(list)
    if not list then return end
    for _, c in ipairs(list) do
      local kk = key(c.i, c.j)
      local old = laid[kk]
      if old and old.kind == "orth" and c.kind == "orth" then old.mask = bit32.bor(old.mask, c.mask)
      elseif not old then laid[kk] = c; cells_out[#cells_out + 1] = c end
      -- Its segment: from the side it is entered by to the side it is left by (an end: from its middle).
      local sides = {}
      if c.kind == "orth" then
        for _, sd in ipairs({1, 2, 4, 8}) do if bit32.band(c.mask, sd) ~= 0 then sides[#sides + 1] = sd end end
      else sides = {c.a, c.b} end
      if #sides == 1 then segs[#segs + 1] = {centre(c.i, c.j), mid(c.i, c.j, sides[1])}
      elseif #sides >= 2 then segs[#segs + 1] = {mid(c.i, c.j, sides[1]), mid(c.i, c.j, sides[2])} end
    end
  end
  local home, ai = pt(spots.player), pt(spots.ai)
  local function to(p) local i, j = cell(p); return key(i, j) end
  -- (spots.prelaid: a city's streets, laid before any road is routed (their own image already); the roads join them as
  -- they join a road laid. Not among the segments: a corridor a street would keep the dressing's trees off the city,
  -- which spots.city does, and the clearing test went over some 3,000 of them for each tree.)
  for _, c in ipairs(spots.prelaid or {}) do
    local kk = key(c.i, c.j)
    if not laid[kk] then
      local cc = {i = c.i, j = c.j, kind = "orth", mask = c.mask, style = c.style, city = true}
      laid[kk] = cc; cells_out[#cells_out + 1] = cc
    end
  end
  if spots.mirror then
    local towns = {}
    for _, t in ipairs(spots.towns or {}) do towns[#towns + 1] = pt(t) end
    table.sort(towns, function(a, b) return (a.x - home.x) ^ 2 + (a.y - home.y) ^ 2 < (b.x - home.x) ^ 2 + (b.y - home.y) ^ 2 end)
    -- (From the base's edge toward the first town, when spots.base_r: its road begins where its base ends.)
    local from = home
    local first = towns[1] or {x = 0, y = 0}
    if spots.base_r then
      local dx, dy = first.x - home.x, first.y - home.y
      local l = math.max(1, math.sqrt(dx * dx + dy * dy))
      local r = spots.base_r + 2
      from = {x = home.x + dx / l * r, y = home.y + dy / l * r}
    end
    -- (To a city's streets, the nearest: its middle is a block.)
    if spots.prelaid then add(search(from, nil, true)) else add(search(from, to(first))) end
    for k = 2, #towns do add(search(towns[k], nil, true)) end
    for _, d in ipairs(spots.derricks or {}) do
      local q = pt(d)
      -- (Not one in a city: it stands in a plaza between its streets, and its branch ended as a stub under it, the shot.)
      if spots.city and spots.city(q.x, q.y) then goto next_derrick end
      local m = {x = -q.x, y = -q.y}
      if (m.x - home.x) ^ 2 + (m.y - home.y) ^ 2 < (q.x - home.x) ^ 2 + (q.y - home.y) ^ 2 then q = m end
      add(search(q, nil, true))
      ::next_derrick::
    end
    -- Roads off the map (C&C's roads come from beyond its edge; every map's net was one closed ring round the lanes, the
    -- map tour): by the layout, from the edge nearest the first town and from the edge behind the base, each where the
    -- edge is dry, a branch to the net (the image laid with the rest).
    local rs = math.floor(math.abs(home.x * 7919 + home.y * 104729)) % 1000003
    local function edge_road(p, dir, chance, salt)
      if hash(rs, salt, 5) >= chance then return end
      for k = 0, 6 do
        local off = (k % 2 == 0 and 1 or -1) * math.floor((k + 1) / 2) * 8
        local q = {x = dir.x ~= 0 and dir.x * (half - 6) or p.x + off, y = dir.y ~= 0 and dir.y * (half - 6) or p.y + off}
        local dry = true
        for r = 0, 12, 3 do
          if wet(tile_at(q.x - dir.x * r, q.y - dir.y * r)) or tile_at(q.x - dir.x * r, q.y - dir.y * r) == "out-of-map" then dry = false end
        end
        if dry then
          local list = search(q, nil, true)
          if list then add(list); return end
        end
      end
    end
    local nt = first
    for _, t in ipairs(towns) do if t.y < nt.y then nt = t end end
    -- (Beside the town, 28 tiles off its middle: straight down into it, the road took its lots, seed 555's town.)
    edge_road({x = nt.x + (hash(rs, 3, 5) < 0.5 and -28 or 28), y = nt.y}, {x = 0, y = -1}, 0.75, 1)
    edge_road(home, {x = home.x < 0 and -1 or 1, y = 0}, 0.5, 2)
    -- Each cell at its image, its sides turned round; where an image falls on a cell laid, two straights' sides join, and
    -- any other meeting keeps the cell laid (counted: a seam).
    local base = {}
    for _, c in ipairs(cells_out) do base[#base + 1] = c end
    local nseg = #segs
    local seams = 0
    for _, c in ipairs(base) do
      local mi, mj = n - 1 - c.i, n - 1 - c.j
      local mc
      if c.kind == "orth" then
        local m = 0
        for _, sd in ipairs({1, 2, 4, 8}) do if bit32.band(c.mask, sd) ~= 0 then m = m + GRID_TURN_SIDE[sd] end end
        mc = {i = mi, j = mj, kind = "orth", mask = m}
      else
        mc = {i = mi, j = mj, kind = c.kind, a = GRID_TURN_SIDE[c.a], b = GRID_TURN_SIDE[c.b]}
      end
      local kk = key(mi, mj)
      local old = laid[kk]
      if not old then laid[kk] = mc; cells_out[#cells_out + 1] = mc
      elseif old.kind == "orth" and mc.kind == "orth" then old.mask = bit32.bor(old.mask, mc.mask)
      elseif old ~= c then seams = seams + 1 end
    end
    for k = 1, nseg do
      local g = segs[k]
      segs[#segs + 1] = {{x = -g[1].x, y = -g[1].y}, {x = -g[2].x, y = -g[2].y}}
    end
    log("ert roads: grid mirrored, " .. #cells_out .. " cells, " .. seams .. " seams")
    return segs, cells_out, half
  end
  -- (spots.approach: a point the road comes by last, in a straight line on to the far end: the office's road turned
  -- inside its compound and came in by its corner, the shot.)
  if spots.approach then
    local q = pt(spots.approach)
    add(search(home, to(q)))
    add(search(q, to(ai), false))
  else
    add(search(home, to(ai)))
  end
  for _, d in ipairs(spots.derricks or {}) do add(search(pt(d), nil, true)) end
  return segs, cells_out, half
end
terrain.grid_roads = grid_roads

-- The roads of a mission: each base to the other and to every derrick (the derricks to their nearer base only).
function terrain.roads(tile_at, spots, half)
  if spots.grid then return grid_roads(tile_at, spots, half) end
  local segs = {}
  local home, ai = pt(spots.player), pt(spots.ai)
  route(tile_at, home, ai, half, segs)
  for _, d in ipairs(spots.derricks or {}) do
    local q = pt(d)
    local dh = (q.x - home.x) ^ 2 + (q.y - home.y) ^ 2
    local da = (q.x - ai.x) ^ 2 + (q.y - ai.y) ^ 2
    route(tile_at, dh <= da and home or ai, q, half, segs)
  end
  return segs
end

local OBSTACLE_GAP = 2.2   -- tiles, edge to edge, a tree or rock keeps from any other (a narrower gap stalls a man for good)
local TREES_LUSH = {"tree-01", "tree-02", "tree-03", "tree-04", "tree-05", "tree-02-red"}
local TREES_DRY = {"tree-06", "tree-07", "tree-08", "tree-09", "dry-tree", "dead-tree-desert"}
local ROCKS = {"huge-rock", "big-rock", "big-sand-rock"}
local function present(list)
  local out = {}
  for _, n in ipairs(list) do if prototypes.entity[n] then out[#out + 1] = n end end
  return out
end

-- The ground's tile at a dry cell: by moisture (two noise fields), sand by water, a road's track over it; drier on high
-- ground (the maps consult's item 3: a plateau's top reads as a plateau).
-- Made for one dressing: ground(i, j) the tile (i, j)'s (its middle x, y = i + 0.5, j + 0.5), and at(i, j) tile_at at a
-- tile's middle. (Each kept: a tile's own look-up and its neighbours' straight shore looks read the same middles, up to
-- 17 times each; and under the symmetry a tile's fields are its image's, snoise the same at (x, y) and (-x, -y) to the
-- bit. Begun from a generated skirmish the ground took 23 s of the window's 30, 2026-12-04.)
local function grounds(tile_at, seed, point)
  local here, wetness = {}, {}
  local function at(i, j)
    local k = i * 65536 + j
    local v = here[k]
    if v == nil then v = tile_at(i + 0.5, j + 0.5); here[k] = v end
    return v
  end
  local function soaked(name)
    local v = wetness[name]
    if v == nil then v = wet(name); wetness[name] = v end
    return v
  end
  local function wet_at(x, y) return soaked(tile_at(x, y)) end
  local function wet_mid(i, j) return soaked(at(i, j)) end
  local fields = {{}, {}, {}, {}}
  local function field(f, i, j, x, y, scale, sd)
    if not point then return noise(x, y, scale, sd) end
    if x > 0 then i, j = -i - 1, -j - 1 end
    local t, k = fields[f], i * 65536 + j
    local v = t[k]
    if v == nil then v = snoise(x, y, scale, sd); t[k] = v end
    return v
  end
  -- A shore: sand 1 to 3 tiles wide by a noise, wet sand (sand-2) nearest the water, looked for in eight ways (at four,
  -- 3 tiles off, the band was cut in steps along a diagonal shore, the map tour): wet sand where any look 1 tile off
  -- finds water, sand where any 2 to sw off does. (The straight looks first, they are kept: a look at a diagonal is a
  -- point no other tile reads.)
  local function diagonal(x, y, r)
    local p, q = 0.7 * r, -0.7 * r
    return wet_at(x + p, y + p) or wet_at(x + q, y + p) or wet_at(x + p, y + q) or wet_at(x + q, y + q)
  end
  local function shore(i, j, x, y, sw)
    if sw < 1 then return nil end
    if wet_mid(i + 1, j) or wet_mid(i - 1, j) or wet_mid(i, j + 1) or wet_mid(i, j - 1) or diagonal(x, y, 1) then return "sand-2" end
    for r = 2, sw do
      if wet_mid(i + r, j) or wet_mid(i - r, j) or wet_mid(i, j + r) or wet_mid(i, j - r) then return "sand-1" end
    end
    for r = 2, sw do if diagonal(x, y, r) then return "sand-1" end end
    return nil
  end
  local function ground(i, j)
    local x, y = i + 0.5, j + 0.5
    local sand = shore(i, j, x, y, 1 + floor(field(3, i, j, x, y, 9, seed + 83) * 3.2))
    if sand then return sand end
    local m = field(1, i, j, x, y, 70, seed)
    -- (Broad zones under it, a field of 220 tiles: a lush side and an arid one. At 70 alone the ground was one even
    -- camouflage of grass and red desert blobs the same size over the whole map, the map tour.)
    m = m + (field(2, i, j, x, y, 220, seed + 97) - 0.5) * 0.5
    if relief.height_at(x, y) == 1 then m = m - 0.22 else m = m + 0.06 end
    -- (Grass on 65% of the land: the field's 35th percentile is 0.46.)
    -- (Within each kind its shades, by a finer field (the author, 2026-12-02, of more ground: the maps read as two-tone
    -- patches). They blend: shot tiles, ten pairs, each family and across them. An earlier note had two shades of one
    -- ground meeting as stepped blocks; not in 2.1.)
    local d = field(4, i, j, x, y, 18, seed + 61)
    -- (Between grass and desert a band of dry grass and dry dirt: green met orange in one hard line.)
    if m > 0.4 and m <= 0.47 then return d > 0.55 and "dry-dirt" or "grass-4" end
    if m > 0.46 then
      if m > 0.68 and d > 0.5 then return "grass-3" end
      if d < 0.3 then return "grass-2" end
      return "grass-1"
    end
    if d > 0.64 then return "dirt-4" end
    if d < 0.26 then return "red-desert-1" end
    return "red-desert-0"
  end
  return ground, at
end

-- Dresses the mission now laid. spots: {player, ai, derricks, ore}; passes: points a road may go by; half: the map's
-- half side. Returns a count of what it put down (the terrain scenario reads it).
-- symmetry "point": the dressing the same at (x, y) and (-x, -y), as the layouts of a fair map are (Trucks, Pact: each
-- base the other's image through the middle); a cell's noise is read at its canonical half (x < 0, or x = 0 and y <= 0).
function terrain.dress(tile_at, spots, passes, half, seed, symmetry)
  local s = game.surfaces.nauvis
  local point = symmetry == "point"
  local function canon(x, y)
    if point and (x > 0 or (x == 0 and y > 0)) then return -x, -y, true end
    return x, y, false
  end
  seed = (seed or 12345) % 1000003
  passes = passes or {}
  for k in pairs(corners) do corners[k] = nil end
  -- (Its parts timed into the log: the begin of a generated skirmish froze the window 30 s, most of it here.)
  local clock, total = helpers.create_profiler(), helpers.create_profiler()
  local laps = {}
  local function lap(name) clock.stop(); laps[#laps + 1] = name; laps[#laps + 1] = ": "; laps[#laps + 1] = clock; laps[#laps + 1] = ", "; clock = helpers.create_profiler() end
  local segs, cells, grid_half = terrain.roads(tile_at, spots, half)
  lap("roads")
  local out = {tiles = {}, trees = 0, rocks = 0, roads = #segs}
  -- The ground, and the roads' track: within 1.6 of a road, dirt (worn), its edge broken by the noise.
  local kinds = {}
  local ground, at = grounds(tile_at, seed, point)
  -- (Each road's box widened by 3: a tile farther than that from it is past any worn band, 1.2 and a noise under 1.)
  local worn = {}
  if not spots.grid then
    for _, g in ipairs(segs) do
      worn[#worn + 1] = {g[1], g[2], math.min(g[1].x, g[2].x) - 3, math.max(g[1].x, g[2].x) + 3, math.min(g[1].y, g[2].y) - 3, math.max(g[1].y, g[2].y) + 3}
    end
  end
  for x = -half, half - 1, 64 do
    local tiles = {}
    for dx = 0, 63 do
      local cx = x + dx + 0.5
      if cx < half then
        for y = -half, half - 1 do
          local cy = y + 0.5
          if at(x + dx, y) == "grass-1" then
            local kx, ky = canon(cx, cy)
            -- (Not under the road kit's roads: its pieces carry their own edges, and the worn band round them blurred
            -- them, the author.)
            local name, rn
            for _, g in ipairs(worn) do
              if cx > g[3] and cx < g[4] and cy > g[5] and cy < g[6] then
                rn = rn or noise(kx, ky, 6, seed + 13)
                if dist_seg(cx, cy, g[1], g[2]) < 1.2 + rn then name = "dirt-3"; break end
              end
            end
            -- A cliff's shadow: the low ground under a rim with the high side north, two to three tiles, broken by the
            -- noise. (By the tile's own place, not its image: the sun is in the same quarter on both halves.) (The
            -- noise read only where the 3 to 4 tiles north cross from one height point to the next.)
            if not name and relief.height_at(cx, cy) == 0 then
              local up = relief.height_along(cx, cy - 4.01, cy - 2.99)
              if up == nil then up = relief.height_at(cx, cy - 3 - noise(cx, cy, 5, seed + 17)) end
              if up == 1 then name = "dirt-7" end
            end
            name = name or ground(x + dx, y)
            kinds[name] = true
            tiles[#tiles + 1] = {name = name, position = {x + dx, y}}
          end
        end
      end
    end
    if #tiles > 0 then s.set_tiles(tiles, true, false) end
  end
  lap("ground")
  for k in pairs(kinds) do out.tiles[#out.tiles + 1] = k end
  table.sort(out.tiles)
  -- What must stay clear: each spot (bases 34, derricks and the ore 12), every entity of a side (8), roads (7).
  local keep = {}
  local function hold(p, r) keep[#keep + 1] = {x = p.x, y = p.y, r = r} end
  hold(pt(spots.player), 34); hold(pt(spots.ai), 34)
  for _, d in ipairs(spots.derricks or {}) do hold(pt(d), 12) end
  for _, d in ipairs(spots.sites or {}) do hold(pt(d), 10) end
  if spots.ore then hold(pt(spots.ore), 14) end
  if spots.ore_player then hold(pt(spots.ore_player), 14) end
  for _, f in ipairs(spots.ores or {}) do hold(pt(f), f.size + 8) end
  for _, p in ipairs(passes) do hold(pt(p), 10) end
  local area = {{-half, -half}, {half, half}}
  local sides = {}
  for _, f in ipairs({"player", "foe", "wild"}) do if game.forces[f] then sides[#sides + 1] = f end end
  for _, e in pairs(s.find_entities_filtered{area = area, force = sides}) do hold(e.position, 8) end
  -- (The roads by squares of 16 tiles, each in every square its box widened by the corridor and a tile meets: a point
  -- within the corridor of a road is in its box so widened, and the forest map's 500 roads read for each of 15,000
  -- trees took 0.85 s, 2026-12-04.)
  local corridor = spots.corridor or 7
  local near = {}
  for _, g in ipairs(segs) do
    local x0, x1 = floor((math.min(g[1].x, g[2].x) - corridor - 1) / 16), floor((math.max(g[1].x, g[2].x) + corridor + 1) / 16)
    local y0, y1 = floor((math.min(g[1].y, g[2].y) - corridor - 1) / 16), floor((math.max(g[1].y, g[2].y) + corridor + 1) / 16)
    for bx = x0, x1 do
      for by = y0, y1 do
        local k = bx * 65536 + by
        local l = near[k]
        if not l then l = {}; near[k] = l end
        l[#l + 1] = g
      end
    end
  end
  local function clear(x, y)
    -- (spots.city: a city's blocks and streets, which missions/city.lua dresses itself.)
    if spots.city and spots.city(x, y) then return false end
    for _, k in ipairs(keep) do if (x - k.x) ^ 2 + (y - k.y) ^ 2 < k.r * k.r then return false end end
    for _, g in ipairs(near[floor(x / 16) * 65536 + floor(y / 16)] or {}) do if dist_seg(x, y, g[1], g[2]) < corridor then return false end end
    return true
  end
  local lush, dry, rocks = present(TREES_LUSH), present(TREES_DRY), present(ROCKS)
  -- Forests: where the forest field is high, a tree a cell of 2 by chance rising with it; rocks: a cluster a cell of 8
  -- by a small chance, more on dry ground.
  -- (Each placed with its image under the symmetry: the cells of the canonical half only.)
  -- (A tree OBSTACLE_GAP from any other: two trees a tile apart leave a gap the pathfinder sends men through and they cannot
  -- pass, and a man that stalls so stays stalled whatever he is told. Probed: three engineers sent at valley 22's
  -- derrick stood at -127,-64 between two trees 1.8 apart, an engine unit of no mod's as well; those trees cleared, all
  -- three went through; the relief off, all three stood. scenario stallprobe, 2026-12-01.)
  -- (Rocks as well, and a tree from a rock: valley 66's engineer stood all game between a huge rock and a big one; an
  -- engine unit set there moved not a tile in 40 s, scenario stallsite. Edge to edge, the rocks 3 to 4 tiles across.)
  local function spaced(name, q)
    local b = prototypes.entity[name].collision_box
    local g = OBSTACLE_GAP
    return s.count_entities_filtered{type = {"tree", "simple-entity"},
      area = {{q[1] + b.left_top.x - g, q[2] + b.left_top.y - g}, {q[1] + b.right_bottom.x + g, q[2] + b.right_bottom.y + g}}} == 0
  end
  local function put(name, px, py, kind)
    local done = false
    for _, q in ipairs(point and {{px, py}, {-px, -py}} or {{px, py}}) do
      if tile_at(q[1], q[2]) == "grass-1" and clear(q[1], q[2]) and spaced(name, q) and s.can_place_entity{name = name, position = q} then
        local e = s.create_entity{name = name, position = q}
        -- (A rock indestructible: the engine's unit pathfinder plans through what a unit could destroy, and our men,
        -- walking undistracted, never do; one stood against a destructible building for good on skirmish 12345, and
        -- walked round it once it was made indestructible, scenario stallsite. Not a tree: a vehicle crushes trees, the
        -- pathfinder knows it, and indestructible trees shut the Trucks mesa to tanks, scenario relief.)
        if e and kind == "rocks" then e.destructible = false end
        out[kind] = out[kind] + 1
      end
    end
  end
  for x = -half + 4, point and 0 or half - 4, 2 do
    for y = -half + 4, half - 4, 2 do
      local f = (point and snoise or noise)(x, y, 40, seed + 29)
      -- (Banded where a layout gives its lanes, the maps consult's: just outside a lane's corridor, 16 to 26 tiles off
      -- it, trees frame the lane; and at a cliff's foot. The field lifted there, so the bands still break.)
      if spots.bands then
        local d = math.huge
        for _, g in ipairs(spots.bands) do d = math.min(d, dist_seg(x, y, g[1], g[2])) end
        if d > 16 and d < 26 then f = f + 0.16 end
      end
      if spots.bands and (relief.walled(x + 3, y) or relief.walled(x - 3, y) or relief.walled(x, y + 3) or relief.walled(x, y - 3)) then f = f + 0.1 end
      -- (A layout's wooded heart, its middle between the lanes: the field lifted inside its ellipse.)
      if spots.heart then
        local hx, hy = x / spots.heart.rx, y / spots.heart.ry
        local q = hx * hx + hy * hy
        if q < 1 then f = f + 0.3 * (1 - q) end
      end
      -- (Forests on the field's top 20%, 0.64 and over, thicker toward their middles; a forest map's from its own.)
      local from = spots.forest or 0.64
      -- (And a lone tree here and there in the open, one a 900 square tiles or so on the field's middle: past the woods
      -- the ground was bare from one wood to the next, the map tour. Dry or lush by the ground.)
      if f > 0.42 and f <= from and hash(x, y, seed + 89) < 0.012 then
        local m = noise(x, y, 70, seed)
        local list = (m > 0.46 and #lush > 0) and lush or dry
        local name = list[1 + math.floor(hash(x, y, seed + 91) * #list) % #list]
        if name and not (point and x == 0 and y > 0) then put(name, x, y, "trees") end
      end
      if f > from then
        local h = hash(x, y, seed + 31)
        if h < math.min(0.7, (f - from) * 6) then
          local px, py = x + hash(x, y, seed + 37) * 1.6 - 0.8, y + hash(x, y, seed + 41) * 1.6 - 0.8
          local m = noise(px, py, 70, seed)
          local list = (m > 0.46 and #lush > 0) and lush or dry
          local name = list[1 + math.floor(hash(x, y, seed + 43) * #list) % #list]
          if name and not (point and x == 0 and y > 0) then put(name, px, py, "trees") end
        end
      end
    end
  end
  lap("trees")
  for x = -half + 8, point and 0 or half - 8, 8 do
    for y = -half + 8, half - 8, 8 do
      local m = noise(x, y, 70, seed)
      if #rocks > 0 and hash(x, y, seed + 53) < (m < 0.46 and 0.09 or 0.03) then
        local n = 1 + math.floor(hash(x, y, seed + 59) * 3)
        for i = 1, n do
          local px, py = x + (hash(x + i, y, seed + 61) - 0.5) * 6, y + (hash(x, y + i, seed + 67) - 0.5) * 6
          local name = rocks[1 + math.floor(hash(x + i, y + i, seed + 71) * #rocks) % #rocks]
          if not (point and x == 0 and y > 0) then put(name, px, py, "rocks") end
        end
      end
    end
  end
  lap("rocks")
  -- The engine's decoratives over the new ground (its autoplace, by tile), the chunks of the map.
  local chunks = {}
  for cx = math.floor(-half / 32), math.ceil(half / 32) - 1 do
    for cy = math.floor(-half / 32), math.ceil(half / 32) - 1 do chunks[#chunks + 1] = {cx, cy} end
  end
  if not (storage.off and storage.off.decor) then s.regenerate_decorative(nil, chunks) end
  lap("decoratives")
  total.stop()
  -- (A localised string carries at most 20 parameters: the laps nested in one.)
  log({"", "ert terrain: dressed in ", total, " (", {"", table.unpack(laps, 1, #laps - 1)}, ")"})
  storage.terrain = {roads = segs, cells = cells, half = grid_half or half, trees = out.trees, rocks = out.rocks, tiles = out.tiles}
  return out
end

return terrain
