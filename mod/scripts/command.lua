-- The command tool (Landing Party's command.lua, its selection and orders adapted; its beacons, squads and routing stay
-- behind): drag selects the player's own units, shift-drag adds; right-click orders (move, or attack a visible enemy),
-- shift + right-click attack-moves, ALT + S stops. Keyed by registry ids, which outlive entities.
--   storage.cmd = {selected = {[player] = {[id] = true}}, rings = {[player] = {objects}}, seq,
--     building = {[player] = {id, ids, marks}}: the buildings selected (a click on one, or a drag's producers, no unit
--     in it): a right-click sets the rally of each producer; the first (id) is its tab's primary, and sell and repair
--     act on it}
local shared = require("shared")
local deploy = require("scripts.deploy")
local words = require("scripts.words")
local registry = require("scripts.registry")
local base = require("scripts.base")
local upkeep = require("scripts.upkeep")
local stances = require("scripts.stances")
local derricks = require("scripts.derricks")

local command = {}

function command.init()
  storage.cmd = storage.cmd or {selected = {}, rings = {}, seq = 0}
  storage.cmd.building = storage.cmd.building or {}
  storage.cmd.rally = storage.cmd.rally or {}
  storage.cmd.primary = storage.cmd.primary or {}
end

local function force_of(pi)
  local p = game.get_player(pi)
  return p and p.force or game.forces.player
end

