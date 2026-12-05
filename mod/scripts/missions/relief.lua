-- Relief (DESIGN.md, Probe cliffs; the maps consult's item 1): cliffs from a height grid. Heights on the points (4i, 4j)
-- (0 low, 1 high), from a mission's shapes; each 4 by 4 square (i, j) gets the piece its four corners give (high on a
-- run's left, the probe's finding), none where they agree. A ramp is a set of squares left out, the runs beside it
-- ended with end pieces. What it walls is kept: the squares with a piece, for the driver's clearance and the roads.
--   storage.relief = {walls = {[key] = true}, ramps = {{x, y, r}}, pieces = n, high = {[key] = true}}
local relief = {}

local CELL = 4

-- The orientation of a square from its corners (1 high): NW, NE, SW, SE.
local PIECE = {
  ["1100"] = "west-to-east", ["0011"] = "east-to-west", ["1010"] = "south-to-north", ["0101"] = "north-to-south",
  ["0001"] = "east-to-south", ["0010"] = "south-to-west", ["0100"] = "north-to-east", ["1000"] = "west-to-north",
  ["0111"] = "north-to-west", ["1011"] = "east-to-north", ["1110"] = "south-to-east", ["1101"] = "west-to-south",
}
relief.PIECE = PIECE
local STEP = {west = {-1, 0}, east = {1, 0}, north = {0, -1}, south = {0, 1}}
-- A piece's image through the map's middle (point symmetry): each side turned round.
local TURN = {west = "east", east = "west", north = "south", south = "north", none = "none"}
function relief.turned(o)
  local a, b = o:match("^(%a+)%-to%-(%a+)$")
  return TURN[a] .. "-to-" .. TURN[b]
end

local function key(i, j) return i .. "," .. j end
relief.key = key

-- The heights: high(x, y) a mission's shapes, on the points of the grid within half; diagonal saddles raised (a
-- square with two high corners across has no piece, the probe found).
local function heights(high, half)
  local n = math.floor(half / CELL)
  local H = {}
  for i = -n, n do for j = -n, n do if high(i * CELL, j * CELL) then H[key(i, j)] = true end end end
  local function h(i, j) return H[key(i, j)] and 1 or 0 end
  for _ = 1, 4 do
    local changed = false
    for i = -n, n - 1 do for j = -n, n - 1 do
      local a, b, c, d = h(i, j), h(i + 1, j), h(i, j + 1), h(i + 1, j + 1)
      if a == d and b == c and a ~= b then
        if a == 0 then H[key(i, j)] = true; H[key(i + 1, j + 1)] = true
        else H[key(i + 1, j)] = true; H[key(i, j + 1)] = true end
        changed = true
      end
    end end
    if not changed then break end
  end
  return H, n
end

