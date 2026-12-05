-- Garrisons (Red Alert 2's and Generals'; the author, 2026-11-29): a town's building of shared.GARRISON.seats takes
-- infantry of one side. A right-click on it with infantry selected sends them ("garrison"); within reach they go in
-- (their records kept, their entities gone) and the building is their side's. Each man inside fires his own weapon from
-- it, his range plus shared.GARRISON.bonus, on his own cooldown. The building takes the hits: when it falls they come
-- out at shared.GARRISON.survive of their health. A clearer's hit on it (a flame trooper's, a sapper's:
-- shared.GARRISON.clear) kills everyone inside, and it is neutral again. ALT + D with the cursor on one's own garrison,
-- or with it selected, sets them down round it; its card lets them out one by one or all (cards.lua). They count
-- against the cap (production.headcount).
--   storage.garrisons[unit_number] = {e, force, men = {{base, health (a share), rank, next}}}
local shared = require("shared")
local registry = require("scripts.registry")
local fog = require("scripts.fog")
local vet = require("scripts.veterancy")
local sight = require("scripts.sight")

local garrison = {}
local G = shared.GARRISON
local REACH = 2.5   -- tiles past the building's edge at which a man goes in

local function all() storage.garrisons = storage.garrisons or {}; return storage.garrisons end
function garrison.seats(e) return e and e.valid and G.seats[e.name] end
function garrison.of(e) return e and e.valid and e.unit_number and all()[e.unit_number] end
function garrison.men(e) local g = garrison.of(e); return g and g.men or {} end
local function half(e) local b = e.prototype.collision_box; return math.max(b.right_bottom.x, b.right_bottom.y) end
local function can_go(rec)
  local st = rec and shared.STATS[rec.base]
  return rec and rec.kind == "unit" and rec.mover ~= "car" and st and st.armour == "infantry" and not shared.AIR[rec.base]
end
garrison.can_go = can_go

-- Infantry sent to a building; how many.
function garrison.send(ids, e)
  local n = 0
  for _, id in ipairs(ids) do
    local _, rec = registry.get(id)
    if can_go(rec) then
      registry.order(id, {kind = "garrison", pos = {x = e.position.x, y = e.position.y}, radius = half(e) + 1, unit = e.unit_number})
      n = n + 1
    end
  end
  return n
end

