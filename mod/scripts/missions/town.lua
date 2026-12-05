-- A derelict town (Phase B, B5; the maps consult's item 5): Landing Party's Grubstake camp lots (missions/
-- lots_grubstake.lua, copied), laid on a grid of COLS by ROWS lots round a point. Its streets a tree grown over the grid
-- from the middle (Landing Party's rule: WFC on lots made ladders of parallel streets), each lot of the tree the variant
-- whose openings are its tree edges, the rest yards (variants with none). Streets are stone path, yards worn ground; its
-- buildings derelict props (prototypes/scenery.lua's ert-ruin-*), its junk the crash site's wrecks and vanilla's props,
-- all neutral, in the driver's clearance grid as the sites' are. Point symmetric: laid at a point and its image, turned
-- round. Seeded by hash, never math.random.
local shared = require("shared")
local LOTS = require("scripts.missions.lots_grubstake")
local relief = require("scripts.missions.relief")
local blockers = require("scripts.blockers")

local town = {}

local LOT = LOTS.size
local M32 = 4294967296
local function hash(a, b, seed)
  local h = (math.floor(a) * 73856093 + math.floor(b) * 19349663 + seed * 83492791) % M32
  h = (h * 1103515245 + 12345) % M32
  return h / M32
end

-- A lot letter's prop: its name and its footprint in tiles (the letter at its top-left).
-- (The lots' building letters, D F G R, give way to the town's own buildings, placed a lot at a time below; C and L
-- to its barrels and street lamp.)
local PROP = {
  K = {"storage-tank", 3}, V = {"ert-hulk-buggy", 2}, T = {"ert-hulk-cannon", 2}, M = {"crash-site-spaceship-wreck-medium-1", 3},
  W = {"crash-site-spaceship-wreck-small-1", 2}, X = {"crash-site-spaceship-wreck-small-3", 1}, C = {"ert-town-barrels", 1},
  O = {"big-rock", 2}, I = {"pipe", 1}, L = {"ert-town-lamp", 1}, P = {"small-electric-pole", 1}}
local TURN = {n = "s", s = "n", e = "w", w = "e"}

-- (A one-tile prop, a lamp, a pole, barrels, a pipe, a small wreck, only with nothing within GAP tiles of its square: a
-- small prop a tile or two from a wall leaves a gap the pathfinder sends men through and they cannot pass, as
-- terrain.lua's trees; scenario siteexit.)
local GAP = 2.2
local IGNORE = {resource = true, corpse = true, character = true, ["item-entity"] = true}
local function spaced(px, py)
  for _, e in pairs(game.surfaces.nauvis.find_entities_filtered{area = {{px - 0.5 - GAP, py - 0.5 - GAP}, {px + 0.5 + GAP, py + 0.5 + GAP}}}) do
    if not IGNORE[e.type] then return false end
  end
  return true
end

local function sorted(set)
  local o = {}
  for _, k in ipairs({"e", "n", "s", "w"}) do if set[k] then o[#o + 1] = k end end
  return table.concat(o)
end

-- The variants of an opening set (piers left out: they need water; weight 0 never).
local by_opens = {}
for _, v in ipairs(LOTS.variants) do
  if v.weight > 0 and not v.name:find("^pier") then
    by_opens[v.opens] = by_opens[v.opens] or {}
    table.insert(by_opens[v.opens], v)
  end
end
local function pick(opens, r)
  local list = by_opens[opens] or by_opens[""]
  local total = 0
  for _, v in ipairs(list) do total = total + v.weight end
  local x = r * total
  for _, v in ipairs(list) do x = x - v.weight; if x <= 0 then return v end end
  return list[#list]
end

-- The plan: for each lot (c, r) of the grid, its variant. The street tree grown from the middle lot, a lot joining it
-- by chance (STREET of the grid in all), ends and yards where it stops.
function town.plan(cols, rows, seed, street)
  local open = {}
  local function key(c, r) return c .. "," .. r end
  local cell = {}
  for c = 1, cols do for r = 1, rows do cell[key(c, r)] = {} end end
  local mid = {math.ceil(cols / 2), math.ceil(rows / 2)}
  local inside = {[key(mid[1], mid[2])] = true}
  local frontier = {mid}
  local n, want = 1, math.floor(cols * rows * (street or 0.6) + 0.5)
  local k = 0
  while #frontier > 0 and n < want do
    k = k + 1
    local i = 1 + math.floor(hash(k, n, seed) * #frontier) % #frontier
    local f = frontier[i]
    local dirs = {{1, 0, "e", "w"}, {-1, 0, "w", "e"}, {0, -1, "n", "s"}, {0, 1, "s", "n"}}
    local d = dirs[1 + math.floor(hash(k, f[1] * 7 + f[2], seed + 1) * 4) % 4]
    local c2, r2 = f[1] + d[1], f[2] + d[2]
    if c2 >= 1 and c2 <= cols and r2 >= 1 and r2 <= rows and not inside[key(c2, r2)] then
      inside[key(c2, r2)] = true
      cell[key(f[1], f[2])][d[3]] = true
      cell[key(c2, r2)][d[4]] = true
      frontier[#frontier + 1] = {c2, r2}
      n = n + 1
    elseif k > cols * rows * 20 then
      table.remove(frontier, i)
    end
  end
  local out = {}
  for c = 1, cols do for r = 1, rows do
    local o = sorted(cell[key(c, r)])
    out[key(c, r)] = pick(o, hash(c, r, seed + 2))
  end end
  return out
end

-- A lot's row turned round (point symmetry): its rows reversed, each row reversed; a letter's top-left moves to the
-- footprint's other corner, which the caller handles by the prop's size.
local function turned(rows)
  local o = {}
  for i = #rows, 1, -1 do o[#o + 1] = rows[i]:reverse() end
  return o
end

-- Lay the town on the surface round (cx, cy), and its image when point. keep: points (with r) left bare. Returns the
-- count of props placed and their boxes (for the clearance grid), and, with kit, its streets as road cells. kit =
-- {half}: the road kit's grid (scripts/roads.lua; the author, 2026-12-02, the town's streets as the kit's pieces):
-- where the lots' streets (2 tiles down each lot's middle) fall on the grid's cell middles (a lot is 3 cells), the
-- streets are no paving but road cells, a lot of the street tree a junction, corner, end or straight in its middle and
-- a straight to each side it opens by; their style the town set's (shared.TOWN_STREET). Off the grid, or point
-- symmetric, the paving as before.
function town.lay(s, cx, cy, cols, rows, seed, point, keep, only_set, kit)
  local plan = town.plan(cols, rows, seed)
  -- (The town's set by its seed, among the sets rendered; the others for a mix.)
  local set_list = {}
  for _, n in ipairs(shared.TOWN_SET_NAMES) do if shared.TOWN_SETS[n] then set_list[#set_list + 1] = n end end
  local town_set = set_list[1 + math.floor(hash(seed, 3, seed + 17) * #set_list) % #set_list]
  -- (A set asked for, a test's or a shot's: that set alone, no mix.)
  if only_set and shared.TOWN_SETS[only_set] then town_set, set_list = only_set, {only_set} end
  local placed, boxes = 0, {}
  local tiles = {}
  -- The streets as road cells, when the grid fits.
  local C = shared.ROADS.cell
  local road_cells
  if kit then
    local sx = cx - cols * LOT / 2 + LOT / 2
    local sy = cy - rows * LOT / 2 + LOT / 2
    if (sx + kit.half) % C == C / 2 and (sy + kit.half) % C == C / 2 and LOT % C == 0 and (LOT / C) % 2 == 1 then
      road_cells = {}
      local per = LOT / C
      local BIT = {n = 1, e = 2, s = 4, w = 8}
      local STEP = {n = {0, -1}, e = {1, 0}, s = {0, 1}, w = {-1, 0}}
      local style = shared.TOWN_STREET[town_set] or shared.ROADS.styles[1]
      for c = 1, cols do for r = 1, rows do
        local v = plan[c .. "," .. r]
        if v.opens ~= "" then
          local i = (sx + (c - 1) * LOT + kit.half) / C - 0.5
          local j = (sy + (r - 1) * LOT + kit.half) / C - 0.5
          local mask = 0
          for k = 1, #v.opens do mask = mask + BIT[v.opens:sub(k, k)] end
          road_cells[#road_cells + 1] = {i = i, j = j, kind = "orth", mask = mask, style = style}
          for k = 1, #v.opens do
            local d = v.opens:sub(k, k)
            local o = STEP[d]
            local m = (d == "n" or d == "s") and 5 or 10
            for q = 1, (per - 1) / 2 do road_cells[#road_cells + 1] = {i = i + o[1] * q, j = j + o[2] * q, kind = "orth", mask = m, style = style} end
          end
        end
      end end
      -- (Point symmetric: the image's streets, each cell through the middle, its sides turned round.)
      if point then
        local n = 2 * kit.half / C
        local TURNSIDE = {[1] = 4, [2] = 8, [4] = 1, [8] = 2}
        local k0 = #road_cells
        for q = 1, k0 do
          local c = road_cells[q]
          local m = 0
          for _, sd in ipairs({1, 2, 4, 8}) do if bit32.band(c.mask, sd) ~= 0 then m = m + TURNSIDE[sd] end end
          road_cells[#road_cells + 1] = {i = n - 1 - c.i, j = n - 1 - c.j, kind = "orth", mask = m, style = c.style}
        end
      end
    end
  end
  local function kept(x, y)
    for _, k in ipairs(keep or {}) do if (x - k.x) ^ 2 + (y - k.y) ^ 2 < k.r * k.r then return true end end
    return relief.walled(x, y)
  end
  -- (Its buildings off the whole of each road cell, not the lot's 2-tile street alone: a road is a cell wide, and the
  -- city sample's buildings stood on its streets, the shot.)
  local road_tile = {}
  -- (And the main roads' cells, kit.avoid: a town laid after them, its buildings stood on them.)
  local all_cells = {}
  for _, rc in ipairs(road_cells or {}) do all_cells[#all_cells + 1] = rc end
  for _, rc in ipairs(kit and kit.avoid or {}) do all_cells[#all_cells + 1] = rc end
  for _, rc in ipairs(all_cells) do
    local x0, y0 = -kit.half + rc.i * C, -kit.half + rc.j * C
    for dx = 0, C - 1 do for dy = 0, C - 1 do road_tile[(x0 + dx) .. "," .. (y0 + dy)] = true end end
  end
  for _, side in ipairs(point and {1, -1} or {1}) do
    local x0, y0 = cx - cols * LOT / 2, cy - rows * LOT / 2
    if side == -1 then x0, y0 = -cx - cols * LOT / 2, -cy - rows * LOT / 2 end
    for c = 1, cols do for r = 1, rows do
      -- (The image's lot at the mirrored grid place, its rows turned round.)
      local pc, pr = c, r
      if side == -1 then pc, pr = cols + 1 - c, rows + 1 - r end
      local v = plan[c .. "," .. r]
      local lrows = side == 1 and v.rows or turned(v.rows)
      local lx, ly = x0 + (pc - 1) * LOT, y0 + (pr - 1) * LOT
      -- The lot's building first: one (two crowded the streets, roofs over roofs), from the town's set (a lot in four
      -- from another set, a mix), on ground of the lot that is no street, in the facing whose door is on a street, or
      -- the lot's edge where none is (the author).
      local street = {}
      for j, row in ipairs(lrows) do for i = 1, #row do if row:sub(i, i) == ":" then street[i .. "," .. j] = true end end end
      local set = town_set
      if #set_list > 1 and hash(c * 13 + side, r * 29, seed + 9) < 0.25 then
        set = set_list[1 + math.floor(hash(c * 5, r * 7 + side, seed + 11) * #set_list) % #set_list]
      end
      local T = shared.TOWN_SETS[set]
      local names = {}
      for k, bb in pairs(T.buildings) do if not bb.damaged_of or hash(c, r * 3 + side, seed + 13) < 0.3 then names[#names + 1] = k end end
      table.sort(names)
      local facings = T.legacy and {"south"} or shared.FACINGS
      local nb = 0
      for t = 1, #names do
        if nb >= 1 then break end
        local key = names[1 + math.floor(hash(c * 31 + t, r * 17 + side, seed + 5) * #names) % #names]
        local b = T.buildings[key]
        local best, bs, bf
        for _, facing in ipairs(facings) do
          local w, h = shared.town_size(b, facing)
          local ename = shared.town_entity(set, key, facing)
          if prototypes.entity[ename] then
            for oy = 0, LOT - h do for ox = 0, LOT - w do
              local clear = true
              for j = oy + 1, oy + h do for i = ox + 1, ox + w do
                if street[i .. "," .. j] or road_tile[(lx + i - 1) .. "," .. (ly + j - 1)] then clear = false end
              end end
              if clear then
                local mx, my = lx + ox + w / 2, ly + oy + h / 2
                -- (The tile past the door's side, at its middle: a street there, or the lot's edge, is the door's.)
                local dx, dy
                if facing == "south" then dx, dy = ox + math.floor(w / 2) + 1, oy + h + 1
                elseif facing == "north" then dx, dy = ox + math.floor(w / 2) + 1, oy
                elseif facing == "east" then dx, dy = ox + w + 1, oy + math.floor(h / 2) + 1
                else dx, dy = ox, oy + math.floor(h / 2) + 1 end
                local sc = 0
                if street[dx .. "," .. dy] then sc = sc - 20
                elseif dx < 1 or dy < 1 or dx > LOT or dy > LOT then sc = sc - 8 end
                if facing == "south" then sc = sc - 1 end
                sc = sc + math.abs(ox + w / 2 - LOT / 2) * 0.1 + math.abs(oy + h / 2 - LOT / 2) * 0.05
                if not kept(mx, my) and (not bs or sc < bs) and s.can_place_entity{name = ename, position = {mx, my}, force = "neutral"} then
                  best, bs, bf = {mx, my}, sc, ename
                end
              end
            end end
          end
        end
        if best then
          local e = s.create_entity{name = bf, position = best, force = "neutral"}
          if e then
            e.minable_flag, e.destructible = false, true
            blockers.add(e)
            -- (Known to the AI's belief where it sees one: storage.town_buildings, belief.lua.)
            storage.town_buildings = storage.town_buildings or {}
            storage.town_buildings[e.unit_number] = e
            local bb = e.bounding_box
            boxes[#boxes + 1] = {bb.left_top.x, bb.left_top.y, bb.right_bottom.x, bb.right_bottom.y}
            placed, nb = placed + 1, nb + 1
          end
        end
      end
      for j, row in ipairs(lrows) do
        for i = 1, #row do
          local ch = row:sub(i, i)
          local x, y = lx + i - 1, ly + j - 1
          -- (Its ground everywhere but a cliff's square; its props off what is kept: a keep that took the paving too broke
          -- the streets round the derrick at its middle, the screenshot showed.)
          if not relief.walled(x + 0.5, y + 0.5) then
            if ch == ":" then if not road_cells then tiles[#tiles + 1] = {name = "stone-path", position = {x, y}} end
            elseif ch == "." or ch == "%" then tiles[#tiles + 1] = {name = "dirt-4", position = {x, y}} end
          end
          if not kept(x + 0.5, y + 0.5) and not road_tile[x .. "," .. y] then
            local pr_ = PROP[ch]
            if pr_ and prototypes.entity[pr_[1]] then
              local size = pr_[2]
              -- (Turned round, a footprint's letter is at its bottom-right: its middle size - 1 tiles up and left.)
              local px, py = x + size / 2, y + size / 2
              if side == -1 then px, py = x + 1 - size / 2, y + 1 - size / 2 end
              if s.can_place_entity{name = pr_[1], position = {px, py}, force = "neutral"} and (size > 1 or spaced(px, py)) then
                local e = s.create_entity{name = pr_[1], position = {px, py}, force = "neutral"}
                if e then
                  e.minable_flag = false
                  if e.type ~= "simple-entity" and e.type ~= "electric-pole" and e.type ~= "lamp" then e.destructible = true end
                  -- (Its props indestructible: the pathfinder plans through what a unit could destroy, terrain.lua's trees.)
                  if e.type == "simple-entity" then e.destructible = false end
                  local bb = e.bounding_box
                  if e.type ~= "electric-pole" and e.type ~= "lamp" then
                    boxes[#boxes + 1] = {bb.left_top.x, bb.left_top.y, bb.right_bottom.x, bb.right_bottom.y}
                  end
                  placed = placed + 1
                end
              end
            end
          end
        end
      end
    end end
  end
  if #tiles > 0 then s.set_tiles(tiles, true, false) end
  return placed, boxes, road_cells
end

-- A crossroads town (the author, 2026-12-02: the lane towns read as roadside hamlets; a town designed, not grown): on a
-- generated map's road kit grid, at a town's middle cell, its main street along the road arriving there (axis "x" or
-- "y"), a cross street through the middle, and its buildings lining both, each with its door on the street, two a side
-- each way along the main street and one a side along the cross street; props of its set along the kerbs. Its set by
-- the seed (shared.TOWN_STREET its streets' style), a building wrecked one time in three where it has a wrecked
-- variant. Point: its image laid too, every piece turned half round. kit = {half, avoid}: as town.lay's. Returns its
-- pieces' count, their boxes and its street cells.
local SET_PROPS = {western = {"lamp", "barrels"}, oil = {"drums"}, mining = {"orecart", "timber"}, city = {"busstop", "burntcar"},
  colony = {"crates"}}
local TURN2 = {south = "north", north = "south", east = "west", west = "east"}
function town.lay_crossroads(s, cx, cy, axis, seed, point, keep, kit)
  local C = shared.ROADS.cell
  local set_list = {}
  for _, n in ipairs(shared.TOWN_SET_NAMES) do if shared.TOWN_SETS[n] and not shared.TOWN_SETS[n].legacy then set_list[#set_list + 1] = n end end
  local set = set_list[1 + math.floor(hash(seed, 3, seed + 17) * #set_list) % #set_list]
  local T = shared.TOWN_SETS[set]
  local style = shared.TOWN_STREET[set] or shared.ROADS.styles[1]
  local names = {}
  for k, b in pairs(T.buildings) do if not b.damaged_of then names[#names + 1] = k end end
  table.sort(names)
  -- The layout in the town's frame: u along the main street, v across it (v < 0 one side); a piece {key, u, v, facing}.
  -- Facing in the frame: "neg" (its door toward v < 0, the street from the far side) or "pos".
  local pieces, cells = {}, {}
  local ci, cj = math.floor((cx + kit.half) / C), math.floor((cy + kit.half) / C)
  local function frame(u, v) if axis == "x" then return u, v end return v, u end
  local function facing_of(side, along_main)
    -- A building on the v < 0 side of the main street looks toward +v; on the cross street, by u.
    if along_main then
      if axis == "x" then return side < 0 and "south" or "north" end
      return side < 0 and "east" or "west"
    end
    if axis == "x" then return side < 0 and "east" or "west" end
    return side < 0 and "south" or "north"
  end
  -- Its streets: the main street 4 cells each way, the cross street 3 (its end buildings stand past the main street's).
  local E_, W_, N_, S_ = 2, 8, 1, 4
  for q = -4, 4 do
    local i, j = frame(q, 0)
    local m = (q == -4) and (axis == "x" and E_ or S_) or (q == 4) and (axis == "x" and W_ or N_) or (axis == "x" and (E_ + W_) or (N_ + S_))
    if q == 0 then m = 15 end
    cells[#cells + 1] = {i = ci + i, j = cj + j, kind = "orth", mask = m, style = style}
  end
  for q = -3, 3 do
    if q ~= 0 then
      local i, j = frame(0, q)
      local m = (q == -3) and (axis == "x" and S_ or E_) or (q == 3) and (axis == "x" and N_ or W_) or (axis == "x" and (N_ + S_) or (E_ + W_))
      cells[#cells + 1] = {i = ci + i, j = cj + j, kind = "orth", mask = m, style = style}
    end
  end
  -- Its buildings: slots along the main street, two a side each way from the cross street (9 tiles each, the widest
  -- building 8), and one a side along the cross street past the main street's row. A slot takes its chosen building
  -- or, where that will not stand (a tree's stump, a derrick's ground, a cliff), the set's others, largest first.
  local k = 0
  local function choose(salt)
    k = k + 1
    local first = names[1 + math.floor(hash(k * 13 + salt, seed, seed + 29) * #names) % #names]
    local list = {first}
    local rest = {}
    for _, n in ipairs(names) do if n ~= first then rest[#rest + 1] = n end end
    table.sort(rest, function(x, y) return T.buildings[x].w * T.buildings[x].h > T.buildings[y].w * T.buildings[y].h end)
    for _, n in ipairs(rest) do list[#list + 1] = n end
    local wreck = hash(k, salt + 7, seed + 31) < 0.33
    return list, wreck
  end
  for _, side in ipairs({-1, 1}) do
    for _, dir in ipairs({-1, 1}) do
      for slot = 1, 2 do
        local list, wreck = choose(side * 3 + dir + slot * 5)
        pieces[#pieces + 1] = {list = list, wreck = wreck, main = true, side = side, u = dir * (3 + 4.5 + (slot - 1) * 10)}
      end
    end
    local list, wreck = choose(side * 11)
    pieces[#pieces + 1] = {list = list, wreck = wreck, main = false, side = side}
  end
  -- A slot's building: its key, facing, and place in the town's frame.
  local function fit(p, key)
    local f = facing_of(p.side, p.main)
    local w, h = shared.town_size(T.buildings[key], f)
    local along, across = (axis == "x") and w or h, (axis == "x") and h or w
    if p.main then return f, p.u, p.side * (C / 2 + 1 + across / 2) end
    -- (The cross street's: u and v swap roles.)
    local cw, ch = (axis == "x") and w or h, (axis == "x") and h or w
    return f, p.side * (C / 2 + 1 + cw / 2), -p.side * (C / 2 + 1 + 8 + ch / 2)
  end
  -- Props along the kerbs between the buildings.
  local props = {}
  for _, key in ipairs(SET_PROPS[set] or {}) do
    for q = 1, 4 do
      local u = (hash(q, #props, seed + 41) - 0.5) * 30
      local side = hash(#props, q, seed + 43) < 0.5 and -1 or 1
      props[#props + 1] = {key = key, u = u, v = side * (C / 2 + 0.6)}
    end
  end
  local road_tile = {}
  for _, rc in ipairs(kit.avoid or {}) do
    local x0, y0 = -kit.half + rc.i * C, -kit.half + rc.j * C
    for dx = 0, C - 1 do for dy = 0, C - 1 do road_tile[(x0 + dx) .. "," .. (y0 + dy)] = true end end
  end
  for _, rc in ipairs(cells) do
    local x0, y0 = -kit.half + rc.i * C, -kit.half + rc.j * C
    for dx = 0, C - 1 do for dy = 0, C - 1 do road_tile[(x0 + dx) .. "," .. (y0 + dy)] = true end end
  end
  local function clear_of_road(x0, y0, x1, y1)
    for x = math.floor(x0), math.ceil(x1) - 1 do for y = math.floor(y0), math.ceil(y1) - 1 do
      if road_tile[x .. "," .. y] or relief.walled(x + 0.5, y + 0.5) then return false end
    end end
    return true
  end
  local function kept(x, y)
    for _, kk in ipairs(keep or {}) do if (x - kk.x) ^ 2 + (y - kk.y) ^ 2 < kk.r * kk.r then return true end end
    return false
  end
  local placed, boxes = 0, {}
  for _, sgn in ipairs(point and {1, -1} or {1}) do
    for _, p in ipairs(pieces) do
      for _, key0 in ipairs(p.list) do
        local key = (p.wreck and T.buildings[key0 .. "_damaged"]) and (key0 .. "_damaged") or key0
        local f0, u, v = fit(p, key0)
        local dx, dy = frame(u, v)
        local x, y = sgn * (cx + dx), sgn * (cy + dy)
        local f = sgn == 1 and f0 or TURN2[f0]
        local ename = shared.town_entity(set, key, f)
        local w, h = shared.town_size(T.buildings[key], f)
        local ok = false
        if prototypes.entity[ename] and not kept(x, y) and clear_of_road(x - w / 2, y - h / 2, x + w / 2, y + h / 2) then
          for _, e in pairs(s.find_entities_filtered{area = {{x - w / 2 - 1, y - h / 2 - 1}, {x + w / 2 + 1, y + h / 2 + 1}}, type = {"tree", "simple-entity"}}) do
            if e.valid and not e.name:find("^ert%-") then e.destroy() end
          end
          if s.can_place_entity{name = ename, position = {x, y}, force = "neutral"} then
            local e = s.create_entity{name = ename, position = {x, y}, force = "neutral"}
            if e then
              e.minable_flag, e.destructible = false, true
              blockers.add(e)
              storage.town_buildings = storage.town_buildings or {}
              storage.town_buildings[e.unit_number] = e
              local bb = e.bounding_box
              boxes[#boxes + 1] = {bb.left_top.x, bb.left_top.y, bb.right_bottom.x, bb.right_bottom.y}
              placed = placed + 1
              ok = true
            end
          end
        end
        if ok then break end
      end
    end
    for _, p in ipairs(props) do
      local dx, dy = frame(p.u, p.v)
      local x, y = sgn * (cx + dx), sgn * (cy + dy)
      local name = "ert-town-" .. set .. "-" .. p.key .. "-south"
      if prototypes.entity[name] and not kept(x, y) and not road_tile[math.floor(x) .. "," .. math.floor(y)]
          and s.can_place_entity{name = name, position = {x, y}, force = "neutral"} then
        local e = s.create_entity{name = name, position = {x, y}, force = "neutral"}
        if e then e.minable_flag = false; if e.type == "simple-entity" then e.destructible = false end; placed = placed + 1 end
      end
    end
  end
  -- Its streets, and their images.
  if point then
    local n = 2 * kit.half / C
    local TS = {[1] = 4, [2] = 8, [4] = 1, [8] = 2}
    local k0 = #cells
    for q = 1, k0 do
      local c = cells[q]
      local m = 0
      for _, sd in ipairs({1, 2, 4, 8}) do if bit32.band(c.mask, sd) ~= 0 then m = m + TS[sd] end end
      cells[#cells + 1] = {i = n - 1 - c.i, j = n - 1 - c.j, kind = "orth", mask = m, style = c.style}
    end
  end
  return placed, boxes, cells
end

return town