-- The pieces: {i, j, orientation} for every square on a run, ramps' squares left out and their neighbours ended.
function relief.pieces(high, half, ramps)
  local H, n = heights(high, half)
  local function h(i, j) return H[key(i, j)] and "1" or "0" end
  local out, at = {}, {}
  local function in_ramp(i, j)
    local cx, cy = i * CELL + 2, j * CELL + 2
    for _, r in ipairs(ramps or {}) do if (cx - r.x) ^ 2 + (cy - r.y) ^ 2 <= r.r * r.r then return true end end
    return false
  end
  for i = -n, n - 1 do for j = -n, n - 1 do
    local o = PIECE[h(i, j) .. h(i + 1, j) .. h(i, j + 1) .. h(i + 1, j + 1)]
    if o then
      local p = {i = i, j = j, o = o, ramp = in_ramp(i, j)}
      at[key(i, j)] = p
      out[#out + 1] = p
    end
  end end
  -- The ends: a straight run whose neighbour along it is a ramp's square ends there.
  local kept = {}
  for _, p in ipairs(out) do
    if not p.ramp then
      local a, b = p.o:match("^(%a+)%-to%-(%a+)$")
      local function gone(side)
        local s = STEP[side]
        local q = at[key(p.i + s[1], p.j + s[2])]
        return q ~= nil and q.ramp
      end
      local straight = (a == "west" and b == "east") or (a == "east" and b == "west") or (a == "north" and b == "south") or (a == "south" and b == "north")
      local ga, gb = gone(a), gone(b)
      if straight and ga and gb then p = nil
      elseif straight and ga then p.o = "none-to-" .. b
      elseif straight and gb then p.o = a .. "-to-none" end
      if p then kept[#kept + 1] = p end
    end
  end
  return kept, H
end

-- Lay the relief on the surface: the mission's shapes, its ramps. Returns the pieces placed and the squares where none
-- would go (water, a building).
function relief.lay(s, high, half, ramps)
  for _, e in pairs(s.find_entities_filtered{type = "cliff", area = {{-half, -half}, {half, half}}}) do e.destroy() end
  local pieces, H = relief.pieces(high, half, ramps)
  local walls, placed, refused = {}, 0, 0
  for _, p in ipairs(pieces) do
    local e = s.create_entity{name = "cliff", position = {p.i * CELL + 2, p.j * CELL + 2}, cliff_orientation = p.o}
    if e then placed = placed + 1; walls[key(p.i, p.j)] = true else refused = refused + 1 end
  end
  local list = {}
  for _, r in ipairs(ramps or {}) do list[#list + 1] = {x = r.x, y = r.y, r = r.r} end
  storage.relief = {walls = walls, ramps = list, pieces = placed, refused = refused, high = H}
  return placed, refused
end

-- (Its two sets read by number, not by the "i,j" string: the dressing reads them a few million times, and a string
-- built a read cost more than the rest of the read, 2026-12-04. Remembered for the storage.relief they came from, which
-- relief.lay alone writes, each time a new table; never saved.)
local floor = math.floor
local seen, walls_n, high_n
local function sets(r)
  if r ~= seen then
    seen, walls_n, high_n = r, {}, {}
    for k in pairs(r.walls or {}) do
      local i, j = k:match("^(%-?%d+),(%-?%d+)$")
      if i then walls_n[tonumber(i) * 1048576 + tonumber(j)] = true end
    end
    for k in pairs(r.high or {}) do
      local i, j = k:match("^(%-?%d+),(%-?%d+)$")
      if i then high_n[tonumber(i) * 1048576 + tonumber(j)] = true end
    end
  end
end

-- Whether a tile is walled (its square has a piece): the driver's clearance and the road router read it.
-- (At x or y of -0 the string key was "-0", never laid: kept so.)
function relief.walled(x, y)
  local r = storage.relief
  if not r then return false end
  sets(r)
  local i, j = floor(x / CELL), floor(y / CELL)
  if (i == 0 and 1 / i < 0) or (j == 0 and 1 / j < 0) then return false end
  return walls_n[i * 1048576 + j] == true
end

-- The height at a point: 1 on high ground (the nearest grid point's).
function relief.height_at(x, y)
  local r = storage.relief
  if not r then return 0 end
  sets(r)
  local i, j = floor(x / CELL + 0.5), floor(y / CELL + 0.5)
  if (i == 0 and 1 / i < 0) or (j == 0 and 1 / j < 0) then return 0 end
  return high_n[i * 1048576 + j] and 1 or 0
end

-- The height along x from y0 to y1 (y0 <= y1) when one grid point's covers it all, else nil.
function relief.height_along(x, y0, y1)
  if floor(y0 / CELL + 0.5) ~= floor(y1 / CELL + 0.5) then return nil end
  return relief.height_at(x, y1)
end

-- Each walled square's tiles, for a caller filling a grid.
function relief.each_wall(f)
  local r = storage.relief
  if not r then return end
  for k in pairs(r.walls) do
    local i, j = k:match("^(%-?%d+),(%-?%d+)$")
    f(tonumber(i) * CELL, tonumber(j) * CELL, CELL)
  end
end

return relief
