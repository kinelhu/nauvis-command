-- The city (the generated map's kind "city"; the author, 2026-12-04): mapgen's plan laid on the surface. A built block
-- is a ring of pavement (Communal Comforts' paving slabs) round its lots, alleys between them: a lot holds a building
-- fronting its streets (the war-torn city set's in the core, mixed with the oil and mining sets' at the edge, each a
-- garrison as a town's are) or is filled as an empty lot is in a city (a car park, rubble, a works yard, weeds). Parks
-- each their own layout (a fountain's cross of paths, a pond, a grove, a pavilion); plazas (the old town's square, a
-- derrick's pad); the boulevard's median (grass, trees, lamps); a field's open lot. Its streets road kit cells
-- (terrain.lua routes the roads to them, roads.lay draws them), the pavement's tile under them. Point symmetric: a
-- block of the west half laid and its image turned round. Seeded by hash, never math.random.
--   storage.city = {buildings, placed, cells, trees, lots = {[fill] = n}}; its buildings in storage.town_buildings,
--   their boxes in storage.sites.boxes; storage.city_art its drawings (car parks, rubble)
local shared = require("shared")
local blockers = require("scripts.blockers")
local relief = require("scripts.missions.relief")

local city = {}

local M32 = 4294967296
local function hash(a, b, seed)
  local h = (math.floor(a) * 73856093 + math.floor(b) * 19349663 + seed * 83492791) % M32
  h = (h * 1103515245 + 12345) % M32
  h = (h * 1103515245 + 12345) % M32
  return h / M32
end

local function tile(name, fallback) return (prototypes.tile[name] and name) or fallback end
local TURN = {south = "north", north = "south", east = "west", west = "east"}
local FACE = {s = "south", n = "north", e = "east", w = "west"}

-- What a lot is built with: a building of a set, weighted. The core the city set's alone; the edge the city's mixed
-- with the oil and mining sets'.
local CORE = {{3, "city", "apartment"}, {2.4, "city", "shoprow"}, {1.6, "city", "factory"}, {1.2, "city", "parking"},
  {0.6, "city", "petrol"}}
local OLD = {{3, "city", "shoprow"}, {3, "city", "apartment"}, {0.6, "city", "factory"}}
local EDGE = {{1, "city", "shoprow"}, {1.2, "city", "petrol"}, {0.5, "city", "apartment"}, {1.2, "mining", "rowhouse"},
  {0.8, "mining", "machineshop"}, {0.5, "mining", "bathhouse"}, {0.4, "mining", "office"}, {1, "oil", "gasstation"},
  {0.7, "oil", "drumstore"}, {0.7, "oil", "trailers"}, {0.5, "oil", "control"}, {0.4, "oil", "tankoffice"}}
-- An empty lot's fill, weighted: the core's and the edge's.
local FILL_CORE = {{0.35, "carpark"}, {0.35, "rubble"}, {0.15, "works"}, {0.15, "weeds"}}
local FILL_EDGE = {{0.15, "carpark"}, {0.3, "rubble"}, {0.2, "works"}, {0.35, "weeds"}}

local function usable(t)
  local T = shared.TOWN_SETS[t[2]]
  return T and not T.legacy and T.buildings[t[3]] ~= nil
end
local function choose(list, r)
  local ok, total = {}, 0
  for _, t in ipairs(list) do if usable(t) then ok[#ok + 1] = t; total = total + t[1] end end
  local x = r * total
  for _, t in ipairs(ok) do x = x - t[1]; if x <= 0 then return t end end
  return ok[#ok]
end
local function pick(list, r)
  local total = 0
  for _, t in ipairs(list) do total = total + t[1] end
  local x = r * total
  for _, t in ipairs(list) do x = x - t[1]; if x <= 0 then return t[2] end end
  return list[#list][2]
end

-- A small piece (a bench, a tree, a crate) only with nothing within GAP tiles of its box: a gap of a tile or two by a
-- wall is one the pathfinder sends men through and they cannot pass (town.lua's rule; scenario siteexit).
local GAP = 2.2
local IGNORE = {resource = true, corpse = true, character = true, ["item-entity"] = true}
local function spaced(s, name, x, y)
  local b = prototypes.entity[name].collision_box
  for _, e in pairs(s.find_entities_filtered{area = {{x + b.left_top.x - GAP, y + b.left_top.y - GAP}, {x + b.right_bottom.x + GAP, y + b.right_bottom.y + GAP}}}) do
    -- (Nor what collides with nothing: a player's camera, ert-eye, at the map's middle refused the square's fountain.)
    if not IGNORE[e.type] and next(e.prototype.collision_mask.layers) ~= nil then return false end
  end
  return true
end

-- Lay the plan. keep: points ({x, y, r}) nothing stands on. Returns what it placed and its buildings.
function city.lay(s, plan, seed, keep)
  local C = shared.CITY
  local PAVE = tile("cc-paving-slabs", "concrete")
  local PLAZA = tile("cc-hex-pavers", "refined-concrete")
  local LOT = "concrete"
  storage.sites = storage.sites or {placed = 0, kinds = {}}
  storage.sites.boxes = storage.sites.boxes or {}
  storage.town_buildings = storage.town_buildings or {}
  for _, o in ipairs(storage.city_art or {}) do if o.valid then o.destroy() end end
  storage.city_art = {}
  local placed, buildings, trees = 0, 0, 0
  local fills, spots, parks = {}, {}, {}
  local T0 = storage.terrain
  local half, CELL = T0 and T0.half or 226, shared.ROADS.cell
  -- Every road cell's tiles: nothing stands on one.
  local road = {}
  for _, c in ipairs(T0 and T0.cells or plan.cells) do
    local x0, y0 = -half + c.i * CELL, -half + c.j * CELL
    for dx = 0, CELL - 1 do for dy = 0, CELL - 1 do road[(x0 + dx) .. "," .. (y0 + dy)] = true end end
  end
  local function kept(x, y)
    for _, k in ipairs(keep or {}) do if (x - k.x) ^ 2 + (y - k.y) ^ 2 < k.r * k.r then return true end end
    return false
  end
  -- The tiles, each with its image (a later one over an earlier: a lot's fill over its block's ground).
  local tiles, seen = {}, {}
  local function put_tile(x, y, name)
    for _, q in ipairs({{x, y}, {-x - 1, -y - 1}}) do
      local k = q[1] .. "," .. q[2]
      if not relief.walled(q[1] + 0.5, q[2] + 0.5) then
        if seen[k] then tiles[seen[k]].name = name
        else tiles[#tiles + 1] = {name = name, position = q}; seen[k] = #tiles end
      end
    end
  end
  -- The streets' ground: the pavement's under the kit's street (a cell is 4 tiles, the street and its kerb some 3.5).
  for _, c in ipairs(plan.cells) do
    local x0, y0 = -half + c.i * CELL, -half + c.j * CELL
    for dx = 0, CELL - 1 do for dy = 0, CELL - 1 do put_tile(x0 + dx, y0 + dy, PAVE) end end
  end
  -- An entity at a point and at its image (a facing turned round); both or neither.
  local function place(name, x, y, opts)
    opts = opts or {}
    local spots = {{name, x, y}, {opts.image or name, -x, -y}}
    for _, q in ipairs(spots) do
      if not prototypes.entity[q[1]] or kept(q[2], q[3]) then return false end
    end
    if opts.building then
      for _, q in ipairs(spots) do
        local b = prototypes.entity[q[1]].collision_box
        for _, e in pairs(s.find_entities_filtered{area = {{q[2] + b.left_top.x - 0.5, q[3] + b.left_top.y - 0.5}, {q[2] + b.right_bottom.x + 0.5, q[3] + b.right_bottom.y + 0.5}}, type = {"tree", "simple-entity"}}) do
          if e.valid and not e.name:find("^ert%-") then e.destroy() end
        end
      end
    end
    for _, q in ipairs(spots) do
      if not s.can_place_entity{name = q[1], position = {q[2], q[3]}, force = "neutral"} then return false end
      if not opts.building and not spaced(s, q[1], q[2], q[3]) then return false end
    end
    for k, q in ipairs(spots) do
      -- (The middle's own image is itself: laid once.)
      if k == 1 or not (math.abs(q[2] - x) < 0.01 and math.abs(q[3] - y) < 0.01) then
        local e = s.create_entity{name = q[1], position = {q[2], q[3]}, force = "neutral"}
        if e then
          e.minable_flag = false
          placed = placed + 1
          if opts.building then
            e.destructible = true
            blockers.add(e)
            storage.town_buildings[e.unit_number] = e
            buildings = buildings + 1
          elseif e.type == "tree" then
            trees = trees + 1
          else
            -- (Indestructible: the pathfinder plans through what a unit could destroy, terrain.lua's rocks.)
            e.destructible = false
          end
          if e.type ~= "tree" then
            local bb = e.bounding_box
            storage.sites.boxes[#storage.sites.boxes + 1] = {bb.left_top.x, bb.left_top.y, bb.right_bottom.x, bb.right_bottom.y}
          end
        end
      end
    end
    return true
  end
  local function building(set, key, d, x, y)
    local f = FACE[d]
    return place(shared.town_entity(set, key, f), x, y, {building = true, image = shared.town_entity(set, key, TURN[f])})
  end
  -- A drawing (a car park, a heap of rubble) at a point and its image: flat art, walked over.
  local function draw(sprite, x, y, layer)
    if not helpers.is_valid_sprite_path(sprite) then return end
    for _, q in ipairs({{x, y}, {-x, -y}}) do
      storage.city_art[#storage.city_art + 1] = rendering.draw_sprite{sprite = sprite, surface = s, target = q, render_layer = layer}
    end
  end
  local decos = {}
  local function deco(name, x, y)
    if not prototypes.decorative[name] then return end
    decos[#decos + 1] = {name = name, position = {x, y}, amount = 1}
    decos[#decos + 1] = {name = name, position = {-x, -y}, amount = 1}
  end
  local lush = {}
  for _, n in ipairs({"tree-01", "tree-02", "tree-03", "tree-04", "tree-05", "tree-02-red"}) do if prototypes.entity[n] then lush[#lush + 1] = n end end
  -- Trees on a lattice (pitch 3.4, jittered) over a region where inside(x, y): spaced, so a gap between two is a way
  -- through. (Thrown at random, two in five came; the spacing refused the rest.)
  local function plant(x0, y0, x1, y1, inside, salt, chance)
    for x = x0 + 1.7, x1 - 1.2, 3.4 do for y = y0 + 1.7, y1 - 1.2, 3.4 do
      local px, py = x + (hash(x * 3, y * 5, seed + salt) - 0.5) * 0.9, y + (hash(y * 7, x * 3, seed + salt + 1) - 0.5) * 0.9
      if inside(px, py) and hash(px * 11, py * 13, seed + salt + 2) < (chance or 1) and #lush > 0 then
        place(lush[1 + math.floor(hash(px, py, seed + salt + 3) * #lush) % #lush], px, py)
      end
    end end
  end
  local props = {}
  for _, n in ipairs({"ert-town-colony-crates-south", "ert-town-oil-drums-south", "ert-town-mining-timber-south",
      "ert-town-mining-orecart-south", "ert-town-barrels"}) do if prototypes.entity[n] then props[#props + 1] = n end end
  local ruins = {}
  for _, n in ipairs({"apartment-south", "apartment-east", "church-south", "factory-south", "parking-south", "petrol-south",
      "petrol-east", "shoprow-south", "shoprow-east"}) do
    if helpers.is_valid_sprite_path("ert-ruin-lot-city-" .. n) then ruins[#ruins + 1] = "ert-ruin-lot-city-" .. n end
  end
  -- An empty lot (x0, y0 its corner, L its side) filled: its ground, its art, its pieces.
  -- (Its ground in the first pass, with the blocks'; its pieces in the second, after the buildings, so its spacing
  -- sees them.)
  local function fill(kind, x0, y0, L, salt, pieces)
    local cx, cy = x0 + L / 2, y0 + L / 2
    local function h(k) return hash(cx * 7 + k, cy * 3 + k, seed + salt) end
    if not pieces then
    fills[kind] = (fills[kind] or 0) + 1
    spots[kind] = spots[kind] or {x = cx, y = cy}
    for x = x0, x0 + L - 1 do for y = y0, y0 + L - 1 do
      local name
      if kind == "carpark" then name = PAVE
      elseif kind == "weeds" or kind == "garden" then
        -- (Green, a bare patch here and there: grass-3 and -4 with dirt read as one more orange square, the shots.)
        local n = hash(math.floor(x / 2), math.floor(y / 2), seed + 71)
        name = n < 0.45 and "grass-1" or (n < 0.85 and "grass-2" or "dirt-6")
      elseif kind == "works" then name = hash(math.floor(x / 2), math.floor(y / 2), seed + 73) < 0.55 and LOT or "dirt-6"
      else name = hash(math.floor(x / 3), math.floor(y / 3), seed + 75) < 0.6 and "dirt-6" or "dirt-4" end
      if not road[x .. "," .. y] then put_tile(x, y, name) end
    end end
    return
    end
    if kind == "carpark" then
      draw("ert-road-carpark", cx, cy, shared.ROADS.layer)
      -- (A wreck or two in its bays.)
      for k = 1, 2 do
        if h(k) < 0.55 then
          local bx = x0 + (math.floor(h(10 + k) * 6) + 0.5) * L / 6
          place(h(20 + k) < 0.5 and "ert-town-city-burntcar-east" or "ert-town-city-rubble-south", bx, (k == 1) and (y0 + 1.3) or (y0 + L - 1.3))
        end
      end
    elseif kind == "rubble" then
      -- (A building's destroyed render drawn on the lot, walked over as rubble is; vanilla's stones and weeds round it.)
      if #ruins > 0 then draw(ruins[1 + math.floor(h(1) * #ruins) % #ruins], cx, cy, "lower-object") end
      for k = 1, 10 do
        deco(({"small-rock", "tiny-rock", "brown-hairy-grass", "brown-asterisk", "garballo-mini-dry"})[1 + k % 5],
          x0 + h(30 + k) * L, y0 + h(40 + k) * L)
      end
    elseif kind == "works" then
      -- A works yard: its stores stacked about it.
      for k = 1, 4 do
        if #props > 0 then
          place(props[1 + math.floor(h(50 + k) * #props) % #props], x0 + 1.5 + h(60 + k) * (L - 3), y0 + 1.5 + h(70 + k) * (L - 3))
        end
      end
      for k = 1, 4 do deco(({"tiny-rock", "brown-fluff-dry"})[1 + k % 2], x0 + h(80 + k) * L, y0 + h(90 + k) * L) end
    elseif kind == "garden" then
      -- A block's inner court: a lawn, a tree, a bench.
      if #lush > 0 then place(lush[1 + math.floor(h(5) * #lush) % #lush], cx - 1.5, cy - 1.5) end
      place("cc-bench", cx + 1.5, cy + 2)
      for k = 1, 8 do deco(({"green-hairy-grass", "green-small-grass", "green-asterisk-mini"})[1 + k % 3], x0 + h(30 + k) * L, y0 + h(40 + k) * L) end
    else
      for k = 1, 14 do
        deco(({"green-hairy-grass", "green-carpet-grass", "green-small-grass", "brown-hairy-grass", "green-asterisk-mini"})[1 + k % 5],
          x0 + h(30 + k) * L, y0 + h(40 + k) * L)
      end
      if h(5) < 0.5 and #lush > 0 then place(lush[1 + math.floor(h(6) * #lush) % #lush], cx + (h(7) - 0.5) * 3, cy + (h(8) - 0.5) * 3) end
    end
  end
  -- A block's lots: along each axis n of them, the pavement's ring, an alley between.
  local function lot_edges(n, a0)
    local alley = n == 3 and C.alley_wide or C.alley
    local out = {}
    for k = 1, n do out[k] = a0 + C.pave + (k - 1) * (C.lot + alley) end
    return out
  end
  -- The church: the old town's, in the lot of the block east of its north square nearest the square.
  local church_block
  for _, b in ipairs(plan.blocks) do
    if b.canon and b.old and b.kind == "build" and b.x > 0 and b.y < 0 and (not church_block or b.x < church_block.x) then church_block = b end
  end
  for _, b in ipairs(plan.blocks) do
    if b.kind and b.canon then
      local bx, by = b.x, b.y
      local h = function(k) return hash(b.i * 131 + k, b.j * 71 + k * 3, seed) end
      local side = plan.side(b)
      local W, Hh = b.x1 - b.x0, b.y1 - b.y0
      -- The ground first, all of it: the pavement's ring, then the kind's.
      for x = b.x0, b.x1 - 1 do for y = b.y0, b.y1 - 1 do
        if not road[x .. "," .. y] then
          local ring = x < b.x0 + C.pave or x >= b.x1 - C.pave or y < b.y0 + C.pave or y >= b.y1 - C.pave
          local name
          if b.kind == "median" then name = (hash(x, y, seed + 3) < 0.5) and "grass-1" or "grass-2"
          elseif ring then name = PAVE
          elseif b.kind == "plaza" then name = (b.keep and math.abs(x + 0.5 - bx) < 4 and math.abs(y + 0.5 - by) < 4) and LOT or PLAZA
          elseif b.kind == "park" then name = (hash(x, y, seed + 3) < 0.5) and "grass-1" or "grass-2"
          elseif b.kind == "field" then name = "dirt-4"
          else name = LOT end
          put_tile(x, y, name)
        end
      end end
      s.destroy_decoratives{area = {{b.x0, b.y0}, {b.x1, b.y1}}}
      s.destroy_decoratives{area = {{-b.x1, -b.y1}, {-b.x0, -b.y0}}}
      b.side, b.hf = side, h
      -- Its lots: each a building, a fill, or (a block's inner lot, three a side both ways) a court.
      if (b.kind == "build" or b.kind == "yard") and b.nx > 0 and b.ny > 0 then
        local xs, ys = lot_edges(b.nx, b.x0), lot_edges(b.ny, b.y0)
        b.lots = {}
        for kx = 1, b.nx do for ky = 1, b.ny do
          local lx, ly = xs[kx], ys[ky]
          local edges = {}
          if ky == 1 then edges[#edges + 1] = "n" end
          if ky == b.ny then edges[#edges + 1] = "s" end
          if kx == 1 then edges[#edges + 1] = "w" end
          if kx == b.nx then edges[#edges + 1] = "e" end
          local q = kx * 7 + ky
          local want = (b.zone == "core" or b.old) and C.core_lot or C.edge_lot
          local is_church = b == church_block and kx == 1 and ky == b.ny
          local lot = {x0 = lx, y0 = ly, edges = edges}
          if b.kind == "build" and #edges > 0 and (h(q) < want or is_church) then
            local t = is_church and {1, "city", "church"} or choose(b.old and OLD or (b.zone == "core" and CORE or EDGE), h(10 + q))
            local set, key = t[2], t[3]
            local T = shared.TOWN_SETS[set]
            if T and T.buildings[key] then
              if T.buildings[key .. "_damaged"] and h(20 + q) < 0.33 then key = key .. "_damaged" end
              -- Its door toward a street of its outer sides (or an outer side with none, the rim's), and it fronts them.
              local ds = {}
              for _, d in ipairs(edges) do if side[d] then ds[#ds + 1] = d end end
              if #ds == 0 then ds = edges end
              local d = ds[1 + math.floor(h(30 + q) * #ds) % #ds]
              if is_church then d = side.w and "w" or d end
              local w, hh = shared.town_size(T.buildings[key], FACE[d])
              local x, y = lx + C.lot / 2, ly + C.lot / 2
              for _, e in ipairs(edges) do
                if e == "n" then y = ly + hh / 2 elseif e == "s" then y = ly + C.lot - hh / 2
                elseif e == "w" then x = lx + w / 2 else x = lx + C.lot - w / 2 end
              end
              lot.b = {set = set, key = key, d = d, x = x, y = y, w = w, h = hh}
            end
          end
          if not lot.b then
            lot.fill = #edges == 0 and "garden"
              or pick((b.zone == "core" or b.old) and FILL_CORE or FILL_EDGE, h(50 + q))
          end
          b.lots[#b.lots + 1] = lot
        end end
        -- The alleys and the lots' own ground behind their buildings: concrete (laid above as the block's).
        for _, lot in ipairs(b.lots) do
          if lot.fill then fill(lot.fill, lot.x0, lot.y0, C.lot, b.i * 17 + b.j) end
        end
      end
    end
  end
  s.set_tiles(tiles, true, false)
  -- What stands, now its ground is down.
  local function free_box(x0, y0, x1, y1)
    for x = math.floor(x0), math.ceil(x1) - 1 do for y = math.floor(y0), math.ceil(y1) - 1 do
      if road[x .. "," .. y] or road[(-x - 1) .. "," .. (-y - 1)] then return false end
    end end
    return true
  end
  for _, b in ipairs(plan.blocks) do
    if b.kind and b.canon and b.hf then
      local bx, by, h = b.x, b.y, b.hf
      local ix0, iy0, ix1, iy1 = b.x0 + C.pave, b.y0 + C.pave, b.x1 - C.pave, b.y1 - C.pave
      if b.lots then
        for _, lot in ipairs(b.lots) do
          local q = lot.b
          if q and free_box(q.x - q.w / 2, q.y - q.h / 2, q.x + q.w / 2, q.y + q.h / 2) then building(q.set, q.key, q.d, q.x, q.y) end
        end
      elseif b.kind == "median" then
        -- The boulevard's median: a tree and a lamp by turns down its middle, off the crossings.
        local lamp = prototypes.entity["ert-prop-lamp"] and "ert-prop-lamp" or nil
        local k = 0
        for x = b.x0 + 2.5, b.x1 - 2.5, 4 do
          k = k + 1
          if not road[math.floor(x) .. "," .. 0] then
            if k % 2 == 1 and #lush > 0 then place(lush[1 + math.floor(h(k) * #lush) % #lush], x, 0)
            elseif lamp then place(lamp, x, 0) end
          end
        end
      elseif b.kind == "park" then
        local kind = b.park or "fountain"
        parks[#parks + 1] = {x = bx, y = by, kind = kind}
        if kind == "fountain" then
          -- A cross of paths, a fountain where they meet, benches, trees in its four lawns.
          local pt = {}
          for x = ix0, ix1 - 1 do for y = iy0, iy1 - 1 do
            if math.abs(x + 0.5 - bx) < 1 or math.abs(y + 0.5 - by) < 1 then pt[#pt + 1] = {name = PAVE, position = {x, y}}; pt[#pt + 1] = {name = PAVE, position = {-x - 1, -y - 1}} end
          end end
          s.set_tiles(pt, true, false)
          place("cc-bowl-fountain", bx, by)
          place("cc-bench", bx - 4.5, by - 6)
          place("cc-bench", bx + 4.5, by + 6)
          plant(ix0, iy0, ix1, iy1, function(x, y) return math.abs(x - bx) > 2 and math.abs(y - by) > 2 and (math.abs(x - bx) > 4.5 or math.abs(y - by) > 4.5) end, 101)
        elseif kind == "pond" then
          -- A pond in its middle, a path of slabs round it, benches on the path, trees beyond.
          local rx, ry = (ix1 - ix0) * 0.27, (iy1 - iy0) * 0.27
          local pt = {}
          for x = ix0, ix1 - 1 do for y = iy0, iy1 - 1 do
            local u, v = (x + 0.5 - bx) / rx, (y + 0.5 - by) / ry
            local r = u * u + v * v + (hash(x, y, seed + 91) - 0.5) * 0.12
            -- (Its path a ring of straight sides round it: one round the pond's ellipse was stepped tile by tile, the shots.)
            local px_, py_ = math.abs(x + 0.5 - bx) - rx * 1.45, math.abs(y + 0.5 - by) - ry * 1.45
            local onpath = math.max(px_, py_) > -1 and math.max(px_, py_) <= 1
            local name = r < 0.55 and "deepwater" or (r < 1 and "water") or (onpath and PAVE) or nil
            if name then pt[#pt + 1] = {name = name, position = {x, y}}; pt[#pt + 1] = {name = name, position = {-x - 1, -y - 1}} end
          end end
          s.set_tiles(pt, true, false)
          place("cc-bench", bx, by - ry * 1.45)
          place("cc-bench", bx, by + ry * 1.45)
          plant(ix0, iy0, ix1, iy1, function(x, y)
            return math.max(math.abs(x - bx) - rx * 1.45, math.abs(y - by) - ry * 1.45) > 2.2
              or (math.max(math.abs(x - bx) - rx * 1.45, math.abs(y - by) - ry * 1.45) < -2.2 and ((x - bx) / rx) ^ 2 + ((y - by) / ry) ^ 2 > 1.5)
          end, 103)
        elseif kind == "grove" then
          -- A grove: trees close over all of it but a path along its middle and a clearing with benches.
          local pt = {}
          for x = ix0, ix1 - 1 do for y = iy0, iy1 - 1 do
            if math.abs(y + 0.5 - by) < 1 then pt[#pt + 1] = {name = "dirt-4", position = {x, y}}; pt[#pt + 1] = {name = "dirt-4", position = {-x - 1, -y - 1}} end
          end end
          s.set_tiles(pt, true, false)
          place("cc-bench", bx - 2, by - 2.2)
          place("cc-bench", bx + 2, by + 2.2)
          plant(ix0, iy0, ix1, iy1, function(x, y) return math.abs(y - by) > 2 and (math.abs(x - bx) > 4 or math.abs(y - by) > 4) end, 105)
          for k = 1, 16 do deco(({"green-bush-mini", "green-hairy-grass", "green-pita-mini", "green-croton"})[1 + k % 4], ix0 + h(200 + k) * (ix1 - ix0), iy0 + h(220 + k) * (iy1 - iy0)) end
        else
          -- A pavilion on a paved square, flower beds at its corners, trees round.
          local pt = {}
          for x = math.floor(bx - 5), math.floor(bx + 4) do for y = math.floor(by - 5), math.floor(by + 4) do
            pt[#pt + 1] = {name = PLAZA, position = {x, y}}; pt[#pt + 1] = {name = PLAZA, position = {-x - 1, -y - 1}}
          end end
          s.set_tiles(pt, true, false)
          place("cc-pavilion", bx, by)
          for _, c in ipairs({{-1, -1}, {1, -1}, {-1, 1}, {1, 1}}) do place("cc-raised-flowerbed", bx + c[1] * 5.5, by + c[2] * 5.5) end
          plant(ix0, iy0, ix1, iy1, function(x, y) return math.abs(x - bx) > 7 or math.abs(y - by) > 7 end, 107)
        end
      elseif b.kind == "plaza" then
        if not b.keep then
          -- The old town's square: a fountain, benches round it, columns at its corners.
          place("cc-bowl-fountain", bx, by)
          place("cc-bench", bx, by - 6)
          place("cc-bench", bx, by + 6)
        end
        for _, c in ipairs({{-1, -1}, {1, -1}, {-1, 1}, {1, 1}}) do
          place("cc-poster-column", (c[1] < 0 and ix0 + 0.5 or ix1 - 0.5), (c[2] < 0 and iy0 + 0.5 or iy1 - 0.5))
        end
        -- (Trees round a derrick's plaza, 6 off it: a bare square of pavers read as a car park, the shots.)
        if b.keep then plant(ix0, iy0, ix1, iy1, function(x, y) return math.max(math.abs(x - bx), math.abs(y - by)) > 5.5 end, 109, 0.85) end
      end
    end
  end
  -- The empty lots' pieces, last: their spacing sees every building.
  for _, b in ipairs(plan.blocks) do
    if b.kind and b.canon and b.lots then
      for _, lot in ipairs(b.lots) do if lot.fill then fill(lot.fill, lot.x0, lot.y0, C.lot, b.i * 17 + b.j, true) end end
    end
  end
  if #decos > 0 then s.create_decoratives{check_collision = false, decoratives = decos} end
  storage.sites.kinds.city = (storage.sites.kinds.city or 0) + placed
  storage.sites.placed = (storage.sites.placed or 0) + placed
  storage.city = {buildings = buildings, placed = placed, cells = #plan.cells, trees = trees, lots = fills, spots = spots, parks = parks,
    art = #storage.city_art}
  log("ert city: " .. buildings .. " buildings, " .. placed .. " pieces, " .. trees .. " trees, " .. #plan.cells .. " street cells")
  return placed, buildings
end

return city
