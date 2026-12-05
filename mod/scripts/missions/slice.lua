-- The slice's mission (DESIGN.md, Milestone 1): mission 2, "Trucks", without its story. A map of 450 tiles a side laid
-- by script on Nauvis (a first version, for the editor to refine): water splits the middle into two lanes, each with a
-- choke; five derricks (one safe by each base, one in each lane, one on the north-west nearer the player); one ore patch
-- in the south lane, so Grubstake's trucks work in the open. The player starts west with a command post, a generator,
-- three troopers, an engineer and 4,000 credits; Grubstake east with a working base on its template (its shacks,
-- refinery, motor pool and bunkhouse), two trucks, a guard and 3,000. Win: the claim office destroyed. Lose: the command
-- post. (Set by Claude, 2026-11-27.)
--
-- The skirmish's start (the menu's interface, agreed with the menu pass, 2026-12-04):
--   slice.start(seed, difficulty, {skirmish = true, generate = true, kind = <mapgen kind>,
--     factions = {player = "engineer" | "grubstake", foe = ...},   (default the Engineer against Grubstake)
--     plan = <the foe AI's opening, a key of shared.AI_PLANS[foe]>, (nil: drawn from the seed)
--     credits = <each side's starting credits>,                     (nil: 5,000 a skirmish)
--     colours = {player = <shared.TEAM colour name>, foe = ...},    (read by campaign.begin; nil: the faction's own)
--     start = "mcv" | "full",   (a skirmish's: its headquarters vehicle alone, RA2's start, or the base laid as before;
--                               nil: "full")
--     units = <0 to 10>})       (a skirmish's starting force, shared.START_FORCE's first n; nil: the old start's own men)
-- Trucks (no opts.skirmish) lays its own start as before, whatever start and units say. (missions/skirmish.lua passes
-- its setup's start and units, "mcv" and 4 by default.)
-- Each side is laid by its faction, the player west and "foe" east, and "foe" is run by its faction's AI: the
-- Engineer's AI when the player is Grubstake. campaign.begin(name, seed, difficulty, opts) passes opts to the
-- mission's start; campaign.restart(name, seed, difficulty, plan, opts) carries them through a reset.
local shared = require("shared")
local registry = require("scripts.registry")
local base = require("scripts.base")
local ledger = require("scripts.ledger")
local derricks = require("scripts.derricks")
local production = require("scripts.production")
local brain = require("scripts.ai.brain")
local planner = require("scripts.ai.planner")
local rng = require("scripts.rng")
local relief = require("scripts.missions.relief")
local sites = require("scripts.missions.sites")
local mapgen = require("scripts.missions.mapgen")
local poi = require("scripts.missions.poi")
local town = require("scripts.missions.town")
local city = require("scripts.missions.city")
local ore = require("scripts.ore")
local fog = require("scripts.fog")
local own = require("scripts.own")

local slice = {}

slice.title = "Prototype: Trucks"
slice.briefing = {
  "Grubstake has dug in on the east side of the valley and pays for its war with ore. Its trucks drive out of its base to a patch in the south lane, fill, and drive home.",
  "Destroy its trucks to weaken its attacks, and hold derricks to raise your income. Destroy the claim office to win.",
  {"ert.brief-trucks-capture"},
}
slice.next = nil
slice.SYMMETRY = "point"   -- its map dressed the same through the middle (terrain.lua)

local HALF = 225
slice.PLAYER_HOME = {x = -170, y = 0}
slice.AI_HOME = {x = 170, y = 0}
slice.DERRICKS = {{0, -62}, {0, 62}, {-150, 50}, {150, -50}, {-80, -120}}
slice.ORE = {x = 82, y = 92, size = 6, amount = 3000}
-- The player's patch: the AI's at the map's point mirror (its corner the mirror of the far corner).
function slice.mirror_ore(o) return {x = -o.x - o.size, y = -o.y - o.size, size = o.size, amount = o.amount} end
-- The other capturable sites (Phase B, B4) on the mesas' tops, each with its image: an observation post on the
-- north-west and south-east mesas, a repair yard on the north-east and south-west. A hill worth its ramp.
slice.SITES = {{-60, -104, "outpost"}, {60, 104, "outpost"}, {60, -104, "yard"}, {-60, 104, "yard"}}

-- Water: the middle lake, a choke blob in each lane, the bands that close each lane off the map's top and bottom.
local function inside(x, y, cx, cy, rx, ry) local dx, dy = (x - cx) / rx, (y - cy) / ry; return dx * dx + dy * dy end
local function trucks_tile(x, y)
  if math.abs(x) > HALF or math.abs(y) > HALF then return "out-of-map" end
  local lake = inside(x, y, 0, 0, 95, 38)
  if lake <= 0.55 then return "deepwater" end
  if lake <= 1 then return "water" end
  for _, s in ipairs({-1, 1}) do
    if inside(x, y, 0, 125 * s, 34, 38) <= 1 then return "water" end
    if y * s > 168 and math.abs(x) < 140 then return "water" end
  end
  return "grass-1"
end

local function lay_map(s)
  s.request_to_generate_chunks({0, 0}, math.ceil(HALF / 32) + 2)
  s.force_generate_chunk_requests()
  local area = {{-HALF - 32, -HALF - 32}, {HALF + 32, HALF + 32}}
  for _, e in pairs(s.find_entities_filtered{area = area}) do
    if e.valid and e.type ~= "character" and e.name ~= "ert-eye" then e.destroy() end
  end
  for x = -HALF - 32, HALF + 31, 64 do
    local tiles = {}
    for dx = 0, 63 do for y = -HALF - 32, HALF + 31 do
      tiles[#tiles + 1] = {name = slice.tile_at(x + dx + 0.5, y + 0.5), position = {x + dx, y}}
    end end
    s.set_tiles(tiles, true, false)
  end
  s.destroy_decoratives{area = area}
end

-- Its relief (Phase B, B1; the maps consult): a plateau of radius 44 round each base, a ramp of 5 cells toward the
-- lanes and of 4 toward its own derrick; a mesa in each lane's half, 22 tiles from the lake (the pass) and 16 from the
-- edge's water (the flank). Point symmetric, as the map is.
local MESAS = {{x0 = -72, x1 = -48, y0 = -152, y1 = -54}, {x0 = 48, x1 = 72, y0 = -152, y1 = -54}}
local function high(x, y)
  for _, sg in ipairs({1, -1}) do
    local px, py = sg * x, sg * y
    if (px - slice.PLAYER_HOME.x) ^ 2 + (py - slice.PLAYER_HOME.y) ^ 2 <= 44 * 44 then return true end
    for _, m in ipairs(MESAS) do if px >= m.x0 and px <= m.x1 and py >= m.y0 and py <= m.y1 then return true end end
  end
  return false
end
slice.high = high
-- (A mesa's ramp too, on its lane's side: its top an island, unreachable, the traffic test's goals there had no path; a
-- hill to take instead.)
slice.RAMPS = {{x = -128, y = 0, r = 10}, {x = 128, y = 0, r = 10}, {x = -168, y = 44, r = 8}, {x = 168, y = -44, r = 8},
  {x = -60, y = -54, r = 6}, {x = 60, y = 54, r = 6}, {x = 60, y = -54, r = 6}, {x = -60, y = 54, r = 6}}

-- The layout: Trucks's own (the constants above), or a generated one (missions/mapgen.lua) when a start asked for one;
-- regenerated from its seed after a load (nothing of it in storage but the seed).
-- Its ore fields, the AI's half (each laid with its image, ore.lua): a home field on its plateau's south side, away from
-- its ramp; the far field in the south lane (slice.ORE); a rich field in the south lane west of its derrick, its image in
-- the north lane east of it, so each lane has one leaning to a side.
slice.ORES = {{kind = "home", x = 158, y = 26}, {kind = "far", x = slice.ORE.x, y = slice.ORE.y}, {kind = "rich", x = -29, y = 65}}
local DEFAULT = {home = slice.PLAYER_HOME, ai = slice.AI_HOME, derricks = slice.DERRICKS, sites = slice.SITES, ore = slice.ORE, ores = slice.ORES,
  ramps = slice.RAMPS, lanes = {{x = 0, y = -62}, {x = 0, y = 62}}, hulks = {{x = -14, y = -62}, {x = 14, y = -62}},
  landmarks = {{-118, -150}, {118, -150}}, yard = {x = -80, y = -120}, high = high, tile_at = trucks_tile, half = HALF}
function slice.layout()
  if storage.slice_gen then return mapgen.generate(storage.slice_gen, storage.slice_kind) end
  return DEFAULT
end
function slice.tile_at(x, y) return slice.layout().tile_at(x, y) end

-- The Engineer's start (C&C's MCV laid out): its command post, generators, barracks, vehicle bay, ore smelter with two
-- harvesters, a gun turret toward the enemy, three troopers and an engineer. sg = 1 lays it as Trucks first had it, the
-- enemy east; sg = -1 lays its point image through its home (the east side), as the planner turns a template
-- (planner.orient), so either side gets the same base on the point-symmetric maps.
local function lay_engineer(P, h, sg, men)
  local s = game.surfaces.nauvis
  -- (Mirrored east to west, not turned: north stays north on both sides, so each roof, rising north, clears the
  -- building behind it; spaced by base.roof_clear's rule: the generator 11 south (at 8 its roof stood on the command
  -- post's ground), the vehicle bay 17 north (at 14 under the command post's roof). The author's play test,
  -- 2026-12-05.)
  local function at(dx, dy) return {x = h.x + sg * dx, y = h.y + dy} end
  local function fits(name, q) return base.can_place(P, name, q) and base.roof_clear(P, name, q) end
  base.place(P, "ert-command-post", h)
  base.place(P, "ert-generator", at(0, 11))
  -- (Two: its barracks, vehicle bay and smelter draw 16 against one generator's 10, and it began every game in low
  -- power, its radar off; found by uitest, 2026-11-30. Grubstake begins at 12 against 11.)
  for _, o in ipairs({{-7, 11}, {7, 11}, {-7, 18}}) do
    local q = at(o[1], o[2])
    if fits("ert-generator", q) then base.place(P, "ert-generator", q); break end
  end
  -- (Its barracks, as the consult's Trucks start has it: Grubstake starts with its base laid, about 4,000 of buildings;
  -- without one the scripted Engineer spent half its credits on buildings by minute 5 and lost 5 of 5, match.sh.)
  base.place(P, "ert-barracks", at(11, -8))
  -- (And its vehicle bay, as Grubstake starts with its motor pool: without it the Engineer had nothing fast for its first
  -- minutes, and Grubstake's buggies ran down its engineers at 2:28 and 2:45, valley 99 watched with both on Boom.)
  if fits("ert-vehicle-bay", at(0, -17)) then base.place(P, "ert-vehicle-bay", at(0, -17)) end
  -- (And its ore smelter with its harvester, the balance night, 2026-11-30: Grubstake starts with its refinery and two
  -- trucks; the Engineer paid 1,500 for its smelter first, and its first load came at minute 3.)
  -- (By its home field since the fields, 2026-11-30: the nearest field's side toward its command post.)
  local fields = ore.unserved(P, h, {}, 0)
  local sm = fields[1] and ore.spot_by(fields[1], "ert-ore-smelter", h, function(q) return fits("ert-ore-smelter", q) end)
    or at(-12, 2)
  base.place(P, "ert-ore-smelter", sm)
  -- (Two harvesters, as Grubstake has two trucks.)
  for _ = 1, 2 do production.with_harvester(P, "ert-ore-smelter", sm) end
  -- (A gun turret before its command post toward the enemy, as Grubstake starts with its scrap cannon: the author)
  for _, off in ipairs({{17, -3}, {17, 4}, {15, 0}}) do
    local q = at(off[1], off[2])
    if fits("ert-gun-turret", q) then base.place(P, "ert-gun-turret", q); break end
  end
  if not men then return end
  for i = 0, 2 do
    local q = at(10, -3 + i * 2)
    registry.order(registry.add(s.create_entity{name = "ert-trooper", position = {q.x, q.y}, force = P}), {kind = "hold"})
  end
  local q = at(8, 4)
  registry.order(registry.add(s.create_entity{name = "ert-engineer", position = {q.x, q.y}, force = P}), {kind = "hold"})
end

-- Grubstake's start: its claim office and its base on its template as its AI lays it (an AI's by brain.establish, a
-- player's by the same planner without an AI, planner.lay), two ore trucks and four shotgun hands.
-- (Its refinery last: laid before them where it fit nearest its field, it covered both bunkhouse slots on skirmish
-- 55 (its base facing west), both were refused and dropped, and it never had a bunkhouse: no claim jumper, no
-- derrick, not its four shotgun hands, its income a quarter of the Engineer's; scenario match start=1.)
local function grubstake_first()
  if storage.off and storage.off.refinery_last then
    return {"ert-power-shack", "ert-power-shack", "ert-power-shack", "ert-refinery", "ert-motor-pool", "ert-bunkhouse", "ert-scrap-cannon"}
  end
  return {"ert-power-shack", "ert-power-shack", "ert-power-shack", "ert-motor-pool", "ert-bunkhouse", "ert-scrap-cannon", "ert-refinery"}
end
local function grubstake_units(G, men)
  for _ = 1, 2 do production.spawn_now(G, "vehicles", "ert-ore-truck") end
  if men then for _ = 1, 4 do production.spawn_now(G, "infantry", "ert-shotgun-hand") end end
end

-- A skirmish's start (the author, 2026-12-05): its headquarters vehicle at its start point, undeployed, facing the
-- enemy (shared.HQ_VEHICLE; it deploys into its headquarters, deploy.into), and its starting force
-- (shared.START_FORCE's first n) in two files before it, clear of the headquarters' footprint so the vehicle deploys
-- where it stands, each holding.
local function lay_mcv(F, faction, h, sg)
  local s = game.surfaces.nauvis
  local name = shared.HQ_VEHICLE[faction]
  local e = s.create_entity{name = fog.born_as(F, name, h), position = {h.x, h.y}, force = F}
  if not e then return nil end
  if e.type == "car" then e.orientation = sg > 0 and 0.25 or 0.75 end
  local id = registry.add(e)
  registry.order(id, {kind = "hold"})
  return id
end
local function lay_force(F, faction, h, sg, n)
  local s = game.surfaces.nauvis
  local list = shared.START_FORCE[faction] or {}
  for i = 1, math.min(n or 0, #list) do
    local name = list[i]
    local q = {x = h.x + sg * (7 + ((i - 1) % 2) * 2.5), y = h.y + (math.floor((i - 1) / 2) - 2) * 2.5}
    local at = s.find_non_colliding_position(name, {q.x, q.y}, 10, 0.5) or q
    local e = s.create_entity{name = fog.born_as(F, name, at), position = at, force = F}
    if e then
      if e.type == "car" then e.orientation = sg > 0 and 0.25 or 0.75 end
      registry.order(registry.add(e), {kind = "hold"})
    end
  end
end

function slice.start(seed, difficulty, opts)
  opts = opts or {}
  rng.init(seed)
  storage.slice_gen = opts.generate and seed or nil
  storage.slice_kind = opts.generate and opts.kind or nil
  local L = slice.layout()
  local s = game.surfaces.nauvis
  lay_map(s)
  if not (storage.off and storage.off.relief) then
    local placed, refused = relief.lay(s, L.high, HALF, (storage.off and storage.off.ramps) and {} or L.ramps)
    log("ert relief: " .. placed .. " cliff pieces, " .. refused .. " refused")
  end
  for _, p in ipairs(L.derricks) do derricks.add({x = p[1], y = p[2]}) end
  for _, p in ipairs(L.sites) do derricks.add({x = p[1], y = p[2]}, p[3]) end
  -- (Grubstake's ore, and the Engineer's at its point mirror, as far from the player's home: harvesters for both, the
  -- roster consult; until the balance night, 2026-11-30, the maps laid the AI's alone, 260 tiles from the Engineer's
  -- smelter, and its harvester earned nothing in any match.)
  -- (Its fields, 2026-11-30: a home field by each base, the far pair, the rich pair; ore.lua.)
  ore.lay(s, ore.symmetric(L.ores))
  local short = 0
  for _, f in ipairs(ore.fields()) do if f.placed < f.size * f.size then short = short + 1 end end
  if short > 0 then log("ert ore: " .. short .. " fields not whole") end
  -- Each side by its faction (opts.factions, the skirmish's setup; the Engineer against Grubstake by default): the
  -- player west, its opponent east and run by its AI.
  local fac = opts.factions or {}
  local PF, GF = fac.player or "engineer", fac.foe or "grubstake"
  local P, G = "player", "foe"
  if not game.forces[G] then game.create_force(G) end
  -- (A skirmish's start by its setup: "mcv" each side its headquarters vehicle alone, "full" the base as before; its
  -- force the setup's count. Trucks, and a caller naming neither, the old start with its own men.)
  local mcv = opts.skirmish and opts.start == "mcv"
  local force_n = opts.skirmish and opts.units or nil
  local men = force_n == nil
  production.set_faction(P, PF)
  if mcv then lay_mcv(P, PF, L.home, 1)
  elseif PF == "engineer" then lay_engineer(P, L.home, 1, men)
  else
    base.place(P, "ert-claim-office", L.home)
    planner.lay(P, PF, L.ai, grubstake_first())
    grubstake_units(P, men)
  end
  if force_n then lay_force(P, PF, L.home, 1, force_n) end
  production.set_faction(G, GF)
  -- (With its vehicle alone its AI deploys it at its first tick and lays its base from nothing: brain.tick.)
  if mcv then
    lay_mcv(G, GF, L.ai, -1)
    brain.start(G, GF, P, L.home, difficulty, opts.plan or "draw")
  elseif GF == "engineer" then
    lay_engineer(G, L.ai, -1, men)
    brain.start(G, GF, P, L.home, difficulty, opts.plan or "draw")
  else
    -- Grubstake, east: its base on its template, as the AI would lay it, two trucks and a guard.
    base.place(G, "ert-claim-office", L.ai)
    brain.start(G, GF, P, L.home, difficulty, opts.plan or "draw")
    for _, name in ipairs(grubstake_first()) do brain.establish(G, name) end
    grubstake_units(G, men)
  end
  if force_n then lay_force(G, GF, L.ai, -1, force_n) end
  -- (Trucks: the player 4,000 against the AI's 3,000; a skirmish 5,000 a side, or its setup's credits.)
  ledger.set(P, opts.skirmish and 5000 or 4000)
  ledger.set(G, opts.skirmish and 5000 or 3000)
  if opts.credits then ledger.set(P, opts.credits); ledger.set(G, opts.credits) end
  storage.mission = {name = "slice", seed = seed, started = game.tick, player = P, ai = G, skirmish = opts.skirmish,
    lanes = L.lanes, generated = storage.slice_gen ~= nil, attempts = L.attempts, factions = {player = PF, foe = GF},
    colours = opts.colours, start = opts.skirmish and (opts.start or "full") or nil, units = force_n}
end

-- Its sites (Phase B, B2): a hulk field in each lane's middle pass, where the last battle was; the Fulgoran vault in
-- the north-west quarter and the crashed ship in the north-east, each with its image; a derrick yard round the
-- north-west derrick. The bases, derricks, ore and passes kept clear.
function slice.decorate(s, seed)
  local L = slice.layout()
  local keep = {{x = L.home.x, y = L.home.y, r = 40}, {x = L.ai.x, y = L.ai.y, r = 40}}
  for _, f in ipairs(ore.spots(ore.symmetric(L.ores))) do keep[#keep + 1] = {x = f.x, y = f.y, r = f.size + 8} end
  for _, d in ipairs(L.derricks) do keep[#keep + 1] = {x = d[1], y = d[2], r = 7}; keep[#keep + 1] = {x = -d[1], y = -d[2], r = 7} end
  for _, d in ipairs(L.sites) do keep[#keep + 1] = {x = d[1], y = d[2], r = 9} end
  -- A town at each lane's middle where the layout has one (the generator's), else the hulk fields (Trucks's).
  if L.towns then
    storage.sites = storage.sites or {placed = 0, kinds = {}}
    storage.sites.boxes = storage.sites.boxes or {}
    for k, t in ipairs(slice.towns()) do
      -- (On the road kit's grid, a generated map's: its streets the kit's road cells, joined to the main roads.)
      local tc = storage.terrain and storage.terrain.cells
      local kit = tc and {half = storage.terrain.half, avoid = tc} or nil
      -- (A generated map's: a crossroads town, its main street along the road arriving at its middle.)
      local n, boxes, streets
      if kit then
        local C = shared.ROADS.cell
        local ci, cj = math.floor((t.x + kit.half) / C), math.floor((t.y + kit.half) / C)
        local axis = "x"
        for _, c in ipairs(tc) do
          if c.i == ci and c.j == cj and c.kind == "orth" and bit32.band(c.mask, 10) == 0 then axis = "y" end
        end
        n, boxes, streets = town.lay_crossroads(s, t.x, t.y, axis, seed + 7 * k, true, keep, kit)
      else
        n, boxes, streets = town.lay(s, t.x, t.y, 3, 3, seed + 7 * k, true, keep, nil, kit)
      end
      -- (Its streets over the main road's cells where they meet: the road through town is the town's street, in its
      -- style; the gravel resumes past it, a transition at each end.)
      if streets and tc then
        local at = {}
        for q, c in ipairs(tc) do at[c.i .. "," .. c.j] = q end
        for _, c in ipairs(streets) do
          local q = at[c.i .. "," .. c.j]
          if q then
            local o = tc[q]
            if o.kind == "orth" then o.mask = bit32.bor(o.mask, c.mask); o.style = c.style end
          else tc[#tc + 1] = c; at[c.i .. "," .. c.j] = #tc end
        end
      end
      for _, b in ipairs(boxes) do table.insert(storage.sites.boxes, b) end
      storage.sites.kinds.town = (storage.sites.kinds.town or 0) + n
      storage.sites.placed = storage.sites.placed + n
    end
  elseif not L.city then
    for k, h in ipairs(L.hulks) do sites.hulk_field(s, h.x, h.y, 16, 5, seed + k - 1, true, keep) end
  end
  -- (The city map's: its blocks and streets, missions/city.lua; its plazas hold the derricks and sites in it.)
  if L.city then
    local ck = {{x = L.home.x, y = L.home.y, r = 40}, {x = L.ai.x, y = L.ai.y, r = 40}}
    for _, d in ipairs(L.derricks) do ck[#ck + 1] = {x = d[1], y = d[2], r = 4}; ck[#ck + 1] = {x = -d[1], y = -d[2], r = 4} end
    for _, d in ipairs(L.sites) do ck[#ck + 1] = {x = d[1], y = d[2], r = 4} end
    city.lay(s, L.city, seed, ck)
  end
  if L.landmarks[1] then sites.landmark(s, {"fulgoran-ruin-vault", "crash-site-spaceship"}, L.landmarks[1][1], L.landmarks[1][2], true, keep) end
  if L.landmarks[2] then sites.landmark(s, {"crash-site-spaceship"}, L.landmarks[2][1], L.landmarks[2][2], true, keep) end
  local yard = L.yard or {x = L.derricks[3][1], y = L.derricks[3][2]}
  -- (Not in the city: its derrick there stands in a plaza.)
  if not L.no_yard then sites.derrick_yard(s, yard, seed, true, keep) end
  log("ert sites: " .. tostring(storage.sites and storage.sites.placed or 0) .. " placed")
  -- Points of interest beside its roads (scripts/missions/poi.lua), a generated map's: clear of the bases, towns,
  -- derricks, sites, landmarks and the yard.
  if storage.slice_gen and storage.terrain and storage.terrain.cells then
    local pk = {}
    for _, k in ipairs(keep) do pk[#pk + 1] = {x = k.x, y = k.y, r = k.r + 6} end
    for _, t in ipairs(slice.towns()) do pk[#pk + 1] = {x = t.x, y = t.y, r = 30}; pk[#pk + 1] = {x = -t.x, y = -t.y, r = 30} end
    for _, lm in ipairs(L.landmarks or {}) do pk[#pk + 1] = {x = lm[1], y = lm[2], r = 16}; pk[#pk + 1] = {x = -lm[1], y = -lm[2], r = 16} end
    pk[#pk + 1] = {x = yard.x, y = yard.y, r = 16}; pk[#pk + 1] = {x = -yard.x, y = -yard.y, r = 16}
    -- (None in the city: its blocks are its own.)
    if L.city then pk[#pk + 1] = {x = 0, y = 0, r = shared.CITY.reach * 1.4} end
    poi.place(s, slice.tile_at, L.home, pk, seed, 3, 50)
  end
end

-- Its towns, each with its image, at multiples of the road kit's cell: on a generated map's grid (its middle a cell's
-- middle) their streets fall on the cells' middles.
function slice.towns()
  local out = {}
  local C = shared.ROADS.cell
  for _, t in ipairs(slice.layout().towns or {}) do out[#out + 1] = {x = math.floor(t.x / C + 0.5) * C, y = math.floor(t.y / C + 0.5) * C} end
  return out
end

-- (The sites are spots the dressing keeps clear, as derricks are; roads go to the derricks alone.) A generated map's
-- roads on the road kit's grid, mirrored through its middle, by its towns (the author, 2026-12-02: the new look on the
-- generated maps); Trucks's own layout keeps its tracks.
slice.ROAD_STYLE = "gravel"
-- (Its roads stop short of each base, fading out onto its ground: drawn through it, they ran under its buildings, the
-- first generated map's shot. A base grows about 26 tiles round its start.)
slice.ROAD_FADE = true
function slice.road_clip()
  local L = slice.layout()
  local R = 26
  return {{L.home.x - R, L.home.y - R, L.home.x + R, L.home.y + R}, {L.ai.x - R, L.ai.y - R, L.ai.x + R, L.ai.y + R}}
end
function slice.spots()
  local L = slice.layout()
  local gen = storage.slice_gen ~= nil
  local towns = {}
  for _, t in ipairs(slice.towns()) do towns[#towns + 1] = t; towns[#towns + 1] = {x = -t.x, y = -t.y} end
  return {player = L.home, ai = L.ai, derricks = L.derricks, sites = L.sites, ore = L.ore, ore_player = slice.mirror_ore(L.ore),
    ores = ore.spots(ore.symmetric(L.ores)), bands = L.segs, forest = L.forest, corridor = L.corridor, heart = L.heart,
    grid = gen, mirror = gen, towns = towns, base_r = gen and 26 or nil,
    -- (The city map's streets, laid before the roads that join them, and its ground kept from the dressing's trees.)
    prelaid = L.city and L.city.cells, city = L.city and L.city.inside, city_cost = L.city and L.city.cost}
end

-- Its objectives, the enemy named by its faction (a skirmish may set either side: the player's words are its own side's).
local function enemy_faction(m) return (m.factions and m.factions.foe) or "grubstake" end
local function harvesters_lost(m)
  local hv = shared.AI_FACTION[enemy_faction(m)].harvester
  local st = storage.campaign and storage.campaign.stats[m.ai]
  return (st and st.lost[hv]) or 0
end
local function sfx(f) return f == "grubstake" and "" or ("-" .. f) end
function slice.objectives()
  local m = storage.mission
  local held = derricks.held(m.player)
  local trucks = harvesters_lost(m)
  local ef = enemy_faction(m)
  -- (A skirmish's win and loss are C&C's, every building but defences: slice.result.)
  if m.skirmish then
    return {
      {text = {"ert.goal-skirmish", {"ert.faction-" .. ef}}, done = m.result == "won", failed = m.result == "lost"},
      {text = {"ert.goal-trucks" .. sfx(ef), trucks}, done = trucks >= 4, optional = true},
      {text = {"ert.goal-derricks", held}, done = held >= 3, optional = true},
    }
  end
  return {
    {text = {"ert.goal-claim-office"}, done = base.count(m.ai, "ert-claim-office") == 0},
    {text = {"ert.goal-command-post"}, failed = base.count(m.player, "ert-command-post") == 0},
    {text = {"ert.goal-trucks", trucks}, done = trucks >= 4, optional = true},
    {text = {"ert.goal-derricks", held}, done = held >= 3, optional = true},
  }
end

function slice.result()
  local m = storage.mission
  -- (Its own mission only: under Claim it saw no claim office and called Claim won at once.)
  if not m or m.name ~= "slice" then return nil end
  -- C&C's rule (the author, 2026-11-30): a side is out when its buildings are gone, its defences and walls apart. Its
  -- headquarters lost, its structures tab is closed (production.open: it opens it), as a lost construction yard.
  -- (Losing the headquarters alone lost the game: a side with a third of the army won by one carpet bombing and a
  -- strike at it, valley 8080.)
  -- (Its headquarters vehicle undeployed counts as a building, RA2's MCV: a skirmish starts with nothing else.)
  local function standing(force)
    for _, b in ipairs(base.list(force)) do
      local spec = shared.BUILD[b.name]
      if spec and spec.tab ~= "defenses" and b.e.valid then return true end
    end
    for _, rec in ipairs(own.units(force)) do
      if shared.DEPLOYS_HQ[rec.base] and rec.e and rec.e.valid then return true end
    end
    return false
  end
  if not standing(m.ai) then return "won" end
  if not standing(m.player) then return "lost" end
end

function slice.debrief(force)
  local m = storage.mission
  local ef = enemy_faction(m)
  local out = {{"ert.debrief-trucks" .. sfx(ef), harvesters_lost(m)}, {"ert.debrief-derricks", storage.derricks.hands}}
  -- (The skirmish's valley and what its AI played: to play the same again, or to know what beat you.)
  if storage.slice_gen and storage.ai and storage.ai[m.ai] then
    out[#out + 1] = {"ert.debrief-valley", slice.layout().seed, {"ert.opening-of", {"ert.faction-" .. ef}, {"ert.plan-" .. storage.ai[m.ai].plan}}}
  end
  return out
end

-- Each second: the mission's result in storage.mission too (scripts/match.sh reads it).
function slice.tick(tick)
  local m = storage.mission
  if not m or m.name ~= "slice" or m.result or tick % 60 ~= 0 then return end
  local r = slice.result()
  if r then m.result, m.ended = r, tick end
end

return slice
