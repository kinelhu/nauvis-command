-- Mission 3, "Pact" (docs/reviews/2026-11-28-prototype-consult.md, section 4): a third party as a weapon. The player
-- south-west, Grubstake north-east, three nests on the diagonal between. Grubstake's pacifier antennas hold a cease
-- fire between it and the wild; the forward one points the nests' raids at the player. With both down the pact is
-- broken and the nests turn on Grubstake.
local registry = require("scripts.registry")
local base = require("scripts.base")
local ledger = require("scripts.ledger")
local derricks = require("scripts.derricks")
local production = require("scripts.production")
local brain = require("scripts.ai.brain")
local rng = require("scripts.rng")
local eva = require("scripts.eva")
local wild = require("scripts.wild")
local common = require("scripts.missions.common")

local pact = {}

pact.title = "Prototype: Pact"
pact.next = nil
pact.par = 28
pact.briefing = {
  "Grubstake has struck a deal with the nests on this plateau. They leave its convoys alone and attack yours.",
  "Two pacifier antennas keep the deal: one at a forward post in the north, one inside Grubstake's base. The forward one turns the nests on you.",
  "Build walls, then find the antennas and destroy them. Without the antennas, the nests turn on whoever has been digging in their ground.",
}

local ore = require("scripts.ore")
local HALF = 240
pact.DERRICKS = {{-150, 120}, {-100, 30}, {-25, 25}, {60, 110}, {120, -60}}
pact.NESTS = {{-75, -75}, {0, 0}, {75, 75}}
pact.A1, pact.A2 = {x = 60, y = -60}, {x = 170, y = -150}
pact.PLAYER_HOME, pact.AI_HOME = {x = -185, y = 170}, {x = 185, y = -170}
pact.ORE = {x = 140, y = -100, size = 6, amount = 3000}
pact.ORE_PLAYER = {x = -145, y = 95, size = 6, amount = 3000}
-- Its fields (ore.lua's kinds; not symmetric, so each side's listed): a home field by each base, the far pair above, a
-- rich field between the middle nests.
pact.FIELDS = {{kind = "home", x = -162, y = 140}, {kind = "home", x = 158, y = -146},
  {kind = "far", x = pact.ORE.x, y = pact.ORE.y}, {kind = "far", x = pact.ORE_PLAYER.x, y = pact.ORE_PLAYER.y},
  {kind = "rich", x = 30, y = 30}}
local P, G = "player", "foe"

function pact.tile_at(x, y)
  if math.abs(x) > HALF or math.abs(y) > HALF then return "out-of-map" end
  if x + y < -205 or x + y > 205 then return (x + y < -225 or x + y > 225) and "deepwater" or "water" end
  return "grass-1"
end

function pact.spots()
  return {player = pact.PLAYER_HOME, ai = pact.AI_HOME, derricks = pact.DERRICKS, ore = pact.ORE, ore_player = pact.ORE_PLAYER,
    ores = ore.spots(pact.FIELDS)}
end

