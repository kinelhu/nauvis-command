-- Compounds (the author, 2026-12-02): a walled yard round a mission's base buildings, concrete under them and on the
-- way in, with a gateway where its road comes in and, by choice, a breach. The walls are the Engineer's (vanilla's
-- stone wall, ert-wall), neutral and indestructible from their making (the engine's unit pathfinder plans through what
-- can be destroyed, and a wall made so later is still planned through: DESIGN.md, Walls and the pathfinder). Handed
-- over (compound.hand_over), they are their new side's, destructible, and the gateway is shut with its gates: its own
-- units pass, its enemies break in. A segment force-fired before then is made destructible, that one alone
-- (command.force_fire; the author, 2026-12-04).
--   a compound: {x0, y0, x1, y1 (the ring's tiles, inclusive), walls = {entities}, gateway = {{x, y}}, gates = {}}
local compound = {}

local M32 = 4294967296
local function hash(ix, iy, seed)
  local h = (ix * 73856093 + iy * 19349663 + seed * 83492791) % M32
  h = (h * 1103515245 + 12345) % M32
  return h / M32
end

-- The tiles of the ring: its corners' rows and columns.
local function ring(c)
  local out = {}
  for x = c.x0, c.x1 do out[#out + 1] = {x, c.y0}; out[#out + 1] = {x, c.y1} end
  for y = c.y0 + 1, c.y1 - 1 do out[#out + 1] = {c.x0, y}; out[#out + 1] = {c.x1, y} end
  return out
end

-- Lay one: box = {x0, y0, x1, y1} in tiles; opts.gate = {side = "west"|"east"|"north"|"south", at = the tile along that
-- side, width}; opts.breach = {side, at, width} (a gap with rubble, no gate ever); opts.yard (its ground, dry dirt),
-- opts.footings (entities: refined concrete under each), opts.path (concrete, from the gateway to each footing);
-- opts.lamps (true: one inside each corner).
function compound.lay(s, box, opts)
  opts = opts or {}
  local c = {x0 = box[1], y0 = box[2], x1 = box[3], y1 = box[4], walls = {}, gateway = {}, gates = {}}
  local function gap(spec, x, y)
    if not spec then return false end
    local w = spec.width or 4
    local lo = spec.at - math.floor(w / 2)
    local on = (spec.side == "west" and x == c.x0) or (spec.side == "east" and x == c.x1)
      or (spec.side == "north" and y == c.y0) or (spec.side == "south" and y == c.y1)
    local along = (spec.side == "west" or spec.side == "east") and y or x
    return on and along >= lo and along < lo + w
  end
  -- The pad: inside the ring and under it, its old ground's trees and rocks gone.
  for _, e in pairs(s.find_entities_filtered{area = {{c.x0 - 1, c.y0 - 1}, {c.x1 + 2, c.y1 + 2}}, type = {"tree", "simple-entity", "cliff"}}) do
    if e.valid and not e.name:find("^ert%-") then e.destroy() end
  end
  -- The yard C&C's way (the author, 2026-12-02; a slab from wall to wall, patched in two concretes, and a widening
  -- apron outside the gate): packed earth inside the walls, a concrete footing under each building (its box and a tile
  -- round it), and a concrete path 3 wide from the gateway to each footing, along the gateway's line and then across.
  local tiles, at = {}, {}
  local function put(x, y, name) at[x .. "," .. y] = {name = name, position = {x, y}} end
  for x = c.x0, c.x1 do for y = c.y0, c.y1 do put(x, y, opts.yard or "dry-dirt") end end
  local g = opts.gate
  for _, e in ipairs(opts.footings or {}) do
    if e.valid then
      local bb = e.bounding_box
      local fx0, fy0 = math.floor(bb.left_top.x) - 1, math.floor(bb.left_top.y) - 1
      local fx1, fy1 = math.ceil(bb.right_bottom.x), math.ceil(bb.right_bottom.y)
      for x = fx0, fx1 do for y = fy0, fy1 do if x > c.x0 and x < c.x1 and y > c.y0 and y < c.y1 then put(x, y, opts.footing or "refined-concrete") end end end
      if g then
        local mx, my = math.floor((fx0 + fx1) / 2), math.floor((fy0 + fy1) / 2)
        local horiz = g.side == "west" or g.side == "east"
        local sx = g.side == "west" and c.x0 or g.side == "east" and c.x1 or g.at
        local sy = g.side == "north" and c.y0 or g.side == "south" and c.y1 or g.at
        -- Along the gateway's line to the footing's middle, then across to it.
        -- (Its first leg as wide as the gateway and on its tiles: 3 wide on the gateway's line, it sat a tile off the
        -- road coming in, the shot.)
        local gw = g.width or 4
        local function path(x, y) for d = -math.floor(gw / 2), math.ceil(gw / 2) - 1 do
          local px, py = horiz and x or x + d, horiz and y + d or y
          if px > c.x0 and px < c.x1 and py > c.y0 and py < c.y1 and at[px .. "," .. py].name ~= (opts.footing or "refined-concrete") then put(px, py, opts.path or "concrete") end
        end end
        if horiz then
          for x = math.min(sx, mx), math.max(sx, mx) do path(x, sy) end
          for y = math.min(sy, my), math.max(sy, my) do for d = -1, 1 do local px = mx + d; if at[px .. "," .. y] and at[px .. "," .. y].name ~= (opts.footing or "refined-concrete") then put(px, y, opts.path or "concrete") end end end
        else
          for y = math.min(sy, my), math.max(sy, my) do path(sx, y) end
          for x = math.min(sx, mx), math.max(sx, mx) do for d = -1, 1 do local py = my + d; if at[x .. "," .. py] and at[x .. "," .. py].name ~= (opts.footing or "refined-concrete") then put(x, py, opts.path or "concrete") end end end
        end
      end
    end
  end
  local seed = opts.seed or 1
  for _, t in pairs(at) do tiles[#tiles + 1] = t end
  s.set_tiles(tiles, true, false)
  for _, t in ipairs(ring(c)) do
    local x, y = t[1], t[2]
    local p = {x + 0.5, y + 0.5}
    if gap(g, x, y) then
      c.gateway[#c.gateway + 1] = {x = p[1], y = p[2]}
    elseif gap(opts.breach, x, y) then
      -- (A breach: its wall's remains, the way in that is no gate.)
      if prototypes.entity["stone-wall-remnants"] then s.create_entity{name = "stone-wall-remnants", position = p} end
    else
      local e = s.create_entity{name = "ert-wall", position = p, force = "neutral", create_build_effect_smoke = false}
      if e then
        e.destructible, e.minable_flag = false, false
        c.walls[#c.walls + 1] = e
      end
    end
  end
  if opts.lamps and prototypes.entity["ert-town-lamp"] then
    for _, q in ipairs({{c.x0 + 1.5, c.y0 + 1.5}, {c.x1 - 0.5, c.y0 + 1.5}, {c.x0 + 1.5, c.y1 - 0.5}, {c.x1 - 0.5, c.y1 - 0.5}}) do
      if s.can_place_entity{name = "ert-town-lamp", position = q, force = "neutral"} then
        local l = s.create_entity{name = "ert-town-lamp", position = q, force = "neutral"}
        if l then l.destructible, l.minable_flag = false, false end
      end
    end
  end
  -- The yard's clutter: opts.clutter = {{name, n}}, each somewhere inside 2 tiles off the walls, 3 off anything standing
  -- and off the way from the gateway in, indestructible from its making (the pathfinder: as the walls).
  local mx = g and (g.side == "west" or g.side == "east")
  for k, item in ipairs(opts.clutter or {}) do
    local name, want = item[1], item[2] or 1
    if prototypes.entity[name] then
      local placed, tries = 0, 0
      while placed < want and tries < want * 20 do
        tries = tries + 1
        local x = c.x0 + 2.5 + math.floor(hash(tries, k, seed + 3) * (c.x1 - c.x0 - 4))
        local y = c.y0 + 2.5 + math.floor(hash(k, tries, seed + 7) * (c.y1 - c.y0 - 4))
        local lane = g and ((mx and math.abs(y - g.at) < 4) or (not mx and math.abs(x - g.at) < 4))
        if not lane and s.count_entities_filtered{area = {{x - 3, y - 3}, {x + 3, y + 3}}, type = {"tree"}, invert = true} == 0
          and s.can_place_entity{name = name, position = {x, y}, force = "neutral"} then
          local e = s.create_entity{name = name, position = {x, y}, force = "neutral"}
          if e then e.destructible, e.minable_flag = false, false; placed = placed + 1 end
        end
      end
    end
  end
  -- Communal Comforts' street furniture (the mod's dependency): bollards either side of the gateway, outside the wall
  -- and off the road's surface; and its concrete poles wired from the gateway to each footing (the engine wires poles
  -- in reach, 8.5 tiles: one between where a leg is longer), the yard's power lines. Indestructible from their making,
  -- as the walls (the pathfinder).
  local function fixed(name, p)
    if not prototypes.entity[name] then return nil end
    local at = s.find_non_colliding_position(name, p, 2, 0.5) or p
    local e = s.create_entity{name = name, position = at, force = "neutral", raise_built = true, create_build_effect_smoke = false}
    if e then e.destructible, e.minable_flag = false, false end
    return e
  end
  c.furniture = {}
  if g and opts.bollards ~= false then
    local w = g.width or 4
    local lo = g.at - math.floor(w / 2)
    for _, t in ipairs({lo - 1, lo + w}) do
      local p
      if g.side == "west" then p = {c.x0 - 0.5, t + 0.5} elseif g.side == "east" then p = {c.x1 + 1.5, t + 0.5}
      elseif g.side == "north" then p = {t + 0.5, c.y0 - 0.5} else p = {t + 0.5, c.y1 + 1.5} end
      c.furniture[#c.furniture + 1] = fixed("cc-bollard", p)
    end
  end
  if g and opts.poles and prototypes.entity["cc-concrete-pole"] then
    local reach = prototypes.entity["cc-concrete-pole"].get_max_wire_distance() - 0.6
    local w = g.width or 4
    local lo = g.at - math.floor(w / 2)
    -- (Beside the gateway inside, on its north side; then a corner of each footing.)
    local pts = {}
    if g.side == "west" then pts[1] = {x = c.x0 + 2.5, y = lo - 1.5} elseif g.side == "east" then pts[1] = {x = c.x1 - 1.5, y = lo - 1.5}
    elseif g.side == "north" then pts[1] = {x = lo - 1.5, y = c.y0 + 2.5} else pts[1] = {x = lo - 1.5, y = c.y1 - 1.5} end
    for _, e in ipairs(opts.footings or {}) do
      if e.valid then
        local bb = e.bounding_box
        pts[#pts + 1] = {x = math.floor(bb.left_top.x) - 1.5, y = math.floor(bb.right_bottom.y) + 1.5}
      end
    end
    local last
    for _, q in ipairs(pts) do
      if last then
        local d = math.sqrt((q.x - last.x) ^ 2 + (q.y - last.y) ^ 2)
        local k = math.ceil(d / reach)
        for i = 1, k - 1 do
          c.furniture[#c.furniture + 1] = fixed("cc-concrete-pole", {last.x + (q.x - last.x) * i / k, last.y + (q.y - last.y) * i / k})
        end
      end
      c.furniture[#c.furniture + 1] = fixed("cc-concrete-pole", q)
      last = q
    end
  end
  c.side = g and g.side
  return c
end

-- Handed over: its walls the force's and destructible, its gateway shut by gates (vanilla's, ert-gate: its own pass).
-- (Gates across a west or east wall run north to south: direction north, as the wall they stand in.)
function compound.hand_over(c, force)
  for _, e in ipairs(c.walls) do
    if e.valid then e.force = force; e.destructible = true end
  end
  local s = game.surfaces.nauvis
  local dir = (c.side == "west" or c.side == "east") and defines.direction.north or defines.direction.east
  for _, p in ipairs(c.gateway) do
    -- (Not over anyone standing in it: a gate put on a man would bury him; that tile left open.)
    if s.can_place_entity{name = "ert-gate", position = p, direction = dir, force = force} then
      local e = s.create_entity{name = "ert-gate", position = p, direction = dir, force = force, create_build_effect_smoke = false}
      if e then c.gates[#c.gates + 1] = e end
    end
  end
end

return compound