-- The selection's live units (dead ones pruned), sorted by kind then id.
-- (By the record's kind, not its entity's name: a man's name changes with his form, ert-trooper walking and
-- ert-trooper-stand standing, and the cards bar reordered itself as a squad carried out its orders, the author's play
-- test, 2026-12-05.)
function command.live(pi)
  local sel = storage.cmd.selected[pi]
  local out = {}
  if not sel then return out end
  for id in pairs(sel) do
    local e, rec = registry.get(id)
    if e then out[#out + 1] = {id = id, e = e, base = rec.base or e.name} else sel[id] = nil end
  end
  table.sort(out, function(a, b) if a.base ~= b.base then return a.base < b.base end return a.id < b.id end)
  return out
end

-- Rings under the selected units, for their player only; drawn again whenever the selection changes. (Fog probe v2's
-- rings lived 2 s and read as a lost selection: these last until deselected.)
function command.rings(pi)
  for _, r in ipairs(storage.cmd.rings[pi] or {}) do if r.valid then r.destroy() end end
  local out = {}
  storage.cmd.rings[pi] = out
  local p = game.get_player(pi)
  if not (p and p.connected) then return end
  for _, u in ipairs(command.live(pi)) do
    local sb = u.e.prototype.selection_box
    local w = sb and (sb.right_bottom.x - sb.left_top.x) or 0.8
    out[#out + 1] = rendering.draw_circle{color = {0.4, 1, 0.4, 0.8}, radius = math.max(0.6, w * 0.75), width = 2,
      filled = false, target = u.e, surface = u.e.surface, players = {pi}, draw_on_ground = true}
  end
end

-- Hooks: called with the player index after the selection changes (cards.lua).
command.on_select = {}
local function changed(pi)
  command.rings(pi)
  for _, f in pairs(command.on_select) do f(pi) end
end

function command.set(pi, ids)
  local sel = {}
  for _, id in ipairs(ids) do sel[id] = true end
  storage.cmd.selected[pi] = sel
  command.select_held(pi, nil)
  changed(pi)
end

-- One's own garrisoned building selected, a click on it with nothing else of the player's under the click (the author's
-- play test, 2026-12-05): its card shows the men inside and lets them out (cards.lua), and ALT + D empties it. Gone
-- with any other selection, and once it is empty or no longer the player's.
--   storage.cmd.held[pi] = {e, mark}
function command.select_held(pi, e)
  storage.cmd.held = storage.cmd.held or {}
  local old = storage.cmd.held[pi]
  if old and old.mark and old.mark.valid then old.mark.destroy() end
  storage.cmd.held[pi] = nil
  if not (e and e.valid) then return end
  local h = {e = e}
  local p = game.get_player(pi)
  if p and p.connected then
    local sb = e.prototype.selection_box
    h.mark = rendering.draw_rectangle{color = {0.4, 1, 0.4, 0.9}, width = 2, filled = false, surface = e.surface, players = {pi},
      left_top = {entity = e, offset = {sb.left_top.x - 0.2, sb.left_top.y - 0.2}},
      right_bottom = {entity = e, offset = {sb.right_bottom.x + 0.2, sb.right_bottom.y + 0.2}}}
  end
  storage.cmd.held[pi] = h
end
function command.held(pi)
  local h = storage.cmd.held and storage.cmd.held[pi]
  if not h then return nil end
  local g = h.e.valid and command.garrison and command.garrison.of(h.e)
  if not (g and #g.men > 0 and h.e.force == force_of(pi)) then command.select_held(pi, nil); return nil end
  return h.e
end

-- The tool's drag: the player's own registered units in it, in place of the selection or added to it. With no unit in
-- it, its buildings (C&C's rule): a click's one building; a drag's producers, all of them (one rally for all, the
-- author, 2026-12-04, on the trailer's muster), or its first building where it holds no producer. Shift (add) with no
-- unit selected: each producer in it added to the buildings selected, or taken out if it was in.
local function producer_tab(name) local s = shared.BUILD[name]; return s and s.opens end
local function is_producer(id) local rec = registry.rec(id); return rec and producer_tab(rec.base) ~= nil end

function command.select(pi, entities, add, click)
  local force = force_of(pi)
  local had = storage.cmd.selected[pi] and next(storage.cmd.selected[pi]) ~= nil
  local sel = add and (storage.cmd.selected[pi] or {}) or {}
  local n = 0
  local first, held
  local builds, seen = {}, {}
  for _, e in pairs(entities) do
    local id = e.valid and e.force == force and registry.id(e)
    local rec = id and registry.rec(id)
    if rec and rec.kind == "unit" then sel[id] = true; n = n + 1
    elseif rec and rec.kind == "building" and not seen[id] then
      seen[id] = true
      first = first or id
      if producer_tab(rec.base) then builds[#builds + 1] = id end
    elseif not rec and e.valid and e.force == force and command.garrison and command.garrison.of(e) then
      -- (One's own garrison: a town building has no record. The southern of two, as it is drawn in front.)
      if not held or e.position.y > held.position.y then held = e end
    end
  end
  table.sort(builds)
  storage.cmd.selected[pi] = sel
  if n > 0 or (add and had) then
    command.select_building(pi, nil)
  elseif add then
    -- (Shift: the producers clicked or dragged in or out of the buildings selected; a lone non-producer's place taken.)
    local cur = {}
    for _, id in ipairs(command.buildings(pi)) do if is_producer(id) then cur[#cur + 1] = id end end
    for _, id in ipairs(builds) do
      local at
      for k, c in ipairs(cur) do if c == id then at = k end end
      if at then table.remove(cur, at) else cur[#cur + 1] = id end
    end
    if #builds > 0 then command.select_buildings(pi, cur) end
  elseif click or #builds == 0 then
    command.select_building(pi, first)
    if click and not first and held then command.select_held(pi, held) end
  else
    command.select_buildings(pi, builds)
  end
  changed(pi)
  return n
end

-- The buildings selected, the first the primary: a ring round each (its selection box: footprint to roof), each
-- producer's rally line; the primary is its tab's primary (the sidebar and the cards read it).
--   storage.cmd.building[pi] = {id (the primary), ids, marks}
function command.select_buildings(pi, ids)
  command.select_held(pi, nil)
  local old = storage.cmd.building[pi]
  if old then
    for _, k in ipairs({"ring", "flag"}) do if old[k] and old[k].valid then old[k].destroy() end end
    for _, o in ipairs(old.marks or {}) do if o.valid then o.destroy() end end
  end
  storage.cmd.building[pi] = nil
  local live = {}
  for _, id in ipairs(ids or {}) do if registry.get(id) then live[#live + 1] = id end end
  if #live == 0 then return end
  local b = {id = live[1], ids = live, marks = {}}
  local p = game.get_player(pi)
  for _, id in ipairs(live) do
    local e, rec = registry.get(id)
    if p and p.connected then
      local sb = e.prototype.selection_box
      b.marks[#b.marks + 1] = rendering.draw_rectangle{color = {0.4, 1, 0.4, 0.9}, width = 2, filled = false, surface = e.surface, players = {pi},
        left_top = {entity = e, offset = {sb.left_top.x - 0.2, sb.left_top.y - 0.2}},
        right_bottom = {entity = e, offset = {sb.right_bottom.x + 0.2, sb.right_bottom.y + 0.2}}}
    end
    local tab = producer_tab(rec.base)
    if tab then
      if id == b.id then
        storage.cmd.primary[e.force.name] = storage.cmd.primary[e.force.name] or {}
        storage.cmd.primary[e.force.name][tab] = id
      end
      local r = storage.cmd.rally[id]
      if r and p and p.connected then
        b.marks[#b.marks + 1] = rendering.draw_line{color = {0.4, 1, 0.4, 0.7}, width = 2, from = e, to = r, surface = e.surface, players = {pi},
          dash_length = 0.5, gap_length = 0.3}
      end
    end
  end
  storage.cmd.building[pi] = b
end
function command.select_building(pi, id) command.select_buildings(pi, id and {id} or nil) end

function command.building(pi) local b = storage.cmd.building[pi]; return b and b.id end
-- Every building selected, alive, the primary first.
function command.buildings(pi)
  local b = storage.cmd.building[pi]
  local out = {}
  for _, id in ipairs(b and (b.ids or {b.id}) or {}) do if registry.get(id) then out[#out + 1] = id end end
  return out
end
-- How many rally lines its player sees now (the ui test's).
function command.rally_lines(pi)
  local b = storage.cmd.building[pi]
  local n = 0
  for _, o in ipairs(b and b.marks or {}) do if o.valid and o.type == "line" then n = n + 1 end end
  return n
end

-- Where a producer's new units go (production.lua reads it), and its tab's primary.
function command.rally_of(id) return storage.cmd.rally[id] end
function command.primary(force, tab)
  local id = storage.cmd.primary[force] and storage.cmd.primary[force][tab]
  return id and registry.get(id) and id or nil
end

-- A move's formation (Landing Party's, 2026-11-12: every unit had the one point and stood in a heap): a slot each on a
-- square grid round the point, spaced by the largest unit's size, filled from the middle out, each unit given the free
-- slot nearest its place in the group moved to the point, so the group keeps its shape and nobody crosses it.
function command.formation(units, pos)
  -- (Each unit's entity read again: an order given meanwhile may have remade it, a standing man set walking, and a
  -- stale one crashed here, the author's play test, 2026-12-05.)
  local live = {}
  for _, u in ipairs(units) do
    local e = registry.get(u.id)
    if e then live[#live + 1] = {id = u.id, e = e} end
  end
  units = live
  local n = #units
  if n == 0 then return {} end
  local cx, cy, size = 0, 0, 1
  for _, u in ipairs(units) do
    cx, cy = cx + u.e.position.x, cy + u.e.position.y
    local sb = u.e.prototype.selection_box
    if sb then size = math.max(size, sb.right_bottom.x - sb.left_top.x) end
  end
  cx, cy = cx / n, cy / n
  -- (At least 2 tiles: at Landing Party's 1.4 a trooper's separation from its neighbours kept 12 of them shoving, up to
  -- 4.8 tiles off their slots after 20 s, scenario hold; 2 apart held within 0.8, probe density idle.)
  local gap = math.max(2, size + 0.6)
  local side = math.ceil(math.sqrt(n))
  local slots = {}
  for i = 0, side - 1 do
    for j = 0, side - 1 do
      slots[#slots + 1] = {x = pos.x + (i - (side - 1) / 2) * gap, y = pos.y + (j - (side - 1) / 2) * gap}
    end
  end
  table.sort(slots, function(a, b)
    local da, db = (a.x - pos.x) ^ 2 + (a.y - pos.y) ^ 2, (b.x - pos.x) ^ 2 + (b.y - pos.y) ^ 2
    if da ~= db then return da < db end
    if a.x ~= b.x then return a.x < b.x end
    return a.y < b.y
  end)
  local by = {}
  for i, u in ipairs(units) do by[i] = {u = u, d = (u.e.position.x - cx) ^ 2 + (u.e.position.y - cy) ^ 2} end
  table.sort(by, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.u.id < b.u.id end)
  local out, taken = {}, {}
  for _, o in ipairs(by) do
    local wx, wy = pos.x + (o.u.e.position.x - cx), pos.y + (o.u.e.position.y - cy)
    local best, bd
    for k = 1, n do
      if not taken[k] then
        local d = (slots[k].x - wx) ^ 2 + (slots[k].y - wy) ^ 2
        if not bd or d < bd then best, bd = k, d end
      end
    end
    taken[best] = true
    -- (A slot on a building, a derrick under the click, moved to the nearest spot the man can stand: sent onto it, he
    -- stood idle behind the others, the author's play test, 2026-12-05.)
    local sl = slots[best]
    local surf = o.u.e.surface
    if not surf.can_place_entity{name = o.u.e.name, position = sl, force = o.u.e.force} then
      sl = surf.find_non_colliding_position(o.u.e.name, sl, 6, 0.5) or sl
    end
    out[o.u.id] = sl
  end
  return out
end

-- Whether pos lies in e's selection box, widened by m.
local function box_has(e, pos, m)
  local b = e.selection_box
  m = m or 0
  return b ~= nil and pos.x >= b.left_top.x - m and pos.x <= b.right_bottom.x + m and pos.y >= b.left_top.y - m
    and pos.y <= b.right_bottom.y + m
end

-- An enemy of force's that can be hurt: its record, never a hidden twin (out of the player's sight).
local function enemy_rec(e, force)
  local rec = e.valid and e.health and e.destructible and e.force ~= force and e.force.name ~= "neutral"
    and not force.get_friend(e.force) and not force.get_cease_fire(e.force) and registry.rec(registry.id(e) or 0)
  return (rec and not rec.hidden) and rec or nil
end

-- The building under the cursor at pos (a registered building or a garrison's town building or ruin): the one whose
-- selection box holds pos, its picture's roof with its footprint (prototypes/util.lua, roof_top); of two, the one drawn
-- in front, the southern. (A garrison was found by a radius of 0.5 round the click, on the footprint alone, and a click
-- on a town building's roof, drawn 2 to 8 tiles north of its lot, was a move: the author, playing Squatter's Rights,
-- 2026-12-04. Scenario roofclick.) (The search runs from 1 north of pos to 13 south of it: a roof rises at most 8 tiles
-- above a footprint at most 8 deep; a box's sides are its footprint's, so 1 tile either side finds it.)
local function building_under(surface, pos)
  local best
  for _, e in pairs(surface.find_entities_filtered{area = {{pos.x - 1, pos.y - 1}, {pos.x + 1, pos.y + 13}}}) do
    if e.valid and box_has(e, pos) then
      local id = registry.id(e)
      local rec = id and registry.rec(id)
      if (rec and rec.kind == "building") or (command.garrison and command.garrison.seats(e)) then
        if not best or e.position.y > best.position.y
          or (e.position.y == best.position.y and (e.unit_number or 0) < (best.unit_number or 0)) then best = e end
      end
    end
  end
  return best
end

-- A visible enemy unit under the cursor (its selection box, widened by 0.3, holds pos), the nearest: it comes before a
-- building whose roof is drawn behind it (the units' selection_priority over the roofs', prototypes/util.lua).
local function unit_under(surface, pos, force)
  local best, bd
  for _, e in pairs(surface.find_entities_filtered{area = {{pos.x - 1.5, pos.y - 1.5}, {pos.x + 1.5, pos.y + 1.5}}}) do
    local rec = enemy_rec(e, force)
    if rec and rec.kind == "unit" and box_has(e, pos, 0.3) then
      local d = (e.position.x - pos.x) ^ 2 + (e.position.y - pos.y) ^ 2
      if not bd or d < bd then best, bd = rec.id, d end
    end
  end
  return best
end

-- What a right-click at pos is on: an enemy unit under the cursor; else the building under it if an enemy's (a town
-- building held by an enemy's garrison is no record of the registry's: returned as its entity, the second value);
-- else a visible enemy unit or building that can be hurt, the nearest within 1.5 tiles.
local function target_at(surface, pos, force, top)
  local u = unit_under(surface, pos, force)
  if u then return u end
  if top and top.valid then
    local rec = enemy_rec(top, force)
    if rec then return rec.id end
    if command.garrison and command.garrison.seats(top) and top.health and top.destructible and top.force ~= force
      and top.force.name ~= "neutral" and not force.get_friend(top.force) and not force.get_cease_fire(top.force) then
      return nil, top
    end
  end
  local best, bd
  for _, e in pairs(surface.find_entities_filtered{area = {{pos.x - 1.5, pos.y - 1.5}, {pos.x + 1.5, pos.y + 1.5}}}) do
    local rec = enemy_rec(e, force)
    if rec then
      local d = (e.position.x - pos.x) ^ 2 + (e.position.y - pos.y) ^ 2
      if not bd or d < bd then best, bd = rec.id, d end
    end
  end
  return best
end

-- A right-click with producers selected (and no unit): the rally point of each.
local function set_rally(pi, pos)
  local ids = command.buildings(pi)
  local any = false
  for _, id in ipairs(ids) do
    if is_producer(id) then storage.cmd.rally[id] = {x = pos.x, y = pos.y}; any = true end
  end
  if any then command.select_buildings(pi, ids) end
  return any
end

-- An order for the selection at pos: on a derrick not its own, its engineers capture it and the rest move round it;
-- else attack what is there, else move (or attack-move) in formation.
function command.order(pi, pos, attackmove)
  local units = command.live(pi)
  if #units == 0 then
    if set_rally(pi, pos) then return 0, "rally" end
    return 0
  end
  local surface = units[1].e.surface
  local force = force_of(pi)
  -- A right-click on a selected command truck or prospector's wagon deploys it where it stands (C&C's MCV; the author,
  -- 2026-12-05).
  if not attackmove then
    for _, u in ipairs(units) do
      if shared.DEPLOYS[u.base] and box_has(u.e, pos, 0.3) then
        if command.deploy_one(u.id) then return 1, "deploy" end
        local p = game.get_player(pi)
        if p then p.create_local_flying_text{text = {"ert.deploy-no-room"}, create_at_cursor = true} end
        return 0, "deploy"
      end
    end
  end
  -- Harvesters (C&C's): on ore, they harvest there and keep at it; on their own side's refinery, they unload there (and
  -- keep it as theirs). The rest of the selection takes the click as without them. (Before 2026-12-05 a right-click was a
  -- move for a harvester too, and one ordered away never went back to work, the play test.)
  if not attackmove then
    local hv, rest = {}, {}
    for _, u in ipairs(units) do
      if shared.HARVESTERS[registry.rec(u.id).base] then hv[#hv + 1] = u else rest[#rest + 1] = u end
    end
    if #hv > 0 then
      local spec, at
      local top = building_under(surface, pos)
      local trec = top and top.force == force and registry.rec(registry.id(top) or 0)
      if trec and shared.REFINERIES[trec.base] then
        spec, at = {kind = "harvest", dock = trec.id}, top
      else
        for _, o in pairs(surface.find_entities_filtered{type = "resource", position = pos, radius = 1.5}) do
          if o.prototype.resource_category == "basic-solid" then spec, at = {kind = "harvest", at = {x = pos.x, y = pos.y}}, pos; break end
        end
      end
      if spec then
        for _, u in ipairs(hv) do
          local sp = {kind = spec.kind, dock = spec.dock, at = spec.at and {x = spec.at.x, y = spec.at.y}}
          registry.order(u.id, sp)
        end
        local p = game.get_player(pi)
        if p and p.connected then
          rendering.draw_circle{color = {1, 0.85, 0.2}, radius = 1.5, width = 3, filled = false, target = at, surface = surface,
            players = {pi}, time_to_live = 45, draw_on_ground = true}
        end
        if #rest == 0 then return #hv, "harvest" end
        units = rest
        local n = command.order_units(pi, units, pos, attackmove, surface, force)
        return n + #hv, "harvest"
      end
    end
  end
  return command.order_units(pi, units, pos, attackmove, surface, force)
end

-- The order for units (command.order's, after its harvesters took theirs).
function command.order_units(pi, units, pos, attackmove, surface, force)
  -- (Not on an attack-move: its click is ground, even beside a derrick. Before, an attack-move landing within 2 tiles
  -- of an enemy's derrick ordered an attack on it, one way the author's squads may have turned on derricks.)
  local d = not attackmove and derricks.near(pos, 2)
  if d and d.owner ~= force.name then
    local rest, n = {}, 0
    for _, u in ipairs(units) do
      if shared.CAPTURERS[registry.rec(u.id).base] then registry.order(u.id, {kind = "capture", target = d.id}); n = n + 1
      else rest[#rest + 1] = u end
    end
    if n == 0 and d.owner then
      -- No engineer: an enemy's derrick is attacked (the entity is neutral to the engine, so target_at never finds it).
      for _, u in ipairs(units) do registry.order(u.id, {kind = "attack", target = d.id}) end
      return #units, "attack"
    end
    if n > 0 then
      local slots = command.formation(rest, pos)
      for _, u in ipairs(rest) do registry.order(u.id, {kind = attackmove and "attackmove" or "move", pos = slots[u.id], radius = 1}) end
      local p = game.get_player(pi)
      if p and p.connected then
        rendering.draw_circle{color = {1, 0.85, 0.2}, radius = 2.5, width = 3, filled = false, target = d.pos, surface = surface,
          players = {pi}, time_to_live = 45, draw_on_ground = true}
      end
      return #units, "capture"
    end
  end
  -- On one's own carrier with infantry selected: they board it; the rest go beside it.
  local tr = command.transport
  if tr then
    for _, en in pairs(surface.find_entities_filtered{position = pos, radius = 2, force = force, type = "car"}) do
      local cid = registry.id(en)
      local crec = cid and registry.rec(cid)
      if tr.is_carrier(crec) then
        local riders = {}
        for _, u in ipairs(units) do if u.id ~= cid and tr.can_ride(registry.rec(u.id)) then riders[#riders + 1] = u.id end end
        if #riders > 0 then
          tr.board(riders, cid)
          return #riders, "board"
        end
      end
    end
  end
  -- What is under the cursor: an enemy man first, then the building drawn there (its roof or its footprint).
  local foe = unit_under(surface, pos, force)
  local top = not foe and building_under(surface, pos) or nil
  -- On a town building that takes a garrison (free, or one's own) with infantry selected: they go in.
  -- (One's own: `en.force.name == force` set a name against a force, never equal, and more men could not be sent into
  -- a garrison of one's own.)
  local gar = command.garrison
  if gar and top and gar.seats(top) and (top.force.name == "neutral" or top.force == force) then
    local men = {}
    for _, u in ipairs(units) do if gar.can_go(registry.rec(u.id)) then men[#men + 1] = u.id end end
    if #men > 0 then return gar.send(men, top), "garrison" end
  end
  -- On a neutral building with engineers selected (an abandoned one: Squatter's Rights' field office): they take it,
  -- the rest go up beside it. Found by the click on any part of it, indestructible or not (target_at takes enemies
  -- within 1.5 of their middle that can be harmed: the office could not be taken by hand, the author, 2026-12-01).
  local neutrals = (top and top.force.name == "neutral") and {top} or {}
  if not foe then for _, en in pairs(surface.find_entities_filtered{position = pos, force = "neutral"}) do neutrals[#neutrals + 1] = en end end
  for _, en in ipairs(neutrals) do
    local nid = en.valid and registry.id(en)
    local nrec = nid and registry.rec(nid)
    -- (Only when one of them can take it: troopers alone were each sent below a derrick held by their own side, which is
    -- neutral to the engine, and the click went on to a formation of men remade meanwhile, the play test's crash.)
    local can = false
    for _, u in ipairs(units) do if shared.TAKES_BUILDINGS[registry.rec(u.id).base] then can = true end end
    if can and nrec and nrec.kind == "building" and en.type ~= "ammo-turret" and not shared.HEADQUARTERS[nrec.base] then
      for _, u in ipairs(units) do
        if shared.TAKES_BUILDINGS[registry.rec(u.id).base] then registry.order(u.id, {kind = "capture", target = nid})
        else registry.order(u.id, {kind = "move", pos = {x = en.position.x, y = en.position.y + 8}, radius = 4}) end
      end
      return #units, "take"
    end
  end
  -- (tent: a town building held by an enemy's garrison, attacked as an entity: it has no record.)
  local target, tent = target_at(surface, pos, force, top)
  -- On an enemy building with engineers selected: they take it (derricks.take_building), the rest attack it.
  local trec = target and registry.rec(target)
  if trec and trec.kind == "building" then
    local takers = {}
    for _, u in ipairs(units) do if shared.TAKES_BUILDINGS[registry.rec(u.id).base] then takers[#takers + 1] = u end end
    local te = registry.get(target)
    if #takers > 0 and te.type ~= "ammo-turret" and not shared.HEADQUARTERS[trec.base] then
      for _, u in ipairs(units) do
        if shared.TAKES_BUILDINGS[registry.rec(u.id).base] then registry.order(u.id, {kind = "capture", target = target})
        else registry.order(u.id, {kind = "attack", target = target}) end
      end
      return #units, "take"
    end
  end
  local slots = (target or tent) and {} or command.formation(units, pos)
  storage.cmd.seq = storage.cmd.seq + 1
  -- Moving as one: a group walks at its slowest member's pace (CONTROL + G turns it off for the player).
  local cap
  if not (target or tent) and #units > 1 and not (storage.cmd.loose and storage.cmd.loose[pi]) then
    for _, u in ipairs(units) do
      local st = shared.STATS[registry.rec(u.id).base]
      if st and st.speed and (not cap or st.speed < cap) then cap = st.speed end
    end
  end
  local ids = {}
  for _, u in ipairs(units) do
    if target then registry.order(u.id, {kind = "attack", target = target})
    elseif tent then registry.order(u.id, {kind = "attack", entity = tent})
    else registry.order(u.id, {kind = attackmove and "attackmove" or "move", pos = slots[u.id], radius = 1, cap = cap}) end
    ids[#ids + 1] = u.id
  end

  local p = game.get_player(pi)
  if p and p.connected then
    rendering.draw_circle{color = (target or tent) and {1, 0.3, 0.2} or (attackmove and {1, 0.6, 0.2} or {0.4, 0.7, 1}), radius = 1.5,
      width = 3, filled = false, target = target and registry.get(target) or tent or pos, surface = surface, players = {pi},
      time_to_live = 45, draw_on_ground = true}
  end
  return #units, (target or tent) and "attack" or (attackmove and "attackmove" or "move")
end

function command.stop(pi)
  local units = command.live(pi)
  for _, u in ipairs(units) do registry.order(u.id, {kind = "hold"}) end
  return #units
end

-- A double click (two clicks on units of one kind within DOUBLE ticks): every unit of the player's of that kind in its
-- view (C&C's select by kind).
local DOUBLE = 20
function command.select_kind(pi, name, centre, half_w, half_h)
  local p = game.get_player(pi)
  local force = force_of(pi)
  local ids = {}
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "unit" and rec.base == name and rec.e.force == force then
      local q = rec.e.position
      if math.abs(q.x - centre.x) <= half_w and math.abs(q.y - centre.y) <= half_h then ids[#ids + 1] = rec.id end
    end
  end
  command.set(pi, ids)
  return #ids
end

-- A double click on a producer: every building of the player's of its kind in its view, the one clicked the primary.
function command.select_building_kind(pi, name, centre, half_w, half_h)
  local force = force_of(pi)
  local ids = {command.building(pi)}
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "building" and rec.base == name and rec.e.force == force and rec.id ~= ids[1] then
      local q = rec.e.position
      if math.abs(q.x - centre.x) <= half_w and math.abs(q.y - centre.y) <= half_h then ids[#ids + 1] = rec.id end
    end
  end
  command.select_buildings(pi, ids)
  return #ids
end

-- The keys' modes (Q attack-move, G guard): the next click is the order's point, not a selection.
command.MODE_TOOL = {attack = "ert-attack-tool", guard = "ert-guard-tool", strike = "ert-strike-tool", patrol = "ert-patrol-tool",
  sell = "ert-sell-tool", repair = "ert-repair-tool"}
function command.set_mode(pi, mode)
  storage.cmd.mode = storage.cmd.mode or {}
  storage.cmd.mode[pi] = mode
  local p = game.get_player(pi)
  if not (p and p.connected) then return end
  if mode then p.create_local_flying_text{text = {words.key(p.force, "mode-" .. mode)}, create_at_cursor = true} end
  -- The mode's tool in the cursor while armed; the command tool back after.
  local cs = p.cursor_stack
  if cs and not p.cursor_ghost then cs.set_stack{name = mode and command.MODE_TOOL[mode] or "ert-command-tool"} end
end
-- The cursor changed to anything but the armed mode's tool (Escape, a building's ghost): the mode is off.
function command.on_cursor_changed(e)
  local mode = storage.cmd.mode and storage.cmd.mode[e.player_index]
  if not mode then return end
  local p = game.get_player(e.player_index)
  local cs = p and p.cursor_stack
  if not (cs and cs.valid_for_read and cs.name == command.MODE_TOOL[mode]) then storage.cmd.mode[e.player_index] = nil end
end
local function mode_of(pi) return storage.cmd.mode and storage.cmd.mode[pi] end

-- Guard: the selection escorts a unit or building of the player's (its order: walk within GUARD_NEAR of it when it is
-- past GUARD_FAR, each check; its hold does the shooting).
-- (Following from 4: at 6 it trailed a unit of its own pace at 6 to 8, scenario orders2.)
local GUARD_NEAR, GUARD_FAR = 3, 4
function command.guard(pi, target)
  local n = 0
  for _, u in ipairs(command.live(pi)) do
    if u.id ~= target then registry.order(u.id, {kind = "guard", target = target}); n = n + 1 end
  end
  return n
end
function command.guard_tick(recs)
  for _, rec in ipairs(recs) do
    local spec = rec.spec
    if spec and spec.kind == "guard" and rec.e.valid then
      local t = registry.get(spec.target)
      if not t then registry.order(rec.id, {kind = "hold"})
      else
        local p, q = rec.e.position, t.position
        -- (Aimed a second ahead of it, by its last step: aimed where it stood, an escort trailed a walking unit.)
        local last = spec.last or q
        local ahead = {x = q.x + (q.x - last.x) * 2, y = q.y + (q.y - last.y) * 2}
        spec.last = {x = q.x, y = q.y}
        if (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 > GUARD_FAR * GUARD_FAR and rec.mover == "car" then
          -- (A car follows by its driver, to a point a second ahead of the one it guards.)
          if registry.car_go and (not spec.car_at or (spec.car_at.x - ahead.x) ^ 2 + (spec.car_at.y - ahead.y) ^ 2 > 16) then
            spec.car_at = ahead
            registry.car_go(rec, ahead, GUARD_NEAR)
          end
        elseif (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 > GUARD_FAR * GUARD_FAR then
          local c = rec.e.commandable
          c.set_command({type = defines.command.compound, structure_type = defines.compound_command.logical_and, commands = {
            -- (Walking to the unit itself while it walks (destination_entity), to a point a second ahead of it once it
            -- stands: with separation on, escorts sent to a point fell past 12 tiles behind, scenario orders2.)
            (q.x ~= last.x or q.y ~= last.y) and t.type == "unit"
              and {type = defines.command.go_to_location, destination_entity = t, radius = GUARD_NEAR - 1, distraction = defines.distraction.by_enemy}
              or {type = defines.command.go_to_location, destination = {x = ahead.x + (rec.id % 3) - 1, y = ahead.y + 1}, radius = GUARD_NEAR - 1,
              distraction = defines.distraction.by_enemy},
            {type = defines.command.stop, distraction = defines.distraction.by_enemy}}})
        end
      end
    end
  end
end

-- Force-fire (CTRL + right-click): every selected armed unit attacks the entity with health under the cursor, any
-- side's (not one of the selection itself), as an attack order (registry.target: spec.entity). Returns how many.
function command.force_fire(pi, pos)
  local units = command.live(pi)
  if #units == 0 then return 0 end
  local mine = {}
  for _, u in ipairs(units) do mine[u.e.unit_number or 0] = true end
  local s = units[1].e.surface
  local t
  for _, e in pairs(s.find_entities_filtered{position = pos, radius = 1.2}) do
    -- (Only what can be hurt, a wall too (below): a click on what cannot be, a tree, gives no order, the author,
    -- 2026-12-05.)
    if e.valid and e.is_entity_with_health and e.health and not mine[e.unit_number or -1] and e.type ~= "resource"
      and (e.destructible or e.type == "wall")
      and e.name:sub(1, #shared.BLOCKER_PREFIX) ~= shared.BLOCKER_PREFIX then t = e; break end
  end
  if not t then return 0 end
  -- What can fall when fired on (C&C's): a wall too. A mission's walls are made indestructible so that the engine's
  -- pathfinder walks round them, a compound's (missions/compound.lua): force-fired, one was shot and never hurt, the
  -- author, 2026-12-04. Only the one fired on: its neighbours stay as the pathfinder plans by, scenario wallfire.
  local n = 0
  for _, u in ipairs(units) do
    local rec = registry.rec(u.id)
    if rec and not shared.UNARMED[rec.base] then
      if not t.destructible then t.destructible = true end
      registry.order(u.id, {kind = "attack", entity = t, target = registry.id(t)})
      n = n + 1
    end
  end
  return n
end

-- Scatter: each selected unit 5 tiles in a direction of a seeded stream (the same on the same seed).
function command.scatter(pi, rng)
  local n = 0
  for _, u in ipairs(command.live(pi)) do
    local a = rng.float("scatter") * 2 * math.pi
    local p = u.e.position
    registry.order(u.id, {kind = "move", pos = {x = p.x + 5 * math.cos(a), y = p.y + 5 * math.sin(a)}, radius = 0.5})
    n = n + 1
  end
  return n
end

-- Stances (ALT + A aggressive, ALT + G guard, ALT + H hold fire) and patrol (ALT + P, then a click): the selection's.
function command.set_stance(pi, stance)
  local n = 0
  for _, u in ipairs(command.live(pi)) do
    local _, rec = registry.get(u.id)
    if rec then stances.set(rec, stance); n = n + 1 end
  end
  local p = game.get_player(pi)
  if n > 0 and p and p.connected then p.create_local_flying_text{text = {"ert.stance-" .. stance}, create_at_cursor = true} end
  return n
end
function command.patrol(pi, pos)
  local n = 0
  for _, u in ipairs(command.live(pi)) do
    local _, rec = registry.get(u.id)
    if rec then stances.patrol(rec, pos); n = n + 1 end
  end
  return n
end

-- Deploy (ALT + D): each selected deployable becomes its building where it stands (deploy.lua).
function command.deploy_one(id) return deploy.one(id) end
function command.deploy(pi)
  local n = 0
  -- (Dig in, ALT + D's second use: the selection's troopers and rocket troopers dug in, or up if every one is.)
  local dig = command.digin
  if dig then
    local diggers, all_dug = {}, true
    for _, u in ipairs(command.live(pi)) do
      local _, rec = registry.get(u.id)
      if dig.can(rec) then diggers[#diggers + 1] = rec; if not dig.dug(rec) and not rec.dig then all_dug = false end end
    end
    for _, rec in ipairs(diggers) do
      if all_dug then dig.rise(rec.id) else dig.start(rec.id) end
      n = n + 1
    end
  end
  -- (The cursor on one's own garrison: its men set down.)
  local p0 = game.get_player(pi)
  local hov = p0 and p0.selected
  if command.garrison and hov and hov.valid and command.garrison.of(hov) and hov.force == p0.force then
    n = n + command.garrison.unload(hov)
  end
  -- (One's own garrison selected: its men set down, wherever the cursor is.)
  local held = command.held(pi)
  if held then n = n + command.garrison.unload(held) end
  -- (A carrier selected: its passengers set down.)
  if command.transport then
    for _, u in ipairs(command.live(pi)) do
      local _, rec = registry.get(u.id)
      if command.transport.is_carrier(rec) then n = n + command.transport.unload(u.id) end
    end
  end
  for _, u in ipairs(command.live(pi)) do
    local _, rec = registry.get(u.id)
    if rec and shared.DEPLOYS[rec.base] then
      if command.deploy_one(u.id) then n = n + 1
      else
        local p = game.get_player(pi)
        if p then p.create_local_flying_text{text = {"ert.deploy-no-room"}, create_at_cursor = true} end
      end
    end
  end
  return n
end

-- Moving as one, on or off (CONTROL + G): returns whether it is now on.
function command.toggle_group_pace(pi)
  storage.cmd.loose = storage.cmd.loose or {}
  storage.cmd.loose[pi] = not storage.cmd.loose[pi] or nil
  return not storage.cmd.loose[pi]
end

-- Retreat (R; the mechanics consult's item 4): each selected unit to the nearest building of its side that mends its
-- kind, on a move (it ignores enemies on the way: a move's distraction is none). One with no such building stays.
function command.retreat(pi)
  local n = 0
  for _, u in ipairs(command.live(pi)) do
    local _, rec = registry.get(u.id)
    local kind = rec and upkeep.mend_kind(rec)
    if kind then
      local best, bd
      local p = u.e.position
      for _, b in ipairs(upkeep.menders(u.e.force.name, kind)) do
        local q = b.e.position
        local d = (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2
        if not bd or d < bd then best, bd = b, d end
      end
      if best then
        -- (To the building's side toward the unit, 5 tiles off its middle: its door, not its roof.)
        local q = best.e.position
        local dl = math.max(0.1, math.sqrt(bd))
        registry.order(u.id, {kind = "move", pos = {x = q.x + (p.x - q.x) / dl * 6, y = q.y + (p.y - q.y) / dl * 6}, radius = 3})
        n = n + 1
      end
    end
  end
  return n
end

-- Waypoints (ALT + right-click): each selected unit's queue (rec.queue) gets the point, in formation; a unit standing
-- with nothing queued sets off now. command.waypoint_tick takes the next once a unit stands at its point.
function command.waypoint(pi, pos, attackmove)
  local units = command.live(pi)
  local slots = command.formation(units, pos)
  for _, u in ipairs(units) do
    local rec = registry.rec(u.id)
    local spec = {kind = attackmove and "attackmove" or "move", pos = slots[u.id], radius = 1}
    rec.queue = rec.queue or {}
    local walking = rec.spec and (rec.spec.kind == "move" or rec.spec.kind == "attackmove") and rec.spec.pos and
      ((u.e.position.x - rec.spec.pos.x) ^ 2 + (u.e.position.y - rec.spec.pos.y) ^ 2 > 4)
    if walking then rec.queue[#rec.queue + 1] = spec else local q = rec.queue; registry.order(u.id, spec); rec.queue = q end
  end
  return #units
end
function command.waypoint_tick(recs)
  for _, rec in ipairs(recs) do
    local q = rec.queue
    if q and #q > 0 and rec.e.valid and rec.spec and rec.spec.pos then
      local p = rec.e.position
      local c = rec.e.commandable
      if (p.x - rec.spec.pos.x) ^ 2 + (p.y - rec.spec.pos.y) ^ 2 <= 6.25 and not (c and c.distraction_command) then
        local nxt = table.remove(q, 1)
        registry.order(rec.id, nxt)
        rec.queue = q
      end
    end
  end
end

-- T: every unit of the player's of the selected kinds within its view.
function command.select_kinds(pi)
  local kinds = {}
  for _, u in ipairs(command.live(pi)) do kinds[registry.rec(u.id).base] = true end
  local p = game.get_player(pi)
  local res, z = p.display_resolution, p.zoom
  local hw, hh = res.width / 64 / z, res.height / 64 / z
  local force = force_of(pi)
  local ids = {}
  for _, rec in ipairs(registry.each()) do
    local q = rec.e.position
    if rec.kind == "unit" and kinds[rec.base] and rec.e.force == force and math.abs(q.x - p.position.x) <= hw and math.abs(q.y - p.position.y) <= hh then
      ids[#ids + 1] = rec.id
    end
  end
  command.set(pi, ids)
  return #ids
end

-- Events (control.lua).
function command.on_selected_area(e, add)
  local tool = false
  for _, t in pairs(command.MODE_TOOL) do if e.item == t then tool = true end end
  if e.item ~= "ert-command-tool" and not tool then return end
  -- A mode's click: the order at its point (its own tool's click, or the command tool's zero-area one in the tests).
  local mode = mode_of(e.player_index)
  local a0 = e.area
  if mode and (tool or ((a0.right_bottom.x - a0.left_top.x) < 1 and (a0.right_bottom.y - a0.left_top.y) < 1)) then
    command.set_mode(e.player_index, nil)
    local pos = {x = (a0.left_top.x + a0.right_bottom.x) / 2, y = (a0.left_top.y + a0.right_bottom.y) / 2}
    if mode == "strike" then
      if command.on_strike then command.on_strike(e.player_index, pos) end
    elseif mode == "sell" or mode == "repair" then
      -- (Each click a building, the mode kept: C&C's sell and repair cursors, off with Escape.)
      local force = force_of(e.player_index)
      for _, en in pairs(e.entities) do
        local id = en.valid and en.force == force and registry.id(en)
        local rec = id and registry.rec(id)
        if rec and rec.kind == "building" and command.on_tool then command.on_tool(e.player_index, mode, id); break end
      end
      command.set_mode(e.player_index, mode)
    elseif mode == "patrol" then
      if command.patrol(e.player_index, pos) > 0 then command.ack(e.player_index, "attack") end
    elseif mode == "attack" then
      local n = command.order(e.player_index, pos, true)
      if n and n > 0 then command.ack(e.player_index, "attack") end
    elseif mode == "guard" then
      local force = force_of(e.player_index)
      for _, en in pairs(e.entities) do
        local id = en.valid and en.force == force and registry.id(en)
        if id then command.guard(e.player_index, id); break end
      end
    end
    return
  end
  local a = e.area
  local click = (a.right_bottom.x - a.left_top.x) < 1 and (a.right_bottom.y - a.left_top.y) < 1
  local n = command.select(e.player_index, e.entities, add, click)
  if n and n > 0 then command.ack(e.player_index, "select") end
  local one
  for _, en in pairs(e.entities) do if en.valid and en.type == "unit" and registry.id(en) then one = registry.rec(registry.id(en)).base; break end end
  -- (No unit clicked: a producer clicked, its double click every one of its kind on screen.)
  local bld
  if not one and n == 0 then
    local bid = command.building(e.player_index)
    local brec = bid and registry.rec(bid)
    if brec and producer_tab(brec.base) then bld = brec.base end
  end
  storage.cmd.last_click = storage.cmd.last_click or {}
  local last = storage.cmd.last_click[e.player_index]
  if click and (one or bld) and not add then
    local key = one or ("building:" .. bld)
    if last and last.name == key and e.tick - last.tick <= DOUBLE then
      local p = game.get_player(e.player_index)
      local res, z = p.display_resolution, p.zoom
      if one then command.select_kind(e.player_index, one, p.position, res.width / 64 / z, res.height / 64 / z)
      else command.select_building_kind(e.player_index, bld, p.position, res.width / 64 / z, res.height / 64 / z) end
      storage.cmd.last_click[e.player_index] = nil
      return
    end
    storage.cmd.last_click[e.player_index] = {name = key, tick = e.tick}
  end
end
command.devlog = nil   -- set by control.lua (scripts/devlog.lua)
-- A unit's answer to its player (shared.ACKS), at most one each ACK_GAP seconds; only the player hears it.
function command.ack(pi, kind)
  storage.cmd.acked = storage.cmd.acked or {}
  local last = storage.cmd.acked[pi]
  if last and game.tick - last < shared.ACK_GAP * 60 then return false end
  storage.cmd.acked[pi] = game.tick
  -- In the voice of the selection's most numerous kind of unit (shared.VOICE_OF; the trooper's set is the plain one).
  local n, voice = {}, nil
  for _, u in ipairs(command.live(pi)) do
    local _, rec = registry.get(u.id)
    local v = rec and shared.VOICE_OF[rec.base]
    if v then n[v] = (n[v] or 0) + 1; if not voice or n[v] > n[voice] then voice = v end end
  end
  local path = (voice and voice ~= "trooper") and ("ert-ack-" .. voice .. "-" .. kind) or ("ert-ack-" .. kind)
  local p = game.get_player(pi)
  if p and p.connected then p.play_sound{path = path} end
  storage.cmd.ack_kind = storage.cmd.ack_kind or {}
  storage.cmd.ack_kind[pi] = kind
  storage.cmd.ack_voice = storage.cmd.ack_voice or {}
  storage.cmd.ack_voice[pi] = voice or "trooper"
  return true
end

function command.on_order(e, attackmove)
  -- (A right-click over the GUI is not one on the ground behind it: the radar takes its own, sidebar.radar_click.)
  if e.in_gui then return end
  -- (In attack-move mode a right-click is the attack-move too.)
  if mode_of(e.player_index) == "attack" then attackmove = true; command.set_mode(e.player_index, nil) end
  local n, kind = command.order(e.player_index, e.cursor_position, attackmove)
  if n and n > 0 then command.ack(e.player_index, (attackmove or kind == "attack") and "attack" or "move") end
  if command.devlog then command.devlog.order(e, attackmove and "attack-move" or "order", n, kind) end
end

return command