local function antenna(n) return base.count(G, "ert-antenna") >= n end
local function antennas_at()
  local up = {}
  for _, b in ipairs(base.list(G)) do if b.name == "ert-antenna" and b.e.valid then up[#up + 1] = b.e.position end end
  return up
end
local function standing(pos)
  for _, q in ipairs(antennas_at()) do if (q.x - pos.x) ^ 2 + (q.y - pos.y) ^ 2 < 25 then return true end end
  return false
end

function pact.start(seed, difficulty)
  rng.init(seed)
  common.lay(pact.tile_at, HALF)
  local s = game.surfaces.nauvis
  for _, p in ipairs(pact.DERRICKS) do derricks.add({x = p[1], y = p[2]}) end
  -- (And the Engineer's at the point mirror, as slice.lua lays it.)
  ore.lay(s, pact.FIELDS)
  if not game.forces[G] then game.create_force(G) end
  -- The player, south-west.
  local h = pact.PLAYER_HOME
  common.building("ert-command-post", h, P)
  common.building("ert-generator", {h.x, h.y + 8}, P)
  -- (Two: one gives 10, and the barracks and the vehicle bay draw 13; the window showed Pact begun on low power.)
  common.building("ert-generator", {h.x - 9, h.y + 8}, P)
  common.building("ert-barracks", {h.x + 11, h.y - 8}, P)
  common.building("ert-vehicle-bay", {h.x + 12, h.y + 6}, P)
  for i = 0, 3 do common.unit("ert-trooper", {h.x + 22, h.y - 6 + i * 2}, P) end
  for i = 0, 1 do common.unit("ert-rocket-trooper", {h.x + 24, h.y + 2 + i * 2}, P) end
  common.unit("ert-engineer", {h.x + 20, h.y + 4}, P)
  common.unit("ert-gun-buggy", {h.x + 26, h.y - 2}, P)
  ledger.set(P, 5000)
  -- Grubstake, north-east: its base on its template, a radar mast, both antennas, the forward post.
  production.set_faction(G, "grubstake")
  common.building("ert-claim-office", pact.AI_HOME, G)
  brain.start(G, "grubstake", P, h, difficulty)
  for _, name in ipairs({"ert-power-shack", "ert-power-shack", "ert-power-shack", "ert-refinery", "ert-motor-pool",
      "ert-bunkhouse", "ert-radar-mast"}) do
    brain.establish(G, name)
  end
  common.building("ert-antenna", pact.A2, G)
  common.building("ert-antenna", pact.A1, G)
  common.building("ert-scrap-cannon", {pact.A1.x - 6, pact.A1.y + 6}, G)
  common.building("ert-power-shack", {pact.A1.x + 6, pact.A1.y - 4}, G)
  for i = 0, 3 do common.unit("ert-shotgun-hand", {pact.A1.x - 4 + i * 2, pact.A1.y + 10}, G) end
  for _ = 1, 2 do production.spawn_now(G, "vehicles", "ert-ore-truck") end
  for _ = 1, 6 do production.spawn_now(G, "infantry", "ert-shotgun-hand") end
  for _ = 1, 2 do production.spawn_now(G, "vehicles", "ert-buggy") end
  ledger.set(G, 4000)
  -- K5, Grubstake's from the start.
  derricks.set_owner(storage.derricks.list[5], G)
  -- The wild: three nests on the diagonal, at peace with Grubstake.
  for _, n in ipairs(pact.NESTS) do wild.add_nest({x = n[1], y = n[2]}) end
  wild.pact(G, true)
  storage.mission = {name = "pact", seed = seed, started = game.tick, player = P, ai = G, half = HALF,
    lanes = {{x = -37, y = -37}, {x = 37, y = 37}}, raid_size = 8, raids = 0}
end

local function minutes(m) return (game.tick - m.started) / 3600 end

local TRIGGERS = {
  {id = "hello", when = function(m) return minutes(m) >= 0.5 end, act = function() eva.line(P, "pact-hello") end},
  {id = "jumper", when = function(m) return minutes(m) >= 4 end,
    act = function(m)
      local k2 = storage.derricks.list[2]
      local from = {x = pact.A1.x, y = pact.A1.y + 14}
      m.jumper = common.unit("ert-claim-jumper", from, G, {kind = "capture", target = k2.id})
      for i = 0, 2 do common.unit("ert-shotgun-hand", {from.x + 2 + i * 2, from.y + 2}, G, {kind = "attackmove", pos = k2.pos}) end
    end},
  {id = "jumper-seen", when = function(m)
      local e = m.jumper and registry.get(m.jumper)
      local k2 = storage.derricks.list[2].pos
      return e and (e.position.x - k2.x) ^ 2 + (e.position.y - k2.y) ^ 2 < 1600
    end, act = function() eva.line(P, "pact-jumpers") end},
  {id = "stirring", when = function(m) return minutes(m) >= 5.5 and standing(pact.A1) end, act = function() eva.line(P, "pact-stirring") end},
  {id = "a1-down", when = function(m) return m.fired.hello and not standing(pact.A1) end,
    act = function() eva.line(P, "pact-a1") end},
  {id = "broken", when = function(m) return m.fired.hello and not antenna(1) end,
    act = function(m)
      m.broken = game.tick
      wild.pact(G, false)
      eva.line(P, "pact-broken")
      eva.line(P, "pact-call-off")
    end},
}

function pact.tick(tick)
  local m = storage.mission
  if not m or m.name ~= "pact" or m.result then return end
  wild.tick(tick)
  if tick % 60 ~= 5 then return end
  common.triggers(TRIGGERS, m)
  local t = minutes(m)
  -- The timed raids on the player, while the forward antenna stands: from 6:00, every 4 minutes, N1 and N2 in turn,
  -- two more each time.
  if standing(pact.A1) and t >= 6 and (not m.next_raid or game.tick >= m.next_raid) then
    local nest = (m.raids % 2 == 0) and 1 or 2
    wild.raid(nest, m.raid_size, P)
    m.raids, m.raid_size, m.next_raid = m.raids + 1, m.raid_size + 2, game.tick + 4 * 3600
  end
  -- With the pact broken: each nest sends ten at Grubstake's nearest building at once and every two minutes.
  if m.broken and (not m.next_revenge or game.tick >= m.next_revenge) then
    for i = 1, #pact.NESTS do wild.raid(i, 10, G) end
    m.next_revenge = game.tick + 2 * 3600
  end
  local r = pact.result()
  if r then m.result, m.ended = r, tick end
end

function pact.objectives()
  local m = storage.mission
  local held = derricks.held(P)
  m.most_held = math.max(m.most_held or 0, held)
  return {
    {text = {"ert.goal-claim-office"}, done = base.count(G, "ert-claim-office") == 0},
    {text = {"ert.goal-command-post"}, failed = base.count(P, "ert-command-post") == 0},
    {text = {"ert.goal-antennas", 2 - base.count(G, "ert-antenna")}, done = not antenna(1), optional = true},
    {text = {"ert.goal-derricks", held}, done = m.most_held >= 3, optional = true},
  }
end

function pact.result()
  local m = storage.mission
  if not m or m.name ~= "pact" then return nil end
  if base.count(G, "ert-claim-office") == 0 then return "won" end
  if base.count(P, "ert-command-post") == 0 then return "lost" end
end

function pact.debrief(force)
  local m = storage.mission
  local out = {}
  out[#out + 1] = {"ert.debrief-pact-wild", wild.lost(G)}
  if m.broken then
    local t = m.broken - m.started
    out[#out + 1] = {"ert.debrief-pact-broken", string.format("%d:%02d", math.floor(t / 3600), math.floor(t / 60) % 60)}
  end
  return out
end

return pact
