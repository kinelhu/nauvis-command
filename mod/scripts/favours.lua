-- Favours (the author, 2026-12-03: the promotions replaced by a branching tree for every faction; Generals' generals'
-- points). A side's kills, priced as veterancy prices them, raise its rank at each of shared.FAVOURS.ranks credits
-- killed (rank 1 at the start); each rank gives a point, and a point buys one favour of its faction's tree, a tier open
-- from its rank (shared.FAVOURS.tier_rank). An active favour bought stands on the favours bar on its own clock, ready
-- at once; a passive one (seasoned hands) works from then on. What each does: shared.FAVOURS' comments, and DESIGN.md's
-- "Favours".
--   storage.favours[force] = {killed (credits), rank, points (unspent), owned = {[key] = true}, used = {[key] = tick},
--     mends = {{x, y, until_}}}
--   storage.favour_fx = {planes, stickers, moon, toxins, caveins, emps, offs, dusts, runs = {...}}
--   storage.blinds (sight.lua's): the smoke screens and dust storms
local shared = require("shared")
local rules = require("scripts.rules")
local registry = require("scripts.registry")
local treefire = require("scripts.treefire")
local sight = require("scripts.sight")
local powers = require("scripts.powers")
local vet = require("scripts.veterancy")
local fog = require("scripts.fog")
local crates = require("scripts.crates")
local modifiers = require("scripts.modifiers")
local landing = require("scripts.landing")

local favours = {}
local F = shared.FAVOURS
local V = shared.VETERANCY

-- Hooks set by control.lua: a rank reached (EVA's line), a landing (EVA's), a favour used (the after-action trace),
-- the cap's headcount, its side's headquarters (where its planes come from).
favours.on_rank = nil
favours.on_drop = nil
favours.on_used = nil
favours.headcount = nil
favours.home = nil
favours.on_ready = nil       -- a favour's clock run out (EVA's "Favour ready."; the bar's flash)
favours.on_sabotaged = nil   -- a side's building sabotaged (EVA's line to its owner)

local function of(force)
  storage.favours = storage.favours or {}
  local p = storage.favours[force]
  if not p then p = {killed = 0, rank = 1, points = 1, owned = {}, used = {}, mends = {}}; storage.favours[force] = p end
  return p
end
favours.of = of

local function fx()
  storage.favour_fx = storage.favour_fx or {}
  local X = storage.favour_fx
  for _, k in ipairs({"planes", "stickers", "moon", "toxins", "caveins", "emps", "offs", "drones", "runs", "chutes", "later", "plumes"}) do X[k] = X[k] or {} end
  return X
end

-- Its side's tree (by its faction), tier by tier.
function favours.tree(force)
  return F.of[storage.faction and storage.faction[force] or "engineer"] or F.of.engineer
end
-- A favour's tier in its side's tree, or nil.
function favours.tier_of(force, key)
  for t, keys in ipairs(favours.tree(force)) do
    for _, k in ipairs(keys) do if k == key then return t end end
  end
end

-- A death: its killer's side tallies what it cost; past a rank's mark, the rank and its point.
function favours.on_died(e)
  local en = e.entity
  if not (e.force and en.valid) or e.force == en.force then return end
  local id = registry.id(en)
  local r = id and registry.rec(id)
  local worth = r and vet.price(r.base) or 0
  if worth <= 0 then return end
  local force = e.force.name
  local p = of(force)
  p.killed = p.killed + worth
  favours.rank_up(force)
