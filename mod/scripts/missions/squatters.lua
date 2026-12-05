-- Act one, mission 1, "Squatter's Rights" (docs/reviews/2026-12-01-campaign-study.md; DESIGN.md, The campaign, redesigned
-- after C&C's). No base: a squad of four troopers and an engineer at a road's end, no credits. A western mining town
-- ahead held by Grubstake (two shotgun hands in its saloon, a buggy on the road), a derrick by it, and past it the
-- company's old field office (an abandoned barracks and generator) with Grubstake squatting in it. The base is the
-- prize: the engineers capture the barracks and the generator, the infantry tab opens, and a trooper trained wins.
-- Its beats, each once (C&C's, the study's): a staged demonstration (the buggy runs down a company surveyor on the road
-- at 0:12, and the foreman says why); reinforcements as the payout of the derrick; the saloon cleared, the objective
-- changes visibly (announced, a ring, the camera to the office and back); squatters at the office, and Grubstake's hands
-- from the east when the squad comes near; credits paid when the office is yours. Grubstake's side has no AI here: every
-- move of its is the mission's.
-- The map: its composition by hand (the valley, the start, the derrick, the town, the office), its texture by the
-- generators (terrain.lua's ground, road and forests over sq.tile_at's grass; town.lua's western town; sq.decorate).
--   storage.mission = {name = "squatters", started, squad, engineers, surveyor, buggies, saloon, hands_saloon,
--                      squatters, barracks, generator, cannon, shack, answer (the hands that answer), derrick (its n),
--                      since = {[objective] = tick}, roused = {tick, why}, lost_why (a locale key), result, ended}
local shared = require("shared")
local registry = require("scripts.registry")
local base = require("scripts.base")
local ledger = require("scripts.ledger")
local derricks = require("scripts.derricks")
local production = require("scripts.production")
local garrison = require("scripts.garrison")
local town = require("scripts.missions.town")
local rng = require("scripts.rng")
local eva = require("scripts.eva")
local common = require("scripts.missions.common")
local beats = require("scripts.missions.beats")
local sites = require("scripts.missions.sites")
local sight = require("scripts.sight")
local relief = require("scripts.missions.relief")
local compound = require("scripts.missions.compound")
local blockers = require("scripts.blockers")

local sq = {}

sq.title = "Act one, mission 1: Squatter's Rights"
sq.next = "paydirt"
sq.par = 14
-- (No favours: no ranks, no favours' button. A squad of seven earning favours read as nothing to do with the mission,
-- the author's play test, 2026-12-05)
sq.rules = {favours = false}
sq.briefing = {
  "The company's field office in this valley went quiet a month ago. Grubstake moved in.",
  "You have four troopers and an engineer, and no base. Capture the derrick by the town first: it pays while you hold it.",
  "Grubstake's prospectors hunt engineers. Keep yours alive: each capture uses up the engineer.",
  "The scrap cannon at the office runs on a power shack. Destroy the shack to silence the cannon.",
}

local HALF = 160
local P, G = "player", "foe"
-- (The company's own side, the surveyor's: friends with the player's, at war with Grubstake. On the player's side he
-- could be selected and his sight showed the road from the first second, the author, 2026-12-02.)
local C = "company"
-- The map, west to east: the road's end where the squad starts; the derrick; the town on the road; the field office.
-- (The start and the town a tile off the round numbers: on the road kit's grid (its cells' middles at 1 mod 4 on a map
-- dressed with half 225), the road from the start runs down the town's middle street, and the town's streets fall on
-- the grid as road cells of their own.)
sq.START = {x = -138, y = 1}
sq.DERRICK = {x = -58, y = 30}
sq.TOWN = {x = 1, y = 1}
sq.OFFICE = {x = 112, y = -4}
-- (The road's line for the mission's own orders: the dressing's road runs from the start to the office by the town.)
local ROAD_Y = 1

-- The valley's shape: deep water past 95 north and south, so the map reads as a valley at any zoom; the rest grass for
-- the dressing.
function sq.tile_at(x, y)
  if math.abs(x) > HALF or math.abs(y) > HALF then return "out-of-map" end
  if math.abs(y) > 95 then return "water" end
  return "grass-1"
end

-- (What the dressing keeps clear and routes its roads by: the squad's start, the office as the far end, the derrick, the
-- town and the office as sites.)
-- (Forests from the field's top half, not its top 36%, and trees banded 16 to 26 tiles off the road, framing it: the
-- valley read bare, open grass from the road to the water, the author, 2026-12-02.)
function sq.spots()
  -- (grid: its roads on the road kit's grid, four ways, for scripts/roads.lua's pieces.)
  return {player = sq.START, ai = sq.OFFICE, derricks = {sq.DERRICK}, sites = {sq.TOWN, sq.OFFICE}, forest = 0.53, grid = true,
    approach = {x = sq.OFFICE.x - 26, y = sq.OFFICE.y},
    bands = {{sq.START, sq.TOWN}, {sq.TOWN, sq.OFFICE}}}
end

-- Its relief (the author, 2026-12-02): mesas with a ramp each, off the road and the sites. A bluff over the town from
-- the north (its ramp on the town's side: high ground's sight over the saloon), one south of the derrick, a bluff north
-- of the start, and a ridge south-east of the office. Each an ellipse whose rim wobbles (three lobes), so none reads as
-- drawn with a compass.
sq.MESAS = {
  {x = 8, y = -48, rx = 26, ry = 16, k = 0.4, ramp = {x = 4, y = -31}},
  {x = -86, y = 62, rx = 28, ry = 18, k = 1.7, ramp = {x = -78, y = 43}},
  {x = -128, y = -52, rx = 20, ry = 14, k = 2.9, ramp = {x = -120, y = -37}},
  {x = 104, y = 58, rx = 30, ry = 16, k = 4.1, ramp = {x = 90, y = 41}},
}
local function high(x, y)
  for _, m in ipairs(sq.MESAS) do
    local dx, dy = (x - m.x) / m.rx, (y - m.y) / m.ry
    local a = math.atan2(dy, dx)
    if dx * dx + dy * dy < 1 + 0.18 * math.sin(3 * a + m.k) then return true end
  end
  return false
end
sq.high = high

local function clear_box(s, cx, cy, hw, hh)
  for _, e in pairs(s.find_entities_filtered{area = {{cx - hw, cy - hh}, {cx + hw, cy + hh}}, type = {"tree", "simple-entity", "cliff"}}) do
    if e.valid then e.destroy() end
  end
end

-- The town's garrison building: its saloon (by name), else the one with the most seats nearest the town's middle.
local function the_saloon()
  local best, bs
  for _, e in pairs(storage.town_buildings or {}) do
    if e.valid then
      local p = e.position
      local seats = garrison.seats(e) or 0
      local score = (e.name:find("saloon") and 1000 or 0) + seats * 10 - ((p.x - sq.TOWN.x) ^ 2 + (p.y - sq.TOWN.y) ^ 2) / 100
      if seats > 0 and (not bs or score > bs) then best, bs = e, score end
    end
  end
  return best
end

function sq.start(seed, difficulty)
  rng.init(seed)
  common.lay(sq.tile_at, HALF)
  local ramps = {}
  for _, m in ipairs(sq.MESAS) do ramps[#ramps + 1] = {x = m.ramp.x, y = m.ramp.y, r = 6} end
  relief.lay(game.surfaces.nauvis, high, HALF, ramps)
  if not game.forces[G] then game.create_force(G) end
  if not game.forces[C] then game.create_force(C) end
  local fp, fc = game.forces[P], game.forces[C]
  fp.set_friend(fc, true); fc.set_friend(fp, true)
  fp.set_cease_fire(fc, true); fc.set_cease_fire(fp, true)
  production.set_faction(P, "engineer")
  production.set_faction(G, "grubstake")
  local d = derricks.add({x = sq.DERRICK.x, y = sq.DERRICK.y})
  -- The squad.
  local squad = {}
  for i = 0, 3 do squad[#squad + 1] = common.unit("ert-trooper", {sq.START.x + 4, sq.START.y - 3 + i * 2}, P) end
  local engineers = {common.unit("ert-engineer", {sq.START.x, sq.START.y}, P)}
  -- The company surveyor up the road, walking toward the town (the staged demonstration's victim).
  local surveyor = common.unit("ert-engineer", {-104, ROAD_Y}, C, {kind = "move", pos = {x = -80, y = ROAD_Y}, radius = 2})
  -- (One buggy: two on the road killed six troopers in ten seconds, scenario squatters; a tutorial's squad cannot
  -- answer two.)
  -- (At -10, inside the trees' band's edge: from -18, its run at the surveyor crossed the band.)
  local buggies = {common.unit("ert-buggy", {-66, -10}, G)}
  ledger.set(P, 0)
  ledger.set(G, 0)
  storage.mission = {name = "squatters", seed = seed, started = game.tick, player = P, ai = G, squad = squad, engineers = engineers,
    surveyor = surveyor, buggies = buggies, derrick = d, since = {}, lanes = {},
    allowed = {["ert-trooper"] = true, ["ert-engineer"] = true}}
end

-- After the dressing (campaign.lua): the town, its saloon garrisoned, and the field office with its squatters, each on
-- ground cleared of the dressing's trees and rocks.
sq.TOWN_SEED = 11
function sq.decorate(s, seed)
  local m = storage.mission
  clear_box(s, sq.TOWN.x, sq.TOWN.y, 26, 26)
  -- (Its buildings off the road through it: laid after the dressing, they stood on the road, the valley's shot. A
  -- building's middle kept 6 from the road's line, a building's half depth and the road's half width.)
  local keep = {}
  for _, g in ipairs((storage.terrain and storage.terrain.roads) or {}) do
    local a, b = g[1], g[2]
    local len = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
    for t = 0, len, 2 do
      local x, y = a.x + (b.x - a.x) * t / math.max(len, 1), a.y + (b.y - a.y) * t / math.max(len, 1)
      if math.abs(x - sq.TOWN.x) < 40 and math.abs(y - sq.TOWN.y) < 40 then keep[#keep + 1] = {x = x, y = y, r = 6} end
    end
  end
  local half = storage.terrain and storage.terrain.half
  local _, _, streets = town.lay(s, sq.TOWN.x, sq.TOWN.y, 3, 3, sq.TOWN_SEED, false, keep, "western", half and {half = half})
  -- (Its streets the kit's road cells, with the main road's: where they meet, one junction.)
  if streets and storage.terrain.cells then
    for _, c in ipairs(streets) do table.insert(storage.terrain.cells, c) end
    m.town_streets = #streets
  end
  m.saloon = the_saloon()
  if m.saloon then
    local p = m.saloon.position
    m.hands_saloon = {}
    for i = 0, 1 do m.hands_saloon[#m.hands_saloon + 1] = common.unit("ert-shotgun-hand", {p.x + i * 2, p.y + 8}, G) end
    garrison.send(m.hands_saloon, m.saloon)
  end
  -- The company's field office: an abandoned barracks and generator, neutral, three hands squatting with a scrap cannon.
  clear_box(s, sq.OFFICE.x, sq.OFFICE.y, 18, 16)
  m.barracks = base.place("neutral", "ert-barracks", {x = sq.OFFICE.x, y = sq.OFFICE.y - 7})
  m.generator = base.place("neutral", "ert-generator", {x = sq.OFFICE.x + 9, y = sq.OFFICE.y + 6})
  -- (Destructible, as any building: the author's play test, 2026-12-05, of troopers force-fired at the generator
  -- standing idle under a red order line. Destroyed before it is the player's, the mission is lost, sq.result. Each
  -- with its blocker, the town buildings' way (blockers.lua): destructible with none, the generator was chewed by men
  -- walking past it, 3615 in hits in three minutes, the engine's pathfinder planning through it, squatters part=3.)
  for _, id in ipairs({m.barracks, m.generator}) do local e = registry.get(id); if e then blockers.add(e) end end
  -- (Three squatters: five, with three answering hands, met a squad of four or five, scenario squatters. The assay
  -- office is not garrisoned: garrisoned too, it shot the squad passing on, an objective no one had set.)
  m.squatters = {}
  for i = 0, 2 do m.squatters[#m.squatters + 1] = common.unit("ert-shotgun-hand", {sq.OFFICE.x - 6 + i * 3, sq.OFFICE.y + 2}, G) end
  for _, id in ipairs(m.squatters) do registry.order(id, {kind = "guard", target = m.barracks}) end
  m.cannon = base.place(G, "ert-scrap-cannon", {x = sq.OFFICE.x - 12, y = sq.OFFICE.y + 1})
  -- (Its power: a shack behind the office. Unpowered, the cannon had stood dark and silent from the start, and the
  -- rocket trooper sent for it had nothing to answer; now it is the first lesson in power, C&C's: the shack down, the
  -- cannon dark, the briefing says so.)
  m.shack = base.place(G, "ert-power-shack", {x = sq.OFFICE.x + 20, y = sq.OFFICE.y - 12})
  -- The office a company compound, not a hamlet (the author, 2026-12-02): walled round its barracks, generator and
  -- cannon, 4 tiles clear of them, on a concrete pad; the gateway west where the road comes in; a breach in the north
  -- wall, the flank's way in once the shack is down. The shack stands outside, rigged by Grubstake.
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, id in ipairs({m.barracks, m.generator}) do
    local e = registry.get(id)
    if e then
      local bb = e.bounding_box
      x0, y0 = math.min(x0, bb.left_top.x), math.min(y0, bb.left_top.y)
      x1, y1 = math.max(x1, bb.right_bottom.x), math.max(y1, bb.right_bottom.y)
    end
  end
  x0 = math.min(x0, sq.OFFICE.x - 13)
  local box = {math.floor(x0) - 3, math.floor(y0) - 3, math.ceil(x1) + 2, math.ceil(y1) + 2}
  -- (Its west wall on a side of the road grid's cells: off it, the road's last cell ended a tile short of the gate, the
  -- shot.)
  local grid_half = storage.terrain and storage.terrain.half
  if grid_half then box[1] = box[1] - ((box[1] + grid_half) % 4) end
  -- (The gateway where the road crosses the west wall, else the road's line.)
  local gy = ROAD_Y
  for _, g in ipairs((storage.terrain and storage.terrain.roads) or {}) do
    local a, b = g[1], g[2]
    if (a.x - box[1]) * (b.x - box[1]) <= 0 and a.x ~= b.x then gy = a.y + (b.y - a.y) * (box[1] - a.x) / (b.x - a.x) end
  end
  -- (A gateway 4 wide is the tiles at - 2 to at + 1, its middle at's top edge: at the road's line rounded.)
  m.compound = compound.lay(s, box, {gate = {side = "west", at = math.floor(gy + 0.5), width = 4},
    breach = {side = "north", at = math.floor(box[3] - 8), width = 3}, lamps = true, seed = seed,
    footings = {registry.get(m.barracks), registry.get(m.generator)}, poles = true,
    clutter = {{"storage-tank", 1}, {"ert-town-barrels", 5}, {"ert-hulk-buggy", 1}, {"crash-site-spaceship-wreck-small-1", 2}}})
  -- The valley lived in (the author, 2026-12-02): wrecks round the derrick, two fields of hulks where an old fight went
  -- (between the derrick and the town, on the way to the office, and two off the road), and three homesteads off the
  -- road (north-west of the derrick, south-east and north-east of the town), each off the roads and the squad's start.
  local keep = {{x = sq.START.x, y = sq.START.y, r = 22}, {x = sq.OFFICE.x, y = sq.OFFICE.y, r = 24}, {x = sq.TOWN.x, y = sq.TOWN.y, r = 28}}
  sites.derrick_yard(s, sq.DERRICK, seed, false, keep)
  for k, h in ipairs(sq.HULKS) do sites.hulk_field(s, h.x, h.y, 14, 6, seed + k, false, keep) end
  for k, h in ipairs(sq.HOMESTEADS) do
    clear_box(s, h.x, h.y, 14, 10)
    town.lay(s, h.x, h.y, 2, 1, sq.TOWN_SEED + 10 * k, false, nil, "western")
  end
  -- (Its trees indestructible from their making, before any path is asked: the engine's unit pathfinder plans through
  -- what a unit could destroy, and an engineer sent to the office pressed against a lone tree of the road's band for 11
  -- minutes, scenario squatters. Elsewhere trees stay destructible for the vehicles; this mission gives the player none,
  -- and Grubstake's buggy keeps to open ground and the road.)
  for _, e in pairs(s.find_entities_filtered{area = {{-HALF, -HALF}, {HALF, HALF}}, type = "tree"}) do e.destructible = false end
end
-- Its roads in the kit's wagon road, stopped at the compound's wall (its yard is concrete); the company's road, east of
-- the town to the office, gravel (a transition where it changes, on a straight).
sq.ROAD_STYLE = "dirt"
function sq.road_style_at(x, y) if x > sq.TOWN.x + 36 then return "gravel" end return "dirt" end
function sq.road_clip()
  local c = storage.mission and storage.mission.compound
  if not c then return {} end
  return {{c.x0, c.y0, c.x1 + 1, c.y1 + 1}}
end
sq.HULKS = {{x = -30, y = -24}, {x = 66, y = 22}, {x = -112, y = 46}, {x = 30, y = -56}}
sq.HOMESTEADS = {{x = -98, y = -40}, {x = 44, y = 44}, {x = 66, y = -44}}

-- Helpers ------------------------------------------------------------------------------------------------------------
local function m_() return storage.mission end
local function derrick_ours() local m = m_(); local d = storage.derricks.list[m.derrick]; return d and d.owner == P end
local function ours(id) local e = id and registry.get(id); return e and e.valid and e.force.name == P end
local function office_ours() local m = m_(); return ours(m.barracks) and ours(m.generator) end
local function cleared(e) return not (e and e.valid) or #garrison.men(e) == 0 end
local function saloon_cleared() local m = m_(); return m.saloon_seen_full and cleared(m.saloon) end
local function engineers_left()
  local n = 0
  for _, rec in ipairs(registry.each()) do
    if rec.base == "ert-engineer" and rec.e.valid and rec.e.force.name == P then n = n + 1 end
  end
  return n
end
local function near_office()
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "unit" and rec.e.valid and rec.e.force.name == P then
      local q = rec.e.position
      if (q.x - sq.OFFICE.x) ^ 2 + (q.y - sq.OFFICE.y) ^ 2 < 55 * 55 then return true end
    end
  end
  return false
end
local function trained_troopers()
  local c = storage.campaign
  return c and c.stats[P] and c.stats[P].built["ert-trooper"] or 0
end

-- EVA's lines while the squad has no base (the author's play test, 2026-12-05: "Favour available" heard at 3:07, "Low
-- power" at 3:44, the barracks taken before the generator). EVA stays, the company's voice in the field as C&C's in its
-- missions without a base: the field's lines (a unit lost or under fire, the derrick's, reinforcements, the end) and
-- the mission's own are kept; the base's (power, construction, units ready, funds, the base under attack, favours,
-- approaches) wait for the office.
local FIELD = {lost = true, ["units-attack"] = true, ["engineer-attack"] = true, ["derrick-capture"] = true, ["derrick-captured"] = true,
  ["derrick-lost"] = true, ["derrick-attack"] = true, reinforcements = true, ["mission-accomplished"] = true, ["mission-failed"] = true}
function sq.eva_keeps(force, kind)
  local m = m_()
  if force ~= P or FIELD[kind] or not (m and m.name == "squatters") then return true end
  return m.yours_at ~= nil
end

-- The squatters roused (the author's play test, 2026-12-05). They stood guard by the barracks and shot what came within
-- their 10 of range: an engineer at the barracks' north side stood 14 from them and took it (squatters part=5). Now,
-- once Grubstake sees a man of the player's inside the compound's walls, or the player hurts a squatter, the cannon or
-- the shack, every hand at the office goes for the player's men it sees within ROUSE_R of the office, an engineer
-- first; with none in its sight, back to guard. What Grubstake sees is its sight's (sight.visible), never more.
local ROUSE_R = 40
local function defenders(m)
  local out = {}
  for _, list in ipairs({m.squatters or {}, m.answer or {}}) do
    for _, id in ipairs(list) do if registry.get(id) then out[#out + 1] = id end end
  end
  return out
end
local function hit_by_player(id)
  local _, rec = registry.get(id)
  local h = rec and rec.hit
  if not (h and game.tick - h.tick <= 90) then return false end
  local c = registry.get(h.by)
  return c ~= nil and c.force.name == P
end
local function rouse_why(m)
  local c = m.compound
  if c then
    for _, rec in ipairs(registry.each()) do
      if rec.kind == "unit" and rec.e.valid and rec.e.force.name == P then
        local q = rec.e.position
        if q.x >= c.x0 - 1 and q.x <= c.x1 + 2 and q.y >= c.y0 - 1 and q.y <= c.y1 + 2 and sight.visible(G, q.x, q.y) then return "inside" end
      end
    end
  end
  for _, id in ipairs(defenders(m)) do if hit_by_player(id) then return "hit" end end
  -- (A building keeps no record of its hits, stances.on_hit's are units': the cannon or the shack hurt at all, only the
  -- player can have hurt it.)
  for _, id in ipairs({m.cannon, m.shack}) do local e = id and registry.get(id); if e and e.health < e.max_health then return "hit" end end
  if m.shack and not registry.get(m.shack) then return "shack" end
end
local function hunt(m)
  local seen = {}
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "unit" and rec.e.valid and rec.e.force.name == P then
      local q = rec.e.position
      if (q.x - sq.OFFICE.x) ^ 2 + (q.y - sq.OFFICE.y) ^ 2 <= ROUSE_R * ROUSE_R and sight.visible(G, q.x, q.y) then seen[#seen + 1] = rec end
    end
  end
  for _, id in ipairs(defenders(m)) do
    local e, rec = registry.get(id)
    local p = e.position
    local best, bs
    for _, t in ipairs(seen) do
      local q = t.e.position
      local s = (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 - (shared.CAPTURERS[t.base] and 1e4 or 0)
      if not bs or s < bs then best, bs = t, s end
    end
    local cur = rec.spec and rec.spec.kind == "attack" and rec.spec.target
    if best then
      if cur ~= best.id then registry.order(id, {kind = "attack", target = best.id}) end
    elseif not (rec.spec and rec.spec.kind == "guard") and m.barracks and registry.get(m.barracks) then
      registry.order(id, {kind = "guard", target = m.barracks})
    end
  end
end

local TRIGGERS = {
  -- The run-down shown: the road there seen for a while and the camera to it and back (the surveyor is the company's,
  -- not the player's: nothing of the player's sees it).
  {id = "show", when = function(m) return game.tick - m.started >= 9 * 60 end,
    act = function(m)
      sight.timed(P, -76, -6, 26, game.tick + 13 * 60)
      for _, p in pairs(game.connected_players) do if p.force.name == P then beats.pan(p, {x = -78, y = -2}, {go = 1.2, hold = 6, back = 1.2}) end end
    end},
  -- The staged demonstration: a buggy runs down the surveyor on the road (a crusher told to attack infantry drives at
  -- it), and the foreman says why.
  {id = "run-down", when = function(m) return game.tick - m.started >= 12 * 60 end,
    act = function(m) if registry.get(m.surveyor) and registry.get(m.buggies[1]) then registry.order(m.buggies[1], {kind = "attack", target = m.surveyor}) end end},
  {id = "foreman", when = function(m) return game.tick - m.started >= 18 * 60 end,
    act = function(m)
      eva.line(P, "squatters-foreman")
      m.since.derrick = beats.announce(P, {line = "squatters-derrick", pos = sq.DERRICK, label = {"ert.goal-squatters-derrick"}, radius = 8})
    end},
  -- (Off east after the run-down, both buggies on the road past the town: the way to the derrick quiet until it is
  -- taken. Patrolling west of the town, the first ran down the squad's engineer at 0:40, a loss before the mission
  -- had begun, scenario squatters.)
  -- (No patrol: its stance re-issued the patrol over the hunt's order, and the buggy met the squad on the road east of
  -- town instead of coming to the derrick; it waits by the town's east end.)
  -- (Then off east and out of the valley, to tell the foreman: the demonstration only. Sent at the derrick, it crushed
  -- four troopers and an engineer in nine seconds, faster than a trooper's range closes, scenario squatters; a squad of
  -- infantry has no answer to a crusher, and the mission's hunt is the shotgun hands'.)
  {id = "off-east", when = function(m) return game.tick - m.started >= 16 * 60 end,
    act = function(m) if registry.get(m.buggies[1]) then registry.order(m.buggies[1], {kind = "move", pos = {x = HALF - 4, y = ROAD_Y}, radius = 4}) end end},
  {id = "gone", when = function(m)
      local e = registry.get(m.buggies[1])
      return m.fired["off-east"] and (not e or e.position.x > HALF - 12)
    end,
    act = function(m) local e = registry.get(m.buggies[1]); if e then registry.forget_id(m.buggies[1]); e.destroy() end end},
  {id = "full", when = function(m) return m.saloon and m.saloon.valid and #garrison.men(m.saloon) > 0 end,
    act = function(m) m.saloon_seen_full = true end},
  -- The derrick's payout: two troopers, a rocket trooper (for the office's scrap cannon) and two engineers by the road (a
-- capture spends the engineer: the derrick took the first, and the office's barracks and generator want one each).
  {id = "derrick", when = function() return derrick_ours() end,
    act = function(m)
      local ids = beats.reinforce(P, {from = {x = -158, y = ROAD_Y}, to = {x = -62, y = 20}, line = "squatters-reinforced",
        units = {{"ert-trooper", 2}, {"ert-rocket-trooper", 1}, {"ert-engineer", 2}}})
      for _, id in ipairs(ids) do local _, rec = registry.get(id); if rec and rec.base == "ert-engineer" then table.insert(m.engineers, id) end end
      -- (The hunt: two shotgun hands from the town's east end at the derrick, for the engineers.)
      -- (Two: four killed three of the squad's four troopers, a shotgun hand beating a trooper one on one.)
      for i = 0, 1 do common.unit("ert-shotgun-hand", {34, 8 + i * 2}, G, {kind = "attackmove", pos = {x = sq.DERRICK.x + 4, y = sq.DERRICK.y - 4}, radius = 4}) end
      local sp = m.saloon and m.saloon.valid and m.saloon.position or sq.TOWN
      m.since.saloon = beats.announce(P, {line = "squatters-saloon", pos = {x = sp.x, y = sp.y}, label = {"ert.goal-squatters-saloon"}, radius = 7})
    end},
  -- The saloon cleared: the objective changes, visibly; the camera to the office and back.
  {id = "office", when = function() return saloon_cleared() end,
    act = function(m)
      m.since.office = beats.announce(P, {line = "squatters-office", pos = sq.OFFICE, label = {"ert.goal-squatters-office"}, radius = 18})
      -- (The shack shown with it: the way to the office is past the cannon, and the way round it is the shack.)
      local sh = m.shack and registry.get(m.shack)
      if sh then m.since.shack = beats.announce(P, {pos = {x = sh.position.x, y = sh.position.y}, label = {"ert.goal-squatters-shack"}, radius = 5}) end
      for _, p in pairs(game.connected_players) do if p.force.name == P then beats.pan(p, sq.OFFICE, {go = 1.2, hold = 2.5, back = 1.2}) end end
    end},
  -- Grubstake answers the squad's approach to the office: two shotgun hands from the east.
  {id = "answer", when = function(m) return m.since.office and near_office() end,
    act = function(m)
      eva.line(P, "squatters-answer")
      m.answer = beats.reinforce(G, {from = {x = HALF - 2, y = ROAD_Y}, to = {x = sq.OFFICE.x - 10, y = ROAD_Y}, units = {{"ert-shotgun-hand", 2}}})
    end},
  -- The office yours: credits, and the last objective.
  {id = "yours", when = function() return office_ours() end,
    act = function(m)
      ledger.add(P, 600, "mission")
      -- (The compound the player's: its walls theirs, its gateway shut by their gates.)
      if m.compound then compound.hand_over(m.compound, P) end
      m.yours_at = game.tick
      m.trained0 = trained_troopers()
      m.since.train = beats.announce(P, {line = "squatters-yours", pos = {x = sq.OFFICE.x, y = sq.OFFICE.y - 7}, label = {"ert.goal-squatters-train"}, radius = 8})
    end},
}

function sq.tick(tick)
  local m = m_()
  if not m or m.name ~= "squatters" or m.result or tick % 60 ~= 5 then return end
  common.triggers(TRIGGERS, m)
  -- (The squatters roused, then hunting what they see, until the office is the player's.)
  if not m.yours_at then
    if not m.roused then
      local why = rouse_why(m)
      if why then m.roused = {tick = tick, why = why} end
    end
    if m.roused then hunt(m) end
  end
  local r = sq.result()
  if r then m.result, m.ended = r, tick end
end

function sq.objectives()
  local m = m_()
  local list = {}
  if m.since.derrick then list[#list + 1] = {text = {"ert.goal-squatters-derrick"}, done = derrick_ours(), since = m.since.derrick} end
  if m.since.saloon then list[#list + 1] = {text = {"ert.goal-squatters-saloon"}, done = saloon_cleared(), since = m.since.saloon} end
  if m.since.shack then list[#list + 1] = {text = {"ert.goal-squatters-shack"}, done = not (m.shack and registry.get(m.shack)), since = m.since.shack, optional = true} end
  if m.since.office or m.lost_why then list[#list + 1] = {text = {"ert.goal-squatters-office"}, done = office_ours(), failed = m.lost_why ~= nil, since = m.since.office} end
  if m.since.train then list[#list + 1] = {text = {"ert.goal-squatters-train"}, done = m.result == "won", since = m.since.train} end
  list[#list + 1] = {text = {"ert.goal-squatters-engineer"}, failed = engineers_left() == 0 and not office_ours()}
  -- (The surveyor is the company's: his death is not the player's loss.)
  local lost_own = storage.campaign and storage.campaign.stats[P] and storage.campaign.stats[P].lost["ert-engineer"] or 0
  list[#list + 1] = {text = {"ert.goal-no-engineer-lost"}, done = m.result == "won" and lost_own == 0, failed = lost_own > 0, optional = true}
  local minutes = (game.tick - m.started) / 3600
  list[#list + 1] = {text = {"ert.goal-par", sq.par}, done = m.result == "won" and minutes <= sq.par, failed = minutes > sq.par, optional = true}
  return list
end

function sq.result()
  local m = m_()
  if not m or m.name ~= "squatters" then return nil end
  if m.yours_at and trained_troopers() > (m.trained0 or 0) then return "won" end
  -- (A building of the office destroyed before it is the player's: nothing left to take. Its reason under the banner.)
  if not m.yours_at then
    for _, k in ipairs({"barracks", "generator"}) do
      if m[k] and not registry.get(m[k]) then m.lost_why = {"ert.lost-squatters-" .. k}; return "lost" end
    end
  end
  -- (No engineer left before the office is yours: nothing can take it. Not in the tick between the derrick's capture,
  -- which spends the first engineer, and its payout's: the mission was lost at 0:42 so.)
  if not office_ours() and engineers_left() == 0 and (m.fired and m.fired.derrick or not derrick_ours()) then return "lost" end
  local any = false
  for _, rec in ipairs(registry.each()) do if rec.kind == "unit" and rec.e.valid and rec.e.force.name == P then any = true; break end end
  if not any and not office_ours() then return "lost" end
end

function sq.debrief(force)
  local m = m_()
  local out = {}
  local function at(t) return t and string.format("%d:%02d", math.floor((t - m.started) / 3600), math.floor((t - m.started) / 60) % 60) or "-" end
  out[#out + 1] = {"ert.debrief-squatters-office", at(m.yours_at)}
  return out
end


return sq
