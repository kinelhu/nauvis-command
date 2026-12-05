-- The ground's decals (the author, 2026-12-02: decals over the vanilla ground): oil stains, scorch and churned mud,
-- drawn by script on the decals layer, under the roads, where a map's things are: oil round the derricks and in the
-- yards that hold fuel; mud on the roads' verges, more by water; scorch round the wrecks. (No rubble decal: the wrecked
-- and destroyed buildings carry their own rendered rubble, and a decal beside them, procedural or rendered, read worse,
-- the author, 2026-12-02.) Seeded by a place's distance from the middle's two coordinates, the same at a point's image:
-- a point-symmetric map's decals are its image's.
--   storage.decals = {n = count, by = {[kind] = n}}
local shared = require("shared")

local decals = {}
local D = shared.DECALS

local M32 = 4294967296
local function hash(ix, iy, seed)
  local h = (math.floor(ix * 7) * 73856093 + math.floor(iy * 7) * 19349663 + seed * 83492791) % M32
  h = (h * 1103515245 + 12345) % M32
  return h / M32
end

-- One decal of a kind at (x, y): its variant and turn by the place.
function decals.put(s, kind, x, y, salt)
  local ax, ay = math.abs(x), math.abs(y)
  local v = math.floor(hash(ax, ay, 11 + salt) * D.variants) % D.variants
  local o = hash(ay, ax, 17 + salt)
  -- (Its image turned half round: a point-symmetric map's decals the same both sides.)
  if x < 0 or (x == 0 and y < 0) then o = o + 0.5 end
  rendering.draw_sprite{sprite = "ert-decal-" .. kind .. "-" .. v, surface = s, target = {x, y}, orientation = o % 1, render_layer = D.layer}
  storage.decals = storage.decals or {n = 0, by = {}}
  storage.decals.n = storage.decals.n + 1
  storage.decals.by[kind] = (storage.decals.by[kind] or 0) + 1
end

local function around(s, kind, p, n, r0, r1, salt)
  for k = 1, n do
    local a = hash(math.abs(p.x) + k, math.abs(p.y), salt) * 2 * math.pi
    local d = r0 + hash(math.abs(p.y), math.abs(p.x) + k, salt + 3) * (r1 - r0)
    -- (Its image's angle turned half round, so the pair stay each other's image.)
    if p.x < 0 or (p.x == 0 and p.y < 0) then a = a + math.pi end
    decals.put(s, kind, p.x + math.cos(a) * d, p.y + math.sin(a) * d, salt + k)
  end
end

-- Lay a map's decals after its dressing, its sites and its roads.
function decals.lay(s, half)
  storage.decals = {n = 0, by = {}}
  local area = {{-half, -half}, {half, half}}
  -- Oil round each derrick.
  for _, d in ipairs((storage.derricks and storage.derricks.list) or {}) do
    if d.pos then around(s, "oil", d.pos, 2, 3.5, 6, 101) end
  end
  -- In the oil town's yards and by its tanks and drums.
  for _, e in pairs(s.find_entities_filtered{area = area, force = "neutral"}) do
    local n = e.name
    if n:find("^ert%-town%-oil%-") and (n:find("tank") or n:find("drum") or n:find("pump") or n:find("gasstation")) then
      around(s, "oil", e.position, 1, 1.5, 3.5, 131)
    elseif n:find("^ert%-hulk%-") then
      around(s, "scorch", e.position, 1, 0, 1.5, 151)
    elseif n:find("crash%-site") or n:find("fulgoran") then
      around(s, "scorch", e.position, 2, 2, 5, 191)
    end
  end
  -- Mud on the roads' verges: a straight cell now and then, more where water is near.
  local T = storage.terrain
  if T and T.cells and T.half then
    local C = shared.ROADS.cell
    for _, c in ipairs(T.cells) do
      -- (Not a city's streets: their verges are its pavements, and the mud read as brown blots round every block, the
      -- city map's shots.)
      if c.kind == "orth" and (c.mask == 10 or c.mask == 5) and not c.city then
        local x, y = -T.half + (c.i + 0.5) * C, -T.half + (c.j + 0.5) * C
        local wet = s.count_tiles_filtered{position = {x, y}, radius = 10, name = {"water", "deepwater", "water-green", "deepwater-green", "water-shallow"}} > 0
        if hash(math.abs(x), math.abs(y), 211) < (wet and 0.4 or 0.14) then
          local side = hash(math.abs(y), math.abs(x), 213) < 0.5 and -1 or 1
          if x < 0 or (x == 0 and y < 0) then side = -side end
          local ox, oy = c.mask == 10 and 0 or side * 2.2, c.mask == 10 and side * 2.2 or 0
          decals.put(s, "mud", x + ox, y + oy, 221)
        end
      end
    end
  end
  log("ert decals: " .. storage.decals.n)
  return storage.decals
end

return decals