end
-- Ranks reached by the side's tally, each a point.
function favours.rank_up(force)
  -- (A skirmish's rules may keep the favours out: no rank, no point, the button hidden; scripts/rules.lua.)
  if not rules.on("favours") then return end
  local p = of(force)
  while p.rank < #F.ranks and p.killed >= F.ranks[p.rank + 1] do
    p.rank, p.points = p.rank + 1, p.points + 1
    if favours.on_rank then favours.on_rank(force, p.rank) end
  end
end

-- The state of one favour for a side: "owned", "buy" (can be bought now), "rank" (its tier not open yet), "points"
-- (open, no point to spend), "soon" (not built yet).
function favours.state(force, key)
  local p = of(force)
  if p.owned[key] then return "owned" end
  if not F.built[key] then return "soon" end
  local t = favours.tier_of(force, key)
  if not t then return "none" end
  if p.rank < F.tier_rank[t] then return "rank" end
  if p.points <= 0 then return "points" end
  return "buy"
end

function favours.buy(force, key)
  if not rules.on("favours") or favours.state(force, key) ~= "buy" then return false end
  local p = of(force)
  p.owned[key], p.points = true, p.points - 1
  -- (Ready at once: a favour that waits its first clock reads as nothing.)
  if F.active[key] then
    p.used[key] = game.tick - F[key].every * 60
    -- (Marked ready now, so the clock's pass says nothing: EVA's line is for a clock run out, not a purchase. Found
    -- 2026-12-05 when a test bought the gun run and kept it: the line came a second after.)
    p.ready_at = p.ready_at or {}
    p.ready_at[key] = game.tick
  end
  return true
end
function favours.has(force, key) return of(force).owned[key] == true end

-- Seconds until an owned active favour is ready (0: ready), nil if not owned or passive.
function favours.wait(force, key)
  local p = of(force)
  if not (p.owned[key] and F.active[key]) then return nil end
  return math.max(0, math.ceil(F[key].every - (game.tick - (p.used[key] or 0)) / 60))
end

-- The units of a side within R of a point (registry's), the infantry alone if asked.
local function own_within(force, pos, r, infantry)
  local out, r2 = {}, r * r
  for _, rec in ipairs(registry.each()) do
    local e = rec.e
    if rec.kind == "unit" and e.valid and e.force.name == force and (e.position.x - pos.x) ^ 2 + (e.position.y - pos.y) ^ 2 <= r2 then
      if not infantry or modifiers.class_of(rec) == "infantry" then out[#out + 1] = rec end
    end
  end
  return out
end

-- A sticker on a unit while its time runs, put back on whatever entity carries the unit after a swap (a fog twin, a
-- standing form), taken off when its time is up.
local function stick(rec, name, ticks)
  local e = rec.e
  if not e.valid then return end
  e.surface.create_entity{name = name, position = e.position, target = e}
  table.insert(fx().stickers, {id = rec.id, name = name, until_ = game.tick + ticks})
end

-- Men put down round a point (the airlift's and the ambush's), inside the cap; returns how many.
local function land(force, pos, units, look, exact)
  local s = game.surfaces.nauvis
  local room = rules.cap() - (favours.headcount and favours.headcount(force) or 0)
  local n, k, used = 0, 0, 0
  for _, u in ipairs(units) do
    for _ = 1, u[2] do
      if used + shared.supply_of(u[1]) > room then break end
      k = k + 1
      local a = k * 2.399
      local want = exact and pos or {pos.x + math.cos(a) * 1.8, pos.y + math.sin(a) * 1.8}
      -- (Never in a building's picture, in water or on a cliff: the nearest free spot, landing.lua's; the engine's own
      -- search, which knows footprints alone, only where none is near.)
      local at = exact and landing.free(s, want, u[1]) and want or landing.spots(s, {x = want.x or want[1], y = want.y or want[2]}, 1, u[1])[1]
        or s.find_non_colliding_position(u[1], want, 6, 0.5)
      if at then
        local e = s.create_entity{name = fog.born_as(force, u[1], at), position = at, force = force}
        if e then
          local id = registry.add(e)
          registry.order(id, {kind = "hold"})
          n, used = n + 1, used + shared.supply_of(u[1])
        end
      end
    end
  end
  if look then s.create_entity{name = look, position = pos} end
  if n > 0 and favours.on_drop then favours.on_drop(force, pos, n) end
  return n
end

-- A plane over a point: from its side's headquarters' way, BEFORE short of it to PAST beyond, its shadow drawn for all
-- (tools/plane_kit.py's silhouette, turned its way).
local function shadow(kind, at, o)
  local P = F.plane
  local sc = P[kind].span * 32 / 512
  return {rendering.draw_sprite{sprite = "ert-plane-" .. kind, target = at, orientation = o, x_scale = sc, y_scale = sc,
    tint = {0, 0, 0, 0}, surface = game.surfaces.nauvis, render_layer = "lower-object-above-shadow"}}
end
-- A shadow moved, its darkness faded in over its first FADE tiles and out over its last (d of total along its path).
local function fly(shapes, x, y, d, total)
  local P = F.plane
  local k = math.max(0, math.min(1, d / P.fade, (total - d) / P.fade)) * P.dark
  for _, o in ipairs(shapes) do if o.valid then o.target = {x + 2.5, y + 1.5}; o.color = {0, 0, 0, k} end end
end

-- The parachutes (Fable's sheets): a man or a crate swaying under its canopy, falling from HIGH to the ground over FALL
-- s, its shadow sliding in under it as it nears the ground; on touching down the real man (or crate) put down where its
-- feet were, the canopy collapsing beside him, then fading.
--   fx().chutes = {{force, x, y, t0, what = unit name | "crate", objs, landed}}
local function chute(force, x, y, what, wait, mark)
  local C = F.chute
  local s = game.surfaces.nauvis
  local kind = what == "crate" and "crate" or "man"
  local col = game.forces[force] and game.forces[force].color or {1, 1, 1}
  local function anim(layer, tint, rl)
    return rendering.draw_animation{animation = "ert-chute-" .. kind .. "-" .. layer, target = {x, y - C.high}, surface = s,
      tint = tint, render_layer = rl, visible = false}
  end
  table.insert(fx().chutes, {force = force, x = x, y = y, what = what, t0 = game.tick + (wait or 0), mark = mark,
    objs = {body = anim("body", nil, "air-object"), team = anim("team", {col.r, col.g, col.b, 1}, "air-object"),
      shadow = anim("shadow", {0.5, 0.5, 0.5, 0.5}, "lower-object-above-shadow")}})
end

local function plane(force, pos, kind, way)
  local P = F.flyover
  local h = favours.home and favours.home(force)
  local dx, dy = h and (pos.x - h.x) or 1, h and (pos.y - h.y) or 0
  -- (Its way chosen, the flyover's aimed strip: from pos toward way.)
  if way then dx, dy = way.x - pos.x, way.y - pos.y end
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 1 then dx, dy, d = 1, 0, 1 end
  dx, dy = dx / d, dy / d
  local before, total = P.before, P.before + P.past
  if kind == "flyover" then
    -- (Its line across the whole map: from 10 tiles past the edge behind the point to 10 past the edge ahead.)
    local half = (storage.mission and storage.mission.half) or shared.MINIMAP.half
    local t0, t1 = -1e9, 1e9
    for _, ax in ipairs({{pos.x, dx}, {pos.y, dy}}) do
      if math.abs(ax[2]) > 1e-6 then
        local a, b = (-half - ax[1]) / ax[2], (half - ax[1]) / ax[2]
        t0, t1 = math.max(t0, math.min(a, b)), math.min(t1, math.max(a, b))
      end
    end
    before, total = -t0 + 10, t1 - t0 + 20
  end
  local from = {x = pos.x - dx * before, y = pos.y - dy * before}
  local o = (math.atan2(dx, -dy) / (2 * math.pi)) % 1
  local shapes = shadow(kind == "flyover" and "recon" or "transport", from, o)
  table.insert(fx().planes, {force = force, kind = kind, x = pos.x, y = pos.y, from = from, dx = dx, dy = dy, t0 = game.tick,
    shapes = shapes, seen_to = 0, dropped = false, before = before, total = total})
end

-- The landing's spots for the plane just sent (its last), one a man or crate of units ({{name, count}}), the nearest
-- free ones round pos (landing.lua), each marked for its side until it touches down.
local function landing_spots(force, pos, units)
  local n = 0
  for _, u in ipairs(units) do n = n + u[2] end
  local s = game.surfaces.nauvis
  local spots = landing.spots(s, pos, n, units[1][1])
  for _, sp in ipairs(spots) do sp.mark = landing.mark(s, force, {sp.x, sp.y}) end
  local pl = fx().planes[#fx().planes]
  if pl then pl.spots = spots end
end

-- Shut down a unit or building for LAST seconds (the EMP's, sabotage's): no power from it, no training from it, a
-- defence or vehicle still (the engine's disabled_by_script, put back after a swap).
local function shut(rec, last)
  local until_ = game.tick + last * 60
  rec.off_until = math.max(rec.off_until or 0, until_)
  if rec.e.valid then rec.e.disabled_by_script = true end
  table.insert(fx().offs, {id = rec.id, until_ = until_})
end

-- Its icon over each unit an instant favour touched, a moment, for its side (the author, 2026-12-03: who got it, not
-- where it reached).
local function mark(recs, key, force)
  for _, rec in ipairs(recs) do
    if rec.e.valid then
      rendering.draw_sprite{sprite = "ert-favour-" .. key, target = {entity = rec.e, offset = {0, -2.2}}, x_scale = 0.45, y_scale = 0.45,
        surface = rec.e.surface, forces = {force}, time_to_live = 100, render_layer = "air-entity-info-icon"}
    end
  end
end

-- A side's enemy headquarters nearest a point (the dust storm drifts toward it).
local function enemy_home(force, pos)
  local best, bd
  for _, f in pairs(game.forces) do
    if f.name ~= force and f.name ~= "neutral" and f.name ~= "enemy" and not game.forces[force].get_friend(f) then
      local h = favours.home and favours.home(f.name)
      if h then
        local d = (h.x - pos.x) ^ 2 + (h.y - pos.y) ^ 2
        if not bd or d < bd then best, bd = h, d end
      end
    end
  end
  return best
end

-- A cloud of clouds round a point (the smoke screen's, the dust storm's).
local function clouds(name, x, y, r)
  local s = game.surfaces.nauvis
  s.create_entity{name = name, position = {x, y}}
  for i = 1, 6 do
    local a = i * 1.047
    s.create_entity{name = name, position = {x + math.cos(a) * r * 0.55, y + math.sin(a) * r * 0.55}}
  end
end

-- A wreck within reach of a point: a vehicle's corpse, a hulk of the map's, one of our own vehicles' wrecks.
local function is_wreck(w)
  local n = w.name
  return shared.SCRAPYARD.wrecks[n] or n:find("^ert%-hulk%-") ~= nil or (w.type == "corpse" and n:find("^ert%-.*%-wreck$") ~= nil)
end
favours.is_wreck = is_wreck
-- (For the AI, which reads the world through its sight alone: its own mines down, and the nearest wreck it sees.)
function favours.mines_down(force) return #game.surfaces.nauvis.find_entities_filtered{name = "ert-mine", force = force} end
function favours.wreck_seen(force, pos, r)
  local best, bd
  for _, w in ipairs(game.surfaces.nauvis.find_entities_filtered{position = pos, radius = r, type = {"corpse", "simple-entity"}}) do
    if is_wreck(w) and sight.visible(force, w.position.x, w.position.y) then
      local d = (w.position.x - pos.x) ^ 2 + (w.position.y - pos.y) ^ 2
      if not bd or d < bd then best, bd = w.position, d end
    end
  end
  return best
end
local function wreck_near(pos, reach)
  local best, bd
  for _, w in ipairs(game.surfaces.nauvis.find_entities_filtered{position = pos, radius = reach, type = {"corpse", "simple-entity"}}) do
    if is_wreck(w) then
      local d = (w.position.x - pos.x) ^ 2 + (w.position.y - pos.y) ^ 2
      if not bd or d < bd then best, bd = w, d end
    end
  end
  return best
end

-- A favour used at a point (a line's, from pos toward pos2): ok, or false and why ("not-owned", "charging", "unseen",
-- "cap", "no-wreck", "no-target", "line").
function favours.use(force, key, pos, pos2)
  local w = favours.wait(force, key)
  if w == nil then return false, "not-owned" end
  if w > 0 then return false, "charging" end
  if F.line[key] and not pos2 then return false, "line" end
  if F.seen[key] then
    -- (A strip's aim at its middle, half its length from its start the way it points.)
    local aim = pos
    local len = F[key].length or ((F[key].count or 1) - 1) * (F[key].gap or 0)
    if F.line[key] and len > 0 then
      local dx, dy = pos2.x - pos.x, pos2.y - pos.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d > 0 then aim = {x = pos.x + dx / d * len / 2, y = pos.y + dy / d * len / 2} end
    end
    if not sight.visible(force, aim.x, aim.y) then return false, "unseen" end
  end
  local p = of(force)
  local s = game.surfaces.nauvis
  if key == "flyover" then
    plane(force, pos, "flyover", pos2)
  elseif key == "airlift" then
    -- (Room for one at least now; its men come down as the plane passes, as many as fit then.)
    local room = rules.cap() - (favours.headcount and favours.headcount(force) or 0)
    if room < shared.supply_of(F.airlift.units[1][1]) then return false, "cap" end
    plane(force, pos, "airlift")
    landing_spots(force, pos, F.airlift.units)
  elseif key == "ambush" then
    -- (Its men out of the ground one by one, each out of its own burst of dust.)
    local room = rules.cap() - (favours.headcount and favours.headcount(force) or 0)
    if room < shared.supply_of(F.ambush.units[1][1]) then return false, "cap" end
    local k = 0
    -- (Out of open ground, never under a building's picture: landing.lua's spots.)
    local want = 0
    for _, u in ipairs(F.ambush.units) do want = want + u[2] end
    local spots = landing.spots(s, pos, want, F.ambush.units[1][1])
    for _, u in ipairs(F.ambush.units) do
      for _ = 1, u[2] do
        k = k + 1
        local a = k * 2.399
        local r = 1.2 + 0.4 * k
        local sp = spots[k] or {x = pos.x + math.cos(a) * r, y = pos.y + math.sin(a) * r}
        table.insert(fx().later, {kind = "rise", force = force, name = u[1], x = sp.x, y = sp.y,
          at = game.tick + k * F.ambush.rise})
      end
    end
  elseif key == "supply" then
    plane(force, pos, "supply")
    landing_spots(force, pos, {{"crate", F.supply.crates}})
  elseif key == "repair" then
    p.mends[#p.mends + 1] = {x = pos.x, y = pos.y, until_ = game.tick + F.repair.over * 60}
    mark(own_within(force, pos, F.repair.radius), key, force)
  elseif key == "march" then
    local got = own_within(force, pos, F.march.radius)
    for _, rec in ipairs(got) do stick(rec, "ert-march-sticker", F.march.last * 60) end
    mark(got, key, force)
  elseif key == "moonshine" then
    local M = F.moonshine
    local until_ = game.tick + M.last * 60
    local got = own_within(force, pos, M.radius, true)
    for _, rec in ipairs(got) do
      rec.fx_dealt, rec.fx_taken, rec.fx_until = M.dealt, M.taken, until_
      table.insert(fx().moon, {id = rec.id, until_ = until_})
    end
    mark(got, key, force)
  elseif key == "battlefield" then
    local got = own_within(force, pos, F.battlefield.radius)
    for _, rec in ipairs(got) do
      local r = rec.vet and rec.vet.rank or 0
      if r < #V.ranks and shared.STATS[rec.base] then vet.set(rec, r + 1) end
    end
    mark(got, key, force)
  elseif key == "technical" then
    local T = F.technical
    local wk = wreck_near(pos, T.reach)
    if not wk then return false, "no-wreck" end
    local light = wk.name == "car-remnants" or wk.name:find("buggy") or wk.name:find("harvester") or wk.name:find("truck")
    local name = light and T.buggy or T.heavy
    local room = rules.cap() - (favours.headcount and favours.headcount(force) or 0)
    if shared.supply_of(name) > room then return false, "cap" end
    local at = wk.position
    wk.destroy()
    s.create_entity{name = "explosion", position = at}
    local e = s.create_entity{name = fog.born_as(force, name, at), position = at, force = force}
    if not e then return false, "cap" end
    registry.order(registry.add(e), {kind = "hold"})
  elseif key == "barrage" then
    -- (Quiet: its smoke marks it, no ring.)
    powers.salvo(force, pos, "barrage", "ert-barrage-shell").quiet = true
  elseif key == "toxin" then
    -- (Its canister lands with a pop; the cloud builds after DELAY s, favours.tick's later.)
    s.create_entity{name = "explosion-hit", position = pos}
    table.insert(fx().later, {kind = "toxin", force = force, x = pos.x, y = pos.y, at = game.tick + F.toxin.delay * 60})
  elseif key == "cavein" then
    table.insert(fx().caveins, {force = force, x = pos.x, y = pos.y, at = game.tick + F.cavein.ring * 60})
  elseif key == "emp" then
    table.insert(fx().emps, {force = force, x = pos.x, y = pos.y, at = game.tick + F.emp.ring * 60})
  elseif key == "sabotage" then
    local best, bd
    for _, e in ipairs(s.find_entities_filtered{position = pos, radius = F.sabotage.reach}) do
      local id = e.valid and e.force.name ~= force and e.force.name ~= "neutral" and registry.id(e)
      local rec = id and registry.rec(id)
      if rec and rec.kind == "building" and not game.forces[force].get_friend(e.force) then
        local d = (e.position.x - pos.x) ^ 2 + (e.position.y - pos.y) ^ 2
        if not bd or d < bd then best, bd = rec, d end
      end
    end
    if not best then return false, "no-target" end
    shut(best, F.sabotage.last)
    if favours.on_sabotaged then favours.on_sabotaged(best.e.force.name, best.e.position) end
    s.create_entity{name = "explosion", position = best.e.position}
  elseif key == "smoke" then
    -- (Its canisters land and pop; the smoke builds after DELAY s, favours.tick's later.)
    for i = 0, 4 do
      local a = i * 1.257
      s.create_entity{name = "explosion-hit", position = {pos.x + math.cos(a) * F.smoke.radius * 0.5, pos.y + math.sin(a) * F.smoke.radius * 0.5}}
    end
    table.insert(fx().later, {kind = "smoke", force = force, x = pos.x, y = pos.y, at = game.tick + F.smoke.delay * 60})
  elseif key == "drones" then
    -- (Off from its headquarters, each a drone of its own the cap does not count, sent at the point on an attack-move.)
    local D = F.drones
    local h = favours.home and favours.home(force)
    if not h then return false, "no-home" end
    local until_ = game.tick + D.last * 60
    for i = 1, D.count do
      local a = i * 2.399
      local at = s.find_non_colliding_position(D.unit, {h.x + math.cos(a) * 4, h.y + math.sin(a) * 4}, 8, 0.5)
      local e = at and s.create_entity{name = fog.born_as(force, D.unit, at), position = at, force = force}
      if e then
        local id = registry.add(e)
        local _, rec = registry.get(id)
        rec.spent = true
        registry.order(id, {kind = "attackmove", pos = {x = pos.x + math.cos(a) * 1.5, y = pos.y + math.sin(a) * 1.5}, radius = D.radius})
        table.insert(fx().drones, {id = id, until_ = until_, x = pos.x, y = pos.y, force = force})
      end
    end
  elseif key == "mines" then
    local M = F.mines
    local dx, dy = pos2.x - pos.x, pos2.y - pos.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.5 then dx, dy, d = 1, 0, 1 end
    for i = 0, M.count - 1 do
      local at = {x = pos.x + dx / d * M.gap * i, y = pos.y + dy / d * M.gap * i}
      if s.can_place_entity{name = "ert-mine", position = at, force = force} then s.create_entity{name = "ert-mine", position = at, force = force} end
    end
  elseif key == "gunrun" or key == "napalm" then
    -- (A run: the gun run's attack jet, the napalm's cargo plane, along a strip from pos the way of pos2.)
    local G = F[key]
    local dx, dy = pos2.x - pos.x, pos2.y - pos.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.5 then dx, dy, d = 1, 0, 1 end
    dx, dy = dx / d, dy / d
    local delay = G.delay or 1
    local run = {kind = key, force = force, x = pos.x, y = pos.y, dx = dx, dy = dy, at = game.tick + delay * 60, hits = 0}
    -- (Its strip, to the other sides alone: red, "Enemy airstrike" on it, their warning. Its own side has its smoke:
    -- the author, 2026-12-04. The engine's colours are premultiplied: a strip at {1, 0.75, 0.2, 0.22} drew opaque
    -- yellow.)
    local px, py = -dy * G.width / 2, dx * G.width / 2
    local ex, ey = pos.x + dx * G.length, pos.y + dy * G.length
    local strip = {{x = pos.x + px, y = pos.y + py}, {x = pos.x - px, y = pos.y - py}, {x = ex + px, y = ey + py}, {x = ex - px, y = ey - py}}
    local others = {}
    for _, f in pairs(game.forces) do if f.name ~= force then others[#others + 1] = f end end
    local life = delay * 60 + math.ceil((G.lead + G.length) / G.speed * 60)
    -- (No strip and no words on the ground for anyone: its smoke is the only sign, the author, 2026-12-04)
    run.objs = {}
    table.insert(fx().runs, run)
    -- (Its smoke at the strip's middle, not its start.)
    pos = {x = pos.x + dx * G.length / 2, y = pos.y + dy * G.length / 2}
  else
    return false, "not-owned"
  end
  local tone = F.signal.tone[key]
  if tone then table.insert(fx().plumes, {tone = tone, x = pos.x, y = pos.y, t0 = game.tick}) end
  p.used[key] = game.tick
  p.ready_at = p.ready_at or {}
  p.ready_at[key] = nil
  if favours.on_used then favours.on_used(force, key, pos) end
  return true
end

-- The planes: along their path, the flyover's sight laid as it passes, the airlift's and drop's look.
local function planes_tick(tick)
  local P = F.flyover
  local live = {}
  for _, pl in ipairs(fx().planes) do
    local d = P.speed * (tick - pl.t0) / 60
    local total = pl.total or (P.before + P.past)
    if d > total + 10 then
      for _, o in ipairs(pl.shapes) do if o.valid then o.destroy() end end
    else
      local x, y = pl.from.x + pl.dx * d, pl.from.y + pl.dy * d
      -- (Its shadow off to the side and below: the sun's; faded in and out at its path's ends.)
      fly(pl.shapes, x, y, d, total)
      -- (Over its point: the airlift's men and the drop's crates come down.)
      -- (Its jet heard as it goes: a pass every NOISE ticks, where it is.)
      if (tick - pl.t0) % F.plane.noise < 2 then game.surfaces.nauvis.play_sound{path = "ert-jet-pass", position = {x, y}} end
      if not pl.dropped and d >= (pl.before or P.before) then
        pl.dropped = true
        local at = {x = pl.x, y = pl.y}
        -- (Each under its parachute, a few ticks apart as they leave the door.)
        if pl.kind == "airlift" then
          local k = 0
          for _, u in ipairs(F.airlift.units) do
            for _ = 1, u[2] do
              k = k + 1
              local a = k * 2.399
              local sp = pl.spots and pl.spots[k]
              chute(pl.force, sp and sp.x or at.x + math.cos(a) * 1.8, sp and sp.y or at.y + math.sin(a) * 1.8, u[1], k * 5, sp and sp.mark)
            end
          end
        elseif pl.kind == "supply" then
          for i = 1, F.supply.crates do
            local a = i * 2.399
            local sp = pl.spots and pl.spots[i]
            chute(pl.force, sp and sp.x or at.x + math.cos(a) * 2, sp and sp.y or at.y + math.sin(a) * 2, "crate", i * 6, sp and sp.mark)
          end
        end
      end
      if pl.kind == "flyover" then
        while pl.seen_to <= math.min(d, total) do
          sight.timed(pl.force, pl.from.x + pl.dx * pl.seen_to, pl.from.y + pl.dy * pl.seen_to, P.radius, tick + P.last * 60)
          pl.seen_to = pl.seen_to + P.step
        end
      end
      live[#live + 1] = pl
    end
  end
  fx().planes = live
end

-- Each 20 ticks: stickers kept on through swaps and taken off at their time; moonshine's end and its hangover.
local function stickers_tick(tick)
  local live = {}
  for _, st in ipairs(fx().stickers) do
    local e = registry.get(st.id)
    if e and e.valid then
      local has
      for _, k in ipairs(e.stickers or {}) do if k.valid and k.name == st.name then has = k end end
      if tick >= st.until_ then
        if has then has.destroy() end
      else
        if not has then e.surface.create_entity{name = st.name, position = e.position, target = e} end
        live[#live + 1] = st
      end
    end
  end
  fx().stickers = live
  local moon = {}
  for _, m in ipairs(fx().moon) do
    local _, rec = registry.get(m.id)
    if rec then
      if tick >= m.until_ then
        if rec.fx_until == m.until_ then
          rec.fx_dealt, rec.fx_taken, rec.fx_until = nil, nil, nil
          stick(rec, "ert-hangover-sticker", F.moonshine.after * 60)
        end
      else
        moon[#moon + 1] = m
      end
    end
  end
  fx().moon = moon
end

-- Each 30 ticks: the toxin's sting on every other side's units and buildings in its cloud (their armour's share).
local function toxins_tick(tick)
  local live = {}
  local s = game.surfaces.nauvis
  for _, t in ipairs(fx().toxins) do
    if tick < t.until_ then
      live[#live + 1] = t
      local hurt = F.toxin.dps / 2
      for _, e in ipairs(s.find_entities_filtered{position = {t.x, t.y}, radius = F.toxin.radius, type = {"unit", "car"}}) do
        if e.valid and e.force.name ~= t.force and e.force.name ~= "neutral" and e.health then e.damage(hurt, t.force, "ert-toxin") end
      end
    end
  end
  fx().toxins = live
end

-- Each 30 ticks: a cave-in's rumble ring to every side that sees it, then its fall.
local function caveins_tick(tick)
  local live = {}
  local s = game.surfaces.nauvis
  local C = F.cavein
  for _, c in ipairs(fx().caveins) do
    if tick < c.at then
      -- (The ground shaking: dust kicked up round its edge, its smoke in the middle.)
      for k = 0, 1 do
        local a = tick * 0.7 + k * math.pi
        s.create_entity{name = "explosion-hit", position = {c.x + math.cos(a) * C.radius * 0.7, c.y + math.sin(a) * C.radius * 0.7}}
      end
      live[#live + 1] = c
    else
      -- (The fall: a massive burst, big ones round it, a crater as wide as its reach, and dust billowing out; the
      -- author, 2026-12-04.)
      s.create_entity{name = "massive-explosion", position = {c.x, c.y}}
      for i = 0, 6 do
        local a, r = i * 0.898, i == 0 and 0 or C.radius * 0.6
        s.create_entity{name = "big-explosion", position = {c.x + math.cos(a) * r, c.y + math.sin(a) * r}}
        s.create_entity{name = "big-scorchmark-tintable", position = {c.x + math.cos(a) * r * 0.8, c.y + math.sin(a) * r * 0.8}}
      end
      clouds("ert-dust-cloud", c.x, c.y, C.radius * 0.8)
      clouds("ert-dust-cloud", c.x, c.y, C.radius * 1.5)
      s.create_entity{name = "ert-signal-ochre", position = {c.x, c.y}}
      for _, e in ipairs(s.find_entities_filtered{position = {c.x, c.y}, radius = C.radius, type = {"unit", "car"}}) do
        if e.valid and e.force.name ~= c.force and e.force.name ~= "neutral" then
          local id = registry.id(e)
          local rec = id and registry.rec(id)
          local infantry = rec and modifiers.class_of(rec) == "infantry"
          if rec and not infantry then stick(rec, "ert-stuck-sticker", C.stuck * 60) end
          if e.valid then e.damage(infantry and C.infantry or C.damage, c.force, "explosion") end
        end
      end
    end
  end
  fx().caveins = live
end

-- Each second: the field repairs' mending, a share of each one's health a second.
local function mends_tick(tick)
  for force, p in pairs(storage.favours or {}) do
    if #p.mends > 0 then
      local live = {}
      local r2 = F.repair.radius * F.repair.radius
      local step = F.repair.share / F.repair.over
      for _, m in ipairs(p.mends) do
        if tick <= m.until_ then
          live[#live + 1] = m
          for _, rec in ipairs(registry.each()) do
            local e = rec.e
            if e.valid and e.force.name == force and e.health and (e.position.x - m.x) ^ 2 + (e.position.y - m.y) ^ 2 <= r2 then
              e.health = math.min(e.max_health, e.health + e.max_health * step)
            end
          end
        end
      end
      p.mends = live
    end
  end
end

-- Each 30 ticks: an EMP's ring and its burst; the dust storms' drift; the blinds out of time gone.
local function emps_tick(tick)
  local live = {}
  local s = game.surfaces.nauvis
  local E = F.emp
  for _, c in ipairs(fx().emps) do
    if tick < c.at then
      live[#live + 1] = c
    else
      -- (The pulse: a crack, a bolt from its middle to each thing it shuts down.)
      s.create_entity{name = "big-explosion", position = {c.x, c.y}}
      for _ = 1, 3 do s.play_sound{path = "ert-fire-electric", position = {c.x, c.y}, volume_modifier = 1} end
      for _, e in ipairs(s.find_entities_filtered{position = {c.x, c.y}, radius = E.radius}) do
        local id = e.valid and e.force.name ~= c.force and e.force.name ~= "neutral" and registry.id(e)
        local rec = id and registry.rec(id)
        if rec and modifiers.class_of(rec) ~= "infantry" then
          shut(rec, E.last)
          s.create_entity{name = "ert-tesla-bolt", position = {c.x, c.y}, source_position = {c.x, c.y - 1}, target = e.position, duration = 12}
        end
      end
    end
  end
  fx().emps = live
end
-- Each 5 ticks: what a favour does a moment after it is called (the smoke screen's and the toxin's clouds building, the
-- ambush's men rising one by one out of their dust).
local function later_tick(tick)
  local live = {}
  local s = game.surfaces.nauvis
  for _, l in ipairs(fx().later) do
    if tick < l.at then
      live[#live + 1] = l
    elseif l.kind == "smoke" then
      local Z = F.smoke
      storage.blinds = storage.blinds or {}
      table.insert(storage.blinds, {owner = l.force, x = l.x, y = l.y, r = Z.radius, until_ = tick + Z.last * 60})
      clouds("ert-smoke-cloud", l.x, l.y, Z.radius * 0.6)
      clouds("ert-smoke-cloud", l.x, l.y, Z.radius * 1.3)
    elseif l.kind == "toxin" then
      local T = F.toxin
      clouds("ert-toxin-cloud", l.x, l.y, T.radius * 0.6)
      clouds("ert-toxin-cloud", l.x, l.y, T.radius * 1.2)
      table.insert(fx().toxins, {force = l.force, x = l.x, y = l.y, until_ = tick + T.last * 60})
    elseif l.kind == "splash" then
      -- (A napalm drum's burning fuel: a patch of fires round where it burst.)
      for _, o in ipairs({{0, 0}, {1.3, 0}, {-1.3, 0}, {0, 1.2}, {0, -1.2}, {0.95, 0.95}, {-0.95, -0.95}, {0.95, -0.95}, {-0.95, 0.95}}) do
        s.create_entity{name = "ert-napalm-fire", position = {l.x + o[1], l.y + o[2]}, force = l.force}
      end
      -- (And the trees round it catch, scripts/treefire.lua.)
      treefire.around(s, {x = l.x, y = l.y}, shared.TREEFIRE.reach, shared.TREEFIRE.delay)
    elseif l.kind == "rise" then
      -- (Its dust bursts first; the man climbs out of it a third of a second later.)
      if not l.dusted then
        l.dusted = true
        s.create_entity{name = "ert-dust-cloud", position = {l.x, l.y}}
        for k = 0, 2 do s.create_entity{name = "explosion-hit", position = {l.x + (k - 1) * 0.5, l.y + 0.3}} end
        l.at = tick + 20
        live[#live + 1] = l
      else
        land(l.force, {x = l.x, y = l.y}, {{l.name, 1}}, nil, true)
      end
    end
  end
  fx().later = live
end

-- Each 30 ticks: the drone swarm's drones out of time crash where they are; the blinds out of time gone.
local function dusts_tick(tick)
  local live = {}
  -- (Arrived over the point, a drone dives on the nearest enemy its side sees within reach; with none left there it
  -- crashes where it is: some had stopped short and hovered once their first targets were dead, the author,
  -- 2026-12-04.)
  local R = F.drones.radius + 4
  for _, d in ipairs(fx().drones) do
    local e = registry.get(d.id)
    if e and e.valid then
      local p = e.position
      local there = (p.x - d.x) ^ 2 + (p.y - d.y) ^ 2 <= R * R
      if tick >= d.until_ then
        e.die()
      elseif there then
        local best, bd
        for _, t in ipairs(e.surface.find_entities_filtered{position = p, radius = R, type = {"unit", "car"}}) do
          if t.valid and t.force.name ~= d.force and t.force.name ~= "neutral" and not game.forces[d.force].get_friend(t.force)
              and sight.visible(d.force, t.position.x, t.position.y) then
            local dd = (t.position.x - p.x) ^ 2 + (t.position.y - p.y) ^ 2
            if not bd or dd < bd then best, bd = t, dd end
          end
        end
        local tid = best and registry.id(best)
        if tid then
          if d.target ~= tid then d.target = tid; registry.order(d.id, {kind = "attack", target = tid}) end
          live[#live + 1] = d
        else
          e.die()
        end
      else
        live[#live + 1] = d
      end
    end
  end
  fx().drones = live
  if storage.blinds then
    local keep = {}
    for _, z in ipairs(storage.blinds) do if tick < z.until_ then keep[#keep + 1] = z end end
    storage.blinds = keep
  end
end
-- Each 20 ticks: the shut down kept shut through swaps, and woken at their time.
local function offs_tick(tick)
  local live = {}
  for _, o in ipairs(fx().offs) do
    local e, rec = registry.get(o.id)
    if e and e.valid then
      if tick >= o.until_ then
        if not (rec.off_until and tick < rec.off_until) then e.disabled_by_script = false; rec.off_until = nil end
      else
        if not e.disabled_by_script then e.disabled_by_script = true end
        -- (Dead in the water: arcs crawling over it, two a pass, their ends seeded by its id and the tick; their zap
        -- each other pass.)
        if (tick + o.id * 20) % 40 < 20 then e.surface.play_sound{path = "ert-fire-electric", position = e.position, volume_modifier = 0.5} end
        local box = e.selection_box
        local w = box and math.max(0.6, (box.right_bottom.x - box.left_top.x) / 2) or 1
        local p0 = e.position
        for k = 0, 1 do
          local a = (o.id * 1.618 + tick * 0.37 + k * 2.4) % (2 * math.pi)
          local b = a + 2.2
          e.surface.create_entity{name = "ert-tesla-bolt", position = p0, source_position = {p0.x + math.cos(a) * w, p0.y + math.sin(a) * w - 0.4},
            target = {p0.x + math.cos(b) * w, p0.y + math.sin(b) * w - 0.4}, duration = 10}
        end
        live[#live + 1] = o
      end
    end
  end
  fx().offs = live
end
-- Each tick of a run: its plane along the strip, its rounds every STEP tiles.
local function runs_tick(tick)
  local live = {}
  local s = game.surfaces.nauvis
  for _, r in ipairs(fx().runs) do
    local G = F[r.kind or "gunrun"]
    if tick >= r.at then
      -- (The jet comes in LEAD tiles before the strip, fading in; its rounds from the strip's start.)
      local d = G.speed * (tick - r.at) / 60 - G.lead
      local total = G.lead + G.length + 30
      if not r.shapes then
        local o = (math.atan2(r.dx, -r.dy) / (2 * math.pi)) % 1
        r.shapes = shadow(r.kind == "napalm" and "transport" or "attack", {x = r.x - r.dx * G.lead, y = r.y - r.dy * G.lead}, o)
        s.play_sound{path = "ert-jet-pass", position = {r.x, r.y}}
      end
      fly(r.shapes, r.x + r.dx * d, r.y + r.dy * d, d + G.lead, total)
      -- (The napalm's drums: DRUMS along the strip, each falling as the plane passes over its place.)
      while r.kind == "napalm" and d >= 0 and r.hits < G.drums and r.hits * G.length / (G.drums - 1) <= math.min(d, G.length) do
        local t = r.hits * G.length / (G.drums - 1)
        local side = ((r.hits % 3) - 1) * G.width * 0.3
        local x, y = r.x + r.dx * t - r.dy * side, r.y + r.dy * t + r.dx * side
        s.create_entity{name = "ert-napalm-drum", position = {x, y - 6}, target = {x, y}, speed = 0.6, force = r.force}
        table.insert(fx().later, {kind = "splash", force = r.force, x = x, y = y, at = tick + 10})
        r.hits = r.hits + 1
      end
      while r.kind ~= "napalm" and d >= 0 and r.hits * G.step <= math.min(d, G.length) do
        local t = r.hits * G.step
        local x, y = r.x + r.dx * t, r.y + r.dy * t
        -- (Its burst's sound once, as the first rounds land.)
        if r.hits == 0 then s.play_sound{path = "ert-gunrun-brrt", position = {x, y}} end
        -- (Explosive rounds: two bursts and a puff of dirt a tile, a scorch every other.)
        local a = r.hits * 2.399
        for k = -1, 1, 2 do
          s.create_entity{name = "explosion", position = {x + k * math.cos(a) * G.width * 0.28, y + k * math.sin(a) * G.width * 0.28}}
        end
        s.create_entity{name = "explosion-hit", position = {x + math.sin(a) * 0.5, y + math.cos(a) * 0.5}}
        if r.hits % 2 == 0 then s.create_entity{name = "small-scorchmark-tintable", position = {x, y}} end
        for _, e in ipairs(s.find_entities_filtered{position = {x, y}, radius = G.width / 2, type = {"unit", "car", "ammo-turret", "simple-entity-with-force", "wall"}}) do
          if e.valid and e.force.name ~= r.force and e.force.name ~= "neutral" and e.health then e.damage(G.ap, r.force, "ert-ap") end
          if e.valid and e.force.name ~= r.force and e.force.name ~= "neutral" and e.health then e.damage(G.he, r.force, "ert-he") end
        end
        r.hits = r.hits + 1
      end
      if d > G.length + 30 then
        for _, o in ipairs(r.shapes) do if o.valid then o.destroy() end end
      else
        live[#live + 1] = r
      end
    else
      live[#live + 1] = r
    end
  end
  fx().runs = live
end

-- Each 2 ticks: the parachutes falling, touching down, collapsing.
local function chutes_tick(tick)
  local C = F.chute
  local s = game.surfaces.nauvis
  local live = {}
  for _, c in ipairs(fx().chutes) do
    local t = (tick - c.t0) / 60
    local o = c.objs
    if t < 0 then
      live[#live + 1] = c
    elseif t < C.fall then
      local h = C.high * (1 - t / C.fall)
      for k, obj in pairs(o) do
        if obj.valid then
          obj.visible = true
          obj.target = k == "shadow" and {c.x + h * C.shadow_slide, c.y} or {c.x, c.y - h}
        end
      end
      live[#live + 1] = c
    elseif not c.landed then
      c.landed, c.down = true, tick
      if c.mark and c.mark.valid then c.mark.destroy() end
      if c.what == "crate" then
        crates.drop({x = c.x, y = c.y}, F.supply.worth, F.supply.lasts)
      else
        land(c.force, {x = c.x, y = c.y}, {{c.what, 1}}, nil, true)
      end
      for _, obj in pairs(o) do if obj.valid then obj.destroy() end end
      -- (Its collapse from its first frame: the animation's clock set back to start here.)
      local off = -tick * C.collapse_speed
      c.objs = {body = rendering.draw_animation{animation = "ert-chute-collapse-body", target = {c.x, c.y}, surface = s,
          animation_offset = off, render_layer = "object"},
        shadow = rendering.draw_animation{animation = "ert-chute-collapse-shadow", target = {c.x, c.y}, surface = s,
          animation_offset = off, tint = {0.5, 0.5, 0.5, 0.5}, render_layer = "lower-object-above-shadow"}}
      live[#live + 1] = c
    else
      local played = (tick - c.down) * C.collapse_speed
      if played >= 7 and not c.held then
        -- (Its last frame held, the animation would loop.)
        for _, obj in pairs(c.objs) do if obj.valid then obj.destroy() end end
        c.held = rendering.draw_sprite{sprite = "ert-chute-collapsed", target = {c.x, c.y}, surface = s, render_layer = "object"}
        c.held_at = tick
      end
      if c.held then
        local k = 1 - (tick - c.held_at) / (C.collapse * 60 * 3)
        if k <= 0 then
          if c.held.valid then c.held.destroy() end
        else
          if c.held.valid then c.held.color = {k, k, k, k} end
          live[#live + 1] = c
        end
      else
        live[#live + 1] = c
      end
    end
  end
  fx().chutes = live
end

-- Each 4 ticks: a signal smoke's plume, a puff a pass, each placed higher than the last up to its top and leaning
-- downwind, so the puffs read as a column rising (the author, 2026-12-04); for its LAST seconds.
local function plumes_tick(tick)
  local P = F.signal
  local s = game.surfaces.nauvis
  local live = {}
  for _, p in ipairs(fx().plumes) do
    local age = tick - p.t0
    if age < P.last * 60 then
      local k = (age / 4) % P.puffs
      local h = P.top * k / P.puffs
      s.create_entity{name = "ert-signal-" .. p.tone, position = {p.x + h * P.lean, p.y - h}}
      live[#live + 1] = p
    end
  end
  fx().plumes = live
end

function favours.tick(tick)
  if not storage.favour_fx and not storage.favours then return end
  local X = fx()
  if #X.plumes > 0 and tick % 4 == 0 then plumes_tick(tick) end
  if #X.chutes > 0 and tick % 2 == 1 then chutes_tick(tick) end
  if #X.later > 0 and tick % 5 == 2 then later_tick(tick) end
  if #X.runs > 0 then runs_tick(tick) end
  if tick % 20 == 7 and #X.offs > 0 then offs_tick(tick) end
  if tick % 30 == 23 and (#X.emps > 0 or #X.drones > 0 or (storage.blinds and #storage.blinds > 0)) then
    emps_tick(tick); dusts_tick(tick)
  end
  if #X.planes > 0 and tick % 2 == 0 then planes_tick(tick) end
  if tick % 20 == 13 and (#X.stickers > 0 or #X.moon > 0) then stickers_tick(tick) end
  if tick % 30 == 17 then
    if #X.toxins > 0 then toxins_tick(tick) end
    if #X.caveins > 0 then caveins_tick(tick) end
  end
  if tick % 60 == 41 then
    mends_tick(tick)
    -- (A clock run out: once, its tick kept for the bar's flash.)
    for force, p in pairs(storage.favours or {}) do
      p.ready_at = p.ready_at or {}
      for key in pairs(p.owned) do
        if F.active[key] and p.used[key] and not p.ready_at[key] and favours.wait(force, key) == 0 then
          p.ready_at[key] = tick
          -- (Bought: ready at once, no line; a clock that ran its course: the line.)
          if tick - p.used[key] > 61 and favours.on_ready then favours.on_ready(force, key) end
        end
      end
    end
  end
end

-- A unit trained: with seasoned hands, an infantryman ranked.
function favours.on_trained(force, id)
  if not favours.has(force, "drill") then return end
  local e, rec = registry.get(id)
  local st = rec and shared.STATS[rec.base]
  if e and st and st.armour == "infantry" then vet.set(rec, F.drill.rank) end
end

return favours