-- The men set down round it, holding; at `share` of their health (a fall) or whole.
-- Its count on its front, "3/6", for its own side alone (enemies see a held building, not how many hold it). (Over its
-- north edge it stood 3 tiles above the building's foot, off the screen where the player looked.) Occupied, shown more
-- plainly (the author, 2026-12-01; Red Alert 2 drew a pip a man over a held building): its own side a row of pips under
-- the count, a seat each, green for each man in it; its enemies, while it stands in their sight, its footprint outlined
-- in red and "Garrisoned" under it (still not how many). g.marks: the drawings; g.seen: the enemy forces it is drawn
-- for (garrison.refresh, each second).
local PIP, PIP_GAP = 0.42, 0.14
local function clear_marks(g)
  if g.mark and g.mark.valid then g.mark.destroy() end
  for _, o in ipairs(g.marks or {}) do if o.valid then o.destroy() end end
  g.mark, g.marks = nil, {}
end
local function enemies_seeing(g)
  local out = {}
  local p = g.e.position
  for _, f in pairs(game.forces) do
    if f ~= g.e.force and f.name ~= "neutral" and g.e.force.is_enemy(f) and sight.visible(f.name, p.x, p.y) then out[#out + 1] = f end
  end
  return out
end
local function mark(g)
  clear_marks(g)
  if not (g.e.valid and #g.men > 0) then return end
  local e, s = g.e, g.e.surface
  local b = e.prototype.collision_box
  local seats = garrison.seats(e) or #g.men
  g.mark = rendering.draw_text{text = #g.men .. "/" .. seats, surface = s,
    target = {entity = e, offset = {0, b.right_bottom.y - 0.9}}, color = {0.95, 0.9, 0.5}, scale = 1.6, alignment = "center",
    forces = {e.force}, scale_with_zoom = false}
  local w = seats * PIP + (seats - 1) * PIP_GAP
  local y = b.right_bottom.y + 0.05
  for i = 1, seats do
    local x0 = -w / 2 + (i - 1) * (PIP + PIP_GAP)
    local full = i <= #g.men
    g.marks[#g.marks + 1] = rendering.draw_rectangle{color = full and {0.3, 0.9, 0.35, 1} or {0.05, 0.05, 0.05, 0.8}, filled = true, surface = s,
      left_top = {entity = e, offset = {x0, y}}, right_bottom = {entity = e, offset = {x0 + PIP, y + PIP}}, forces = {e.force}}
  end
  local seen = enemies_seeing(g)
  g.seen = {}
  for _, f in ipairs(seen) do g.seen[f.name] = true end
  g.marks[#g.marks + 1] = rendering.draw_rectangle{color = {1, 0.3, 0.25, 0.9}, filled = false, width = 3, surface = s,
    left_top = {entity = e, offset = {b.left_top.x - 0.3, b.left_top.y - 0.3}}, right_bottom = {entity = e, offset = {b.right_bottom.x + 0.3, b.right_bottom.y + 0.3}},
    forces = seen, visible = #seen > 0}
  g.marks[#g.marks + 1] = rendering.draw_text{text = {"ert.garrisoned"}, surface = s, target = {entity = e, offset = {0, b.right_bottom.y + 0.5}},
    color = {1, 0.45, 0.4}, scale = 1.2, alignment = "center", forces = seen, visible = #seen > 0, scale_with_zoom = false}
end
garrison.mark = mark
-- Each second: the enemy outline and its words for the enemies that see the building now.
local function refresh(g)
  if not (g.e.valid and #g.men > 0) then return end
  local now = enemies_seeing(g)
  local same = true
  local n = 0
  for _, f in ipairs(now) do n = n + 1; if not (g.seen and g.seen[f.name]) then same = false end end
  for _ in pairs(g.seen or {}) do n = n - 1 end
  if same and n == 0 then return end
  mark(g)
end

-- (only: the indices in g.men of the men to set down, every man when nil. Those set down leave g.men.)
local function set_down(g, share, only)
  local e = g.e
  local s, p, r = e.surface, e.position, half(e) + 1.2
  local n = 0
  local pick
  if only then pick = {}; for _, i in ipairs(only) do pick[i] = true end end
  for i, m in ipairs(g.men) do
    local a = i * 2.399
    local at = (not pick or pick[i]) and s.find_non_colliding_position(m.base, {p.x + math.cos(a) * r, p.y + math.sin(a) * r}, 8, 0.5)
    if at then
      local u = s.create_entity{name = fog.born_as(g.force, m.base, at), position = at, force = g.force}
      if u then
        local id = registry.add(u)
        u.health = math.max(1, u.max_health * m.health * (share or 1))
        local _, rec = registry.get(id)
        if rec and m.rank and m.rank > 0 then vet.set(rec, m.rank) end
        registry.order(id, {kind = "hold"})
        n = n + 1
      end
    end
  end
  if pick then
    local keep = {}
    for i, m in ipairs(g.men) do if not pick[i] then keep[#keep + 1] = m end end
    g.men = keep
  else
    g.men = {}
  end
  mark(g)
  return n
end
local function empty(g)
  clear_marks(g)
  if g.e.valid then g.e.force = "neutral" end
  all()[g.unit] = nil
  if garrison.on_emptied and g.e.valid then garrison.on_emptied(g.e) end
end

function garrison.unload(e)
  local g = garrison.of(e)
  if not g then return 0 end
  local n = set_down(g)
  empty(g)
  return n
end

-- One man of a kind set down (the building's card, his icon clicked: the author's play test, 2026-12-05); the last out
-- leaves it empty and neutral. How many came out (0 or 1).
function garrison.let_out(e, base)
  local g = garrison.of(e)
  if not g then return 0 end
  local at
  for i, m in ipairs(g.men) do if m.base == base then at = i; break end end
  if not at then return 0 end
  local n = set_down(g, nil, {at})
  if #g.men == 0 then empty(g) end
  return n
end
-- The men inside by kind, in kind order: {{base, count}} (the building's card).
function garrison.by_kind(e)
  local n, out = {}, {}
  for _, m in ipairs(garrison.men(e)) do
    if not n[m.base] then n[m.base] = {base = m.base, count = 0}; out[#out + 1] = n[m.base] end
    n[m.base].count = n[m.base].count + 1
  end
  table.sort(out, function(a, b) return a.base < b.base end)
  return out
end

-- Its fall: the men out, hurt.
function garrison.on_died(ev)
  local e = ev.entity
  local g = e.valid and e.unit_number and all()[e.unit_number]
  if g then set_down(g, G.survive); all()[g.unit] = nil end
end

-- A clearer's hit: everyone inside dies (Red Alert 2's flame troopers and Desolators, Generals' Toxin tractors).
function garrison.on_damaged(ev)
  local e = ev.entity
  local g = e.valid and e.unit_number and all()[e.unit_number]
  if not (g and #g.men > 0) then return end
  local c = ev.cause
  local cid = c and c.valid and registry.id(c)
  local crec = cid and registry.rec(cid)
  -- A clearer's hit reaches every man inside, its damage against infantry each (the flame through the windows, the
  -- charge through the walls); the dead are taken off, the rest fight on. (It killed them all at once until 2026-11-30,
  -- the author)
  if crec and G.clear[crec.base] and c.force ~= e.force then
    local st = shared.STATS[crec.base]
    local wh = st and st.warhead and shared.WARHEAD[st.warhead]
    local hit = (st and st.damage or 0) * (st and st.pellets or 1) * (wh and wh.infantry or 1)
    local keep, dead = {}, 0
    for _, m in ipairs(g.men) do
      local mx = (shared.STATS[m.base] or {}).health or 100
      m.health = m.health - hit / mx
      if m.health > 0 then keep[#keep + 1] = m else dead = dead + 1 end
    end
    g.men = keep
    if #keep == 0 then
      empty(g)
      if garrison.on_cleared then garrison.on_cleared(e, dead, c.force.name) end
    elseif dead > 0 then
      mark(g)
    end
  end
end
garrison.on_cleared = nil
garrison.on_emptied = nil   -- set by control.lua: those attacking the building stand down

-- A target for a man's weapon from the building: the nearest enemy unit or building within his reach of its edge.
local function target_for(g, st)
  local e = g.e
  local reach = st.range + G.bonus + half(e)
  local best, bd
  for _, t in pairs(e.surface.find_entities_filtered{position = e.position, radius = reach, force = g.enemies}) do
    if t.valid and t.is_entity_with_health and t.health and t.health > 0 then
      local trec = registry.rec(registry.id(t) or -1)
      local air = trec and shared.AIR[trec.base]
      -- (A town building an enemy's men hold is a target too, as a building: it has no record, and two garrisons sat
      -- side by side without a shot, the author's play test, 2026-12-05)
      local held = not trec and t.unit_number and storage.garrisons and storage.garrisons[t.unit_number] ~= nil
      if (trec and not (air and shared.GROUND_ONLY[st.base])) or held then
        local d = (t.position.x - e.position.x) ^ 2 + (t.position.y - e.position.y) ^ 2 + ((trec and trec.kind == "unit") and 0 or 400)
        if not bd or d < bd then best, bd = t, d end
      end
    end
  end
  return best
end

-- Men firing from a building or a vehicle (a garrison's; transport.lua's fire-out carriers): each his own weapon on
-- his cooldown, his range plus `bonus` from its edge, at the nearest enemy unit before a building.
function garrison.fire_from(e, men, tick, bonus)
  local g = {e = e}
  local enemies = {}
  for _, f in pairs(game.forces) do if f.name ~= "neutral" and e.force.is_enemy(f) then enemies[#enemies + 1] = f end end
  g.enemies = enemies
  for _, m in ipairs(men) do
    local st = shared.STATS[m.base]
    if st and st.warhead and tick >= (m.next or 0) then
      local t = target_for(g, {range = st.range + (bonus or 0) - G.bonus, base = m.base})
      if t then
        m.next = tick + math.floor(st.cooldown * 60 + 0.5)
        local s, tp, ep = e.surface, t.position, e.position
        local dx, dy = tp.x - ep.x, tp.y - ep.y
        local dl = math.max(0.1, math.sqrt(dx * dx + dy * dy))
        local mz = {x = ep.x + dx / dl * half(e), y = ep.y + dy / dl * half(e)}
        s.create_entity{name = "explosion-gunshot", position = mz, target = t}
        if shared.HIT[st.warhead] then s.create_entity{name = shared.HIT[st.warhead], position = tp} end
        local dmg = st.damage * (st.pellets or 1)
        t.damage(dmg, e.force, "ert-" .. st.warhead, e)
        if st.splash then
          for _, x in pairs(s.find_entities_filtered{position = tp, radius = st.splash, force = enemies}) do
            if x.valid and x ~= t and x.is_entity_with_health and x.health then x.damage(dmg, e.force, "ert-" .. st.warhead, e) end
          end
        end
      end
    end
  end
end

-- Each 15 ticks: men sent and near enough go in; each man inside fires on his cooldown.
function garrison.tick(tick)
  if tick % 15 ~= 11 then return end
  local gs = all()
  for _, rec in ipairs(registry.each()) do
    local spec = rec.spec
    if spec and spec.kind == "garrison" and rec.e.valid then
      local e
      for _, x in pairs(rec.e.surface.find_entities_filtered{position = spec.pos, radius = 0.5}) do if x.unit_number == spec.unit then e = x end end
      local g = e and gs[e.unit_number]
      local mine = e and (e.force.name == "neutral" or e.force == rec.e.force)
      if not (e and garrison.seats(e) and mine) or (g and #g.men >= garrison.seats(e)) then
        registry.order(rec.id, {kind = "hold"})
      else
        local p, q = rec.e.position, e.position
        local r = half(e) + REACH
        if (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 <= r * r then
          if not g then
            g = {e = e, unit = e.unit_number, force = rec.e.force.name, men = {}}
            gs[e.unit_number] = g
            e.force = rec.e.force
          end
          g.men[#g.men + 1] = {base = rec.base, health = rec.e.health / rec.e.max_health, rank = rec.vet and rec.vet.rank or 0, next = 0}
          mark(g)
          local ent = rec.e
          registry.forget_id(rec.id)
          ent.destroy()
        end
      end
    end
  end
  for unit, g in pairs(gs) do
    if not g.e.valid then gs[unit] = nil
    elseif #g.men > 0 then
      garrison.fire_from(g.e, g.men, tick, G.bonus)
      if tick % 60 == 11 then refresh(g) end
    end
  end
end

-- Men inside a side's garrisons (the cap counts them).
function garrison.riders(force)
  local n = 0
  for _, g in pairs(all()) do if g.force == force then n = n + #g.men end end
  return n
end

return garrison
