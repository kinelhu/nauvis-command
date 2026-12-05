-- Roads drawn, Red Alert 2's way (the author, 2026-12-02; then, of strips laid at any angle with a round patch at each
-- bend). Roads run on a grid of shared.ROADS.cell tiles, four ways (terrain.lua's grid router), and each cell is one
-- piece of the kit (prototypes/roads.lua, tools/road_kit.py) chosen by which of its four sides the road leaves by: an
-- end (one), a straight (two across), a corner (two beside), a tee (three), a crossing (four); turned to fit in quarter
-- turns. A junction is one piece drawn whole, so its lines and edges join as a junction's do. The kit's ground repeats
-- a cell and is the same under a quarter turn, so any piece meets any other without a seam. Clipped by boxes (a
-- compound's yard): a cell inside one is no road, and its neighbour runs on into the wall.
--   storage.roads = {objs = {render objects}, cells = {[key] = {i, j, mask, piece}}, count = {[piece] = n}}
local shared = require("shared")
local terrain = require("scripts.missions.terrain")
local town = require("scripts.missions.town")

local roads = {}
local R = shared.ROADS
local N, E, S, W = 1, 2, 4, 8
local BACK = {[N] = S, [E] = W, [S] = N, [W] = E}
-- Each piece as drawn, unturned: the sides its road leaves by.
local BASE = {{"end", W}, {"straight", W + E}, {"corner", W + S}, {"tee", W + E + S}, {"cross", N + E + S + W}}
-- A quarter turn clockwise: north to east, east to south, south to west, west to north.
local function turn(m) return ((m * 2) % 16) + math.floor(m / 8) end
local PIECE = {}
for _, b in ipairs(BASE) do
  local m = b[2]
  for k = 0, 3 do
    if not PIECE[m] then PIECE[m] = {b[1], k} end
    m = turn(m)
  end
end
roads.PIECE = PIECE
-- A chord (a diagonal's piece), drawn unturned from the west side's middle to the north side's: its two sides' turns.
local PIECE_CHORD = {}
do
  local m = W + N
  for k = 0, 3 do PIECE_CHORD[m] = {"chord", k}; m = turn(m) end
end

local function clear()
  for _, o in ipairs((storage.roads and storage.roads.objs) or {}) do if o.valid then o.destroy() end end
  storage.roads = {objs = {}, cells = {}, count = {}}
end
roads.clear = clear

local function key(i, j) return i .. "," .. j end
local function inside(x, y, b) return x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] end

-- The quarter turns that take the west side to `side` (west 0, north 1, east 2, south 3).
local TURNS = {[W] = 0, [N] = 1, [E] = 2, [S] = 3}
local CW = {[N] = E, [E] = S, [S] = W, [W] = N}

-- A bend's half or a chord: its sprite, mirrored or not, and its quarter turns. A bend's pair of sides (bend-a: its far
-- side and the side it turns toward; bend-b: its straight side and its diagonal side) is drawn unturned as west and north;
-- the mirror image (tools/road_kit.py's "-m") as west and south.
local function sided(kind, a, b)
  if kind == "chord" then return PIECE_CHORD[a + b] end
  local mirrored = b ~= CW[a]
  return {kind .. (mirrored and "-m" or ""), TURNS[a]}
end

-- Lay the roads: cells (terrain.lua's grid router: {i, j, kind = "orth", mask} or {i, j, kind = "chord" | "bend-a" |
-- "bend-b", a, b}, i and j on the grid of shared.ROADS.cell tiles from the map's corner); opts.half (the map's half
-- side the cells count from), opts.style (one of shared.ROADS.styles, default the first), opts.clip {box, ...},
-- opts.keep (the roads already drawn stay: another style beside them); opts.style_at (function(x, y): a cell's style,
-- over opts.style); opts.fade (a tile name: a road cut by a clip box fades out over its last cell, that tile laid under
-- it); opts.kerbs (true: an asphalt street's cells kerbed, Communal Comforts' cc-kerb); opts.walks (true: a crosswalk
-- beside each junction, the city's). Returns storage.roads.
-- Styles changing: where two cells a road joins differ, the one of them that is a straight becomes the transition (the
-- style it comes from on the side of that neighbour); two junctions or bends side by side meet at a seam (a style_at
-- that changes on a straight run never makes one).
local OPP = {[N] = S, [E] = W, [S] = N, [W] = E}
local STEP = {[N] = {0, -1}, [E] = {1, 0}, [S] = {0, 1}, [W] = {-1, 0}}
local TRANS = {}
for _, t in ipairs(R.trans) do TRANS[t[1] .. ">" .. t[2]] = true end
local function sides_of(c)
  if c.kind == "orth" then
    local out = {}
    for _, d in ipairs({N, E, S, W}) do if bit32.band(c.mask, d) ~= 0 then out[#out + 1] = d end end
    return out
  end
  return {c.a, c.b}
end
local function is_straight(c) return c.kind == "orth" and (c.mask == W + E or c.mask == N + S) end
function roads.lay(s, cells_in, opts)
  opts = opts or {}
  if not (opts.keep and storage.roads) then clear() end
  local style = opts.style or R.styles[1]
  local C = R.cell
  local half = opts.half or 0
  local cells = {}
  for _, c in ipairs(cells_in or {}) do
    local k = key(c.i, c.j)
    local old = cells[k]
    if old and old.kind == "orth" and c.kind == "orth" then old.mask = bit32.bor(old.mask, c.mask)
    elseif not old then cells[k] = {i = c.i, j = c.j, kind = c.kind, mask = c.mask, a = c.a, b = c.b, style = c.style} end
  end
  local function middle(c) return -half + (c.i + 0.5) * C, -half + (c.j + 0.5) * C end
  -- Clipped: a cell in a box goes; its neighbours keep their side toward it, running on into the wall (or fading over
  -- opts.fade's tile).
  local gone = {}
  for k, c in pairs(cells) do
    local x, y = middle(c)
    for _, box in ipairs(opts.clip or {}) do if inside(x, y, box) then cells[k] = nil; gone[k] = true; break end end
  end
  -- (With opts.fade, a road cut on a diagonal or a bend is cut back to its last straight, where it fades: cut mid-curve,
  -- it ended square across a chord, the generated map's shot. Junctions stay.)
  if opts.fade then
    -- (Three cells at most: a long diagonal cut back whole left the road starting far from its base.)
    for _ = 1, 3 do
      local more = false
      for k, c in pairs(cells) do
        if c.kind ~= "orth" or (#sides_of(c) == 2 and not is_straight(c)) then
          for _, d in ipairs(sides_of(c)) do
            if gone[key(c.i + STEP[d][1], c.j + STEP[d][2])] then cells[k] = nil; gone[k] = true; more = true; break end
          end
        end
      end
      if not more then break end
    end
  end
  for _, c in pairs(cells) do
    local x, y = middle(c)
    -- (A cell's own style first: a town's streets carry their set's.)
    c.style = c.style or (opts.style_at and opts.style_at(x, y)) or style
    if opts.fade and is_straight(c) then
      for _, d in ipairs(sides_of(c)) do
        if gone[key(c.i + STEP[d][1], c.j + STEP[d][2])] then c.fade = OPP[d] end
      end
    end
  end
  -- The transitions.
  -- (Where neither cell is a straight, the change moves along the road to the nearest straight, up to 8 cells on, the
  -- cells it passes taking the style it comes from (or the whole of a stub to a dead end): on a diagonal the wagon road
  -- met the gravel at a seam, the shot.)
  local function walk(from, to, st)
    local prev, cur, path = from, to, {}
    for _ = 1, 8 do
      if is_straight(cur) then
        for _, q in ipairs(path) do q.style = st end
        for _, d in ipairs(sides_of(cur)) do
          local o = cells[key(cur.i + STEP[d][1], cur.j + STEP[d][2])]
          if o == prev then cur.trans = {from = st, side = d} end
        end
        return true
      end
      local sides = sides_of(cur)
      -- (A dead end first: the stub is short and takes the style it meets whole, no transition: the wagon road's stub on
      -- the sample, an end, a bend and a chord, met gravel at a seam.)
      if #sides == 1 then
        for _, q in ipairs(path) do q.style = st end
        cur.style = st
        return true
      end
      if #sides ~= 2 then return false end
      path[#path + 1] = cur
      local nxt
      for _, d in ipairs(sides) do
        local o = cells[key(cur.i + STEP[d][1], cur.j + STEP[d][2])]
        if o and o ~= prev then nxt = o end
      end
      if not nxt or nxt.style ~= to.style then return false end
      prev, cur = cur, nxt
    end
    return false
  end
  for _, c in pairs(cells) do
    for _, d in ipairs(sides_of(c)) do
      local o = cells[key(c.i + STEP[d][1], c.j + STEP[d][2])]
      if o and o.style ~= c.style and not c.trans and not o.trans then
        -- (c on its side d meets o: whichever is a straight takes the change, the other's style on the side facing it.)
        if is_straight(o) then o.trans = {from = c.style, side = OPP[d]}
        elseif is_straight(c) then c.trans = {from = o.style, side = d}
        elseif not walk(c, o, c.style) then walk(o, c, o.style) end
      end
    end
  end
  local st = storage.roads
  for _, c in pairs(cells) do
    local p
    if c.trans then
      local a, b = c.trans.from, c.style
      if TRANS[a .. ">" .. b] then p = {"trans-" .. a .. "-" .. b, TURNS[c.trans.side], whole = true}
      else p = {"trans-" .. b .. "-" .. a, TURNS[OPP[c.trans.side]], whole = true} end
    elseif c.fade then
      p = {"fade", TURNS[c.fade]}
      local x, y = middle(c)
      local tiles = {}
      -- (opts.fade true: no tile under it, the road running out onto the ground: a base's edge.)
      if type(opts.fade) == "string" then
      for tx = math.floor(x - C / 2), math.floor(x + C / 2) - 1 do for ty = math.floor(y - C / 2), math.floor(y + C / 2) - 1 do
        tiles[#tiles + 1] = {name = opts.fade, position = {tx, ty}}
      end end
      s.set_tiles(tiles, true, false)
      end
    else
      p = c.kind == "orth" and PIECE[c.mask] or (c.kind ~= "orth" and sided(c.kind, c.a, c.b))
      -- (opts.walks: a straight beside a junction a crosswalk, its zebra toward the junction, in the styles that have one.)
      if opts.walks and p and p[1] == "straight" and R.only.walk and R.only.walk[c.style] then
        for _, d in ipairs(sides_of(c)) do
          local o = cells[key(c.i + STEP[d][1], c.j + STEP[d][2])]
          if o and o.kind == "orth" and #sides_of(o) >= 3 and p[1] == "straight" then p = {"walk", TURNS[d]} end
        end
      end
    end
    local style = c.style
    if p then
      local x, y = middle(c)
      -- (Its orientation's own sprite, unturned: a straight's turned twice is itself, a crossing has one.)
      local n = R.orients[p[1]] or 4
      local name = (p.whole and ("ert-road-" .. p[1]) or ("ert-road-" .. style .. "-" .. p[1])) .. "-" .. (p[2] % n)
      st.objs[#st.objs + 1] = rendering.draw_sprite{sprite = name, surface = s, target = {x, y}, render_layer = R.layer}
      c.piece = p[1]
      st.cells[key(c.i, c.j)] = c
      st.count[p[1]] = (st.count[p[1]] or 0) + 1
      -- (The grass tufts and stones of the engine's decoratives off it: drawn over the road, they stood in its ruts.)
      s.destroy_decoratives{area = {{x - C / 2, y - C / 2}, {x + C / 2, y + C / 2}}}
    end
  end
  -- Kerbs (the author's, Communal Comforts' joining kerb): an asphalt street's straights, ends, corners and junctions,
  -- on its cells' outer rows of tiles: a whole row along each side the road does not leave by, the corner tiles alone
  -- on those it does (a crossing four corner kerbs, a corner its inner curb). Inside the cell, over the asphalt's edge
  -- line (a street's kerb is its edge). Placed with raise_built: the mod joins its kerbs on their build events.
  -- Indestructible from their making, as all the map's furniture.
  if opts.kerbs and prototypes.entity["cc-kerb"] then
    st.kerbs = st.kerbs or {}
    local want = {}
    for _, c in pairs(cells) do
      if c.style == "asphalt" and c.kind == "orth" and not c.trans and not c.fade then
        local x0, y0 = math.floor(-half + c.i * C + 0.5), math.floor(-half + c.j * C + 0.5)
        local function row(side)
          local out = {}
          for k = 0, C - 1 do
            if side == N then out[#out + 1] = {x0 + k, y0} elseif side == S then out[#out + 1] = {x0 + k, y0 + C - 1}
            elseif side == W then out[#out + 1] = {x0, y0 + k} else out[#out + 1] = {x0 + C - 1, y0 + k} end
          end
          return out
        end
        for _, d in ipairs({N, E, S, W}) do
          local tiles = row(d)
          if bit32.band(c.mask, d) == 0 then
            for _, t in ipairs(tiles) do want[t[1] .. "," .. t[2]] = t end
          else
            want[tiles[1][1] .. "," .. tiles[1][2]] = tiles[1]
            want[tiles[C][1] .. "," .. tiles[C][2]] = tiles[C]
          end
        end
      end
    end
    for _, t in pairs(want) do
      local p = {t[1] + 0.5, t[2] + 0.5}
      if s.can_place_entity{name = "cc-kerb", position = p, force = "neutral"} then
        local e = s.create_entity{name = "cc-kerb", position = p, force = "neutral", raise_built = true, create_build_effect_smoke = false}
        if e then e.destructible, e.minable_flag = false, false; st.kerbs[#st.kerbs + 1] = e end
      end
    end
  end
  return st
end

-- A sample of a style round (x, y), for the shots: routed by the grid router on open ground (a box round the point):
-- a road from the south-west to the north-east (a bend onto a diagonal and off it), a branch from the south (a tee),
-- trees and rocks cleared.
function roads.sample(s, style, x, y)
  local function tile_at(px, py) if math.abs(px - x) > 30 or math.abs(py - y) > 18 then return "out-of-map" end return "grass-1" end
  for _, e in pairs(s.find_entities_filtered{area = {{x - 30, y - 18}, {x + 30, y + 18}}, type = {"tree", "simple-entity"}}) do e.destroy() end
  local _, cells = terrain.grid_roads(tile_at, {player = {x = x - 26, y = y + 6}, ai = {x = x + 26, y = y - 6},
    derricks = {{x = x - 4, y = y + 14}}}, 256)
  return roads.lay(s, cells, {style = style, keep = true, half = 256})
end

-- A straight road from (x0, y) to (x1, y) on the kit's grid (half 256), gravel, for the shots.
function roads.sample_line(s, x0, y0, x1, y1)
  local C = R.cell
  local j = math.floor((y0 + 256) / C)
  local cells = {}
  local i0, i1 = math.floor((x0 + 256) / C), math.floor((x1 + 256) / C)
  for i = i0, i1 do cells[#cells + 1] = {i = i, j = j, kind = "orth", mask = (i == i0 and E) or (i == i1 and W) or (W + E)} end
  return roads.lay(s, cells, {style = "gravel", keep = true, half = 256})
end

-- A sample city town round (x, y), for the shots: town.lay's city set on the kit's grid (x and y 2 past a multiple of 4
-- with half 256), its streets asphalt and kerbed.
function roads.sample_town(s, x, y)
  for _, e in pairs(s.find_entities_filtered{area = {{x - 20, y - 20}, {x + 20, y + 20}}, type = {"tree", "simple-entity", "cliff"}}) do e.destroy() end
  local _, _, cells = town.lay(s, x, y, 3, 3, 21, false, nil, "city", {half = 256})
  local st = roads.lay(s, cells or {}, {keep = true, half = 256, kerbs = true})
  log("ert roads: sample town " .. #(cells or {}) .. " cells, " .. #(st.kerbs or {}) .. " kerbs")
  return st
end

-- A sample of the transitions round (x, y): as roads.sample, its style by where it is (gravel west, asphalt east, the
-- branch's south half the wagon road), and its east end cut by a yard of concrete it fades out onto.
function roads.sample_mixed(s, x, y)
  local function tile_at(px, py) if math.abs(px - x) > 30 or math.abs(py - y) > 18 then return "out-of-map" end return "grass-1" end
  for _, e in pairs(s.find_entities_filtered{area = {{x - 30, y - 18}, {x + 30, y + 18}}, type = {"tree", "simple-entity"}}) do e.destroy() end
  local _, cells = terrain.grid_roads(tile_at, {player = {x = x - 26, y = y + 6}, ai = {x = x + 26, y = y - 6},
    derricks = {{x = x - 4, y = y + 14}}}, 256)
  -- (The branch's south half the wagon road, the main road gravel and then asphalt east.)
  local function style_at(px, py) if py > y + 7 then return "dirt" elseif px < x + 2 then return "gravel" end return "asphalt" end
  local C = R.cell
  -- (Its yard's west side on a side of the grid's cells: off it, grass showed between the fade and the yard.)
  local x0 = math.ceil((x + 20 + 256) / C) * C - 256
  local yard = {x0, y - 14, x0 + 10, y + 2}
  local tiles = {}
  for tx = math.floor(yard[1]), math.floor(yard[3]) do for ty = math.floor(yard[2]), math.floor(yard[4]) do tiles[#tiles + 1] = {name = "concrete", position = {tx, ty}} end end
  s.set_tiles(tiles, true, false)
  return roads.lay(s, cells, {keep = true, half = 256, style_at = style_at, clip = {yard}, fade = "concrete"})
end

return roads
