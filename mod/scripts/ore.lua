-- Ore fields (the author, 2026-11-30): each map's fields, each a square of ore tiles of its kind's size and amount
-- (shared.ORE). A symmetric map gives the AI's half and its image is laid for the player: a home field by each base,
-- small, that runs out; a far field out by a lane; a rich pair in the lanes, contested. A refinery stands by any field
-- (base.can_place), so a side expands by building one there; a harvester mines the ore nearest it and unloads at the
-- refinery nearest it (trucks.lua), so it moves on by itself.
--   storage.ore_fields = {{n, kind, x, y (its middle), x0, y0 (its corner), size, placed}}
-- Where the fields are is the map's, known to every side as the derricks are; how much is left is read only by the
-- harvesters and by a side of the field by its own refinery (ore.left).
local shared = require("shared")

local ore = {}

-- A field given as {kind, x, y} (its corner), its size and amount from its kind unless given. (pair, flip: a
-- symmetric map's field and its image share a shape, the image's turned half round.)
local function full(f)
  local k = shared.ORE[f.kind]
  return {kind = f.kind, x = f.x, y = f.y, size = f.size or k.size, amount = f.amount or k.amount, pair = f.pair, flip = f.flip}
end

-- Its shape (the author, 2026-12-02): a field of size s holds s x s tiles' ore as before, laid as a blob in a box of B
-- = s + 2 round(s / 4) (its middle the square's), its rim wobbled by lobes and a noise, its ore richest at its core (a
-- resource's picture fills with its amount: the core dense, the rim sparse). The field's box (x0, y0, size) is the
-- blob's, for the harvesters, the refineries and ore.left.
local M32 = 4294967296
local function hash(a, b, seed)
  local h = (a * 73856093 + b * 19349663 + seed * 83492791) % M32
  h = (h * 1103515245 + 12345) % M32
  return h / M32
end
function ore.box_of(s) return s + 2 * math.floor(s / 4 + 0.5) end
-- Its tiles as {dx, dy, weight} in its box (0 to B - 1), the same for a seed whatever the field's place.
local function shape(s, seed)
  local B = ore.box_of(s)
  local c = (B - 1) / 2
  local R = B / 2 * 0.9
  local ph = {}
  for k = 1, 4 do ph[k] = hash(k, seed, 7) * 2 * math.pi end
  local out, total = {}, 0
  for dx = 0, B - 1 do for dy = 0, B - 1 do
    local u, v = dx - c, dy - c
    local a = math.atan2(v, u)
    local r = math.sqrt(u * u + v * v)
    local rr = R * (1 + 0.16 * math.sin(2 * a + ph[1]) + 0.11 * math.sin(3 * a + ph[2]) + 0.07 * math.sin(5 * a + ph[3]))
    rr = rr + (hash(dx, dy, seed + 11) - 0.5) * 0.9
    -- (Its rim thinned to scattered tiles, a third of it gone at its edge: a full blob read as a mat with a hard edge.)
    local edge = r / math.max(rr, 0.5)
    if r <= rr and (edge < 0.7 or hash(dx * 3 + 1, dy * 3 + 1, seed + 23) > (edge - 0.7) * 2.2) then
      local w = 0.25 + (1 - edge) ^ 1.5
      out[#out + 1] = {dx, dy, w}
      total = total + w
    end
  end end
  return out, total, B
end

-- The image of a field through the map's middle: its tiles [x, x + size) go to [-x - size, -x). (The old mirror's
-- + 1 put the Engineer's patch a tile off its image, the fields test.)
function ore.mirror(f)
  local g = full(f)
  g.x, g.y = -g.x - g.size, -g.y - g.size
  return g
end

-- A symmetric map's fields: the AI's half given, each with its image after it.
function ore.symmetric(list)
  local out = {}
  for i, f in ipairs(list) do
    local a = full(f); a.pair = i
    local b = ore.mirror(f); b.pair, b.flip = i, true
    out[#out + 1] = a; out[#out + 1] = b
  end
  return out
end

-- Each field laid, a tile a resource; one the ground refuses (water) is left out, and counted.
function ore.lay(surface, list)
  storage.ore_fields = {}
  for i, f0 in ipairs(list) do
    local f = full(f0)
    local tiles, total, B = shape(f.size, 1000 + (f.pair or i) * 37 + f.size)
    local x0, y0 = f.x - (B - f.size) / 2, f.y - (B - f.size) / 2
    local sum = f.size * f.size * f.amount
    local placed = 0
    for _, t in ipairs(tiles) do
      local dx, dy = t[1], t[2]
      if f.flip then dx, dy = B - 1 - dx, B - 1 - dy end
      local p = {x0 + dx + 0.5, y0 + dy + 0.5}
      -- (A rich field gems, each tile's stone by its place in the shape, so its image's match.)
      local name = shared.ORE_NAME
      -- (In clumps of 2 by 2, by a sine hash: the linear hash ran in diagonal bands, the shot.)
      if f.kind == "rich" then
        local cx, cy = math.floor(t[1] / 2), math.floor(t[2] / 2)
        local v = math.sin(cx * 12.9898 + cy * 78.233 + (f.pair or i) * 3.7) * 43758.5453
        v = v - math.floor(v)
        name = shared.GEMS[1 + math.floor(v * #shared.GEMS) % #shared.GEMS]
      end
      if surface.can_place_entity{name = name, position = p} then
        surface.create_entity{name = name, position = p, amount = math.max(1, math.floor(sum * t[3] / total + 0.5))}
        placed = placed + 1
      end
    end
    storage.ore_fields[i] = {n = i, kind = f.kind, x0 = x0, y0 = y0, size = B, x = x0 + B / 2, y = y0 + B / 2,
      placed = placed, want = #tiles}
  end
end

-- The ground under and round each field (after a map's dressing, which repaints its ground): a dark stony earth under
-- the ore, a ring of dirt round it broken by a noise, small rocks strewn on the ring; its image the same.
function ore.dress(surface)
  local tiles = {}
  local deco = {}
  local rocks = {}
  for _, n in ipairs({"small-rock", "tiny-rock", "small-sand-rock", "medium-sand-rock"}) do if prototypes.decorative[n] then rocks[#rocks + 1] = n end end
  for _, f in ipairs(storage.ore_fields or {}) do
    local has = {}
    for _, e in pairs(surface.find_entities_filtered{type = "resource", area = {{f.x0, f.y0}, {f.x0 + f.size, f.y0 + f.size}}}) do
      has[math.floor(e.position.x) .. "," .. math.floor(e.position.y)] = true
    end
    for x = math.floor(f.x0) - 4, math.floor(f.x0 + f.size) + 3 do for y = math.floor(f.y0) - 4, math.floor(f.y0 + f.size) + 3 do
      local t = surface.get_tile(x, y)
      if not (t.name:find("water") or t.name:find("concrete") or t.name:find("^cc%-")) then
        -- (The grass tufts off it: left on, they grew through the ore, the shot.)
        surface.destroy_decoratives{area = {{x, y}, {x + 1, y + 1}}}
        -- (Its distance to the ore, the noise by the absolute place: a field's image dressed as it is.)
        local d = 9
        for ox = -4, 4 do for oy = -4, 4 do if has[(x + ox) .. "," .. (y + oy)] then d = math.min(d, math.sqrt(ox * ox + oy * oy)) end end end
        local nz = hash(math.abs(x * 2 + 1), math.abs(y * 2 + 1), 91)
        local nz2 = hash(math.abs(math.floor(x / 3)) * 5 + 1, math.abs(math.floor(y / 3)) * 5 + 1, 93)
        if d < 1.5 then tiles[#tiles + 1] = {name = "dirt-6", position = {x, y}}
        elseif d < 2.5 + nz2 then tiles[#tiles + 1] = {name = "dirt-5", position = {x, y}}
        elseif d < 3.2 + nz2 * 1.5 then tiles[#tiles + 1] = {name = "dirt-4", position = {x, y}} end
        if d >= 1 and d <= 3.5 and #rocks > 0 and nz > 0.86 then
          deco[#deco + 1] = {name = rocks[1 + math.floor(nz * 97) % #rocks], position = {x + 0.5, y + 0.5}, amount = 1}
        end
      end
    end end
  end
  surface.set_tiles(tiles, true, false)
  if #deco > 0 then surface.create_decoratives{check_collision = false, decoratives = deco} end
  return #tiles
end

function ore.fields() return storage.ore_fields or {} end

-- A tile of ore laid by hand (a test's, the ore remote): into the field it touches, grown to cover it, or a field of
-- its own ("far"). (Tests laid their patches tile by tile; with no field the AI had nowhere for its refinery.)
function ore.note(x, y)
  storage.ore_fields = storage.ore_fields or {}
  local tx, ty = math.floor(x), math.floor(y)
  for _, f in ipairs(storage.ore_fields) do
    if tx >= f.x0 - 1 and tx <= f.x0 + f.size and ty >= f.y0 - 1 and ty <= f.y0 + f.size then
      local x0, y0 = math.min(f.x0, tx), math.min(f.y0, ty)
      local x1, y1 = math.max(f.x0 + f.size, tx + 1), math.max(f.y0 + f.size, ty + 1)
      f.x0, f.y0, f.size = x0, y0, math.max(x1 - x0, y1 - y0)
      f.x, f.y, f.placed = f.x0 + f.size / 2, f.y0 + f.size / 2, f.placed + 1
      return
    end
  end
  local n = #storage.ore_fields + 1
  storage.ore_fields[n] = {n = n, kind = "far", x0 = tx, y0 = ty, size = 1, x = tx + 0.5, y = ty + 0.5, placed = 1}
end

-- The field within `reach` tiles of a box (its gap to the field's square), or nil.
function ore.field_by(x0, y0, x1, y1, reach)
  for _, f in ipairs(ore.fields()) do
    local gx = math.max(0, f.x0 - x1, x0 - (f.x0 + f.size))
    local gy = math.max(0, f.y0 - y1, y0 - (f.y0 + f.size))
    if math.max(gx, gy) <= reach then return f end
  end
end

-- The ore left in a field (a side's reading of its own: its harvesters' and its refinery's).
function ore.left(f)
  local n = 0
  for _, e in pairs(game.surfaces.nauvis.find_entities_filtered{type = "resource", area = {{f.x0, f.y0}, {f.x0 + f.size, f.y0 + f.size}}}) do
    n = n + e.amount
  end
  return n
end

-- Where a refinery stands by a field: the spot round its square nearest `toward` that `can(pos)` takes, on rings from
-- the field's edge out to shared.ORE.reach (its footprint's half and 2 tiles clear for the harvesters to turn).
-- (Whether a footprint at q lies on any field's square: a ring's spot on a big field's diagonal fell inside its corner,
-- a refinery on the ore, scenario fields seed 777, 2026-12-05.)
local function on_field(fp, q)
  for _, g in ipairs(ore.fields()) do
    if q.x + fp[1] / 2 > g.x0 and q.x - fp[1] / 2 < g.x0 + g.size and q.y + fp[2] / 2 > g.y0 and q.y - fp[2] / 2 < g.y0 + g.size then return true end
  end
  return false
end
function ore.spot_by(f, name, toward, can)
  local fp = shared.FOOTPRINT[name] or {6, 6}
  local half = math.max(fp[1], fp[2]) / 2
  local best, bd
  for r = f.size / 2 + half + 2, f.size / 2 + half + shared.ORE.reach - 2, 2 do
    for k = 0, 23 do
      local a = k / 24 * 2 * math.pi
      local q = {x = math.floor(f.x + r * math.cos(a)) + 0.5, y = math.floor(f.y + r * math.sin(a)) + 0.5}
      local d = (q.x - toward.x) ^ 2 + (q.y - toward.y) ^ 2
      if (not bd or d < bd) and not on_field(fp, q) and can(q) then best, bd = q, d end
    end
    if best then return best end
  end
end

-- The fields with no refinery of `force` within `r` of their middle, nearest `from` first.
function ore.unserved(force, from, refineries, r)
  local out = {}
  for _, f in ipairs(ore.fields()) do
    local served = false
    for _, p in ipairs(refineries) do if (p.x - f.x) ^ 2 + (p.y - f.y) ^ 2 <= r * r then served = true end end
    -- (Not one it sees empty, a unit or building of its within 30 tiles: the Engineer built a smelter by its home field
    -- at 19:18, nine minutes after it ran dry, 8080.)
    if not served and ore.left(f) == 0 and game.surfaces.nauvis.count_entities_filtered{force = force, position = {f.x, f.y}, radius = 30} > 0 then
      served = true
    end
    if not served then out[#out + 1] = f end
  end
  table.sort(out, function(a, b) return (a.x - from.x) ^ 2 + (a.y - from.y) ^ 2 < (b.x - from.x) ^ 2 + (b.y - from.y) ^ 2 end)
  return out
end

-- Its centres, for a mission's spots (terrain keeps them clear; tests read them).
function ore.spots(list)
  local out = {}
  for _, f0 in ipairs(list) do
    local f = full(f0)
    out[#out + 1] = {x = f.x + f.size / 2, y = f.y + f.size / 2, kind = f.kind, size = f.size}
  end
  return out
end

return ore
