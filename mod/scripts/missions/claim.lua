-- Mission 1, "Claim" (docs/reviews/2026-11-28-prototype-consult.md, section 4): capture, the derrick's trickle, the
-- infantry tab. A valley west to east, a river with two fords, a pond before Grubstake's survey camp. Capture the
-- three derricks; then the survey mast shows, and its fall wins. The camp's AI guards, and its two buggies hunt the
-- first derrick taken; each capture sets the camp on, as the consult's events have it.
local registry = require("scripts.registry")
local base = require("scripts.base")
local ledger = require("scripts.ledger")
local derricks = require("scripts.derricks")
local production = require("scripts.production")
local brain = require("scripts.ai.brain")
local rng = require("scripts.rng")
local eva = require("scripts.eva")
local common = require("scripts.missions.common")

local claim = {}

claim.title = "Prototype: Claim"   -- (the slice's first mission, kept: no longer act one's numbering, 2026-12-04)
claim.next = "trucks"
claim.par = 12
claim.briefing = {
  "A valley with oil and nothing else. Grubstake's surveyors got here first and have not claimed anything yet.",
  {"ert.brief-claim-capture"},
  "Keep troopers with your engineers: Grubstake's buggies hunt them. Once the valley is yours, find the survey camp and destroy its mast.",
}

local HALF = 225
claim.DERRICKS = {{-120, 40}, {-15, -75}, {30, 85}}
local P, G = "player", "foe"
local MAST = {x = 180, y = 15}
-- The river's two fords: where a road crosses it (scripts/missions/terrain.lua).
-- (A bank each side of each ford, 12 tiles off the river's middle: kept clear of trees, scripts/missions/terrain.lua.)
claim.PASSES = {{x = -30 + 0.25 * -70 - 12, y = -70}, {x = -30 + 0.25 * -70 + 12, y = -70},
  {x = -30 + 0.25 * 75 - 12, y = 75}, {x = -30 + 0.25 * 75 + 12, y = 75}}

function claim.tile_at(x, y)
  if math.abs(x) > HALF or math.abs(y) > HALF then return "out-of-map" end
  if y < -120 or y > 130 then return "water" end
  -- The river, 16 wide, but for its two fords.
  if math.abs(x - (-30 + 0.25 * y)) < 8 then
    local ford = (math.abs(y + 70) < 6) or (math.abs(y - 75) < 6)
    if not ford then return "water" end
  end
  local dx, dy = (x - 95) / 30, (y - 10) / 45
  if dx * dx + dy * dy <= 1 then return dx * dx + dy * dy <= 0.5 and "deepwater" or "water" end
  return "grass-1"
end

function claim.spots() return {player = {x = -185, y = 20}, ai = MAST, derricks = claim.DERRICKS, ore = {x = 0, y = 0}} end

function claim.start(seed, difficulty)
  rng.init(seed)
  common.lay(claim.tile_at, HALF)
  for _, p in ipairs(claim.DERRICKS) do derricks.add({x = p[1], y = p[2]}) end
  if not game.forces[G] then game.create_force(G) end
  common.building("ert-command-post", {-185, 20}, P)
  common.building("ert-generator", {-185, 29}, P)
  common.building("ert-barracks", {-174, 12}, P)
  for i = 0, 3 do common.unit("ert-trooper", {-170, 18 + i * 2}, P) end
  common.unit("ert-engineer", {-168, 26}, P)
  ledger.set(P, 3000)
  production.set_faction(G, "grubstake")
  common.building("ert-radar-mast", MAST, G)
  common.building("ert-power-shack", {190, 8}, G)
  common.building("ert-power-shack", {190, 22}, G)
  common.building("ert-bunkhouse", {180, 28}, G)
  common.building("ert-scrap-cannon", {166, 15}, G)
  local hands, buggies = {}, {}
  for i = 0, 3 do hands[#hands + 1] = common.unit("ert-shotgun-hand", {160, 12 + i * 2}, G) end
  for i = 0, 1 do buggies[#buggies + 1] = common.unit("ert-buggy", {170 + i * 3, 30}, G) end
  storage.mission = {name = "claim", seed = seed, started = game.tick, player = P, ai = G, hands = hands, buggies = buggies,
    captures = {}, lanes = {}, allowed = {["ert-generator"] = true, ["ert-trooper"] = true, ["ert-engineer"] = true}}
  brain.start(G, "grubstake", P, {x = -185, y = 20}, difficulty, "camp")
end

local function held() return (derricks.held(P)) end
local function engineers()
  local n = 0
  for _, rec in ipairs(registry.each()) do if rec.base == "ert-engineer" and rec.e.force.name == P then n = n + 1 end end
  return n
end
local function mast_down() return base.count(G, "ert-radar-mast") == 0 end

local TRIGGERS = {
  {id = "hello", when = function(m) return game.tick - m.started >= 20 * 60 end,
    act = function() eva.line(P, "claim-hello") end},
  {id = "first", when = function(m) return held() >= 1 end, act = function(m) m.first_at = game.tick end},
  {id = "hunt", when = function(m) return m.first_at and game.tick - m.first_at >= 20 * 60 end,
    act = function(m)
      local d
      for _, x in ipairs(storage.derricks.list) do if x.owner == P then d = x end end
      for _, id in ipairs(m.buggies) do if registry.get(id) then registry.order(id, {kind = "attackmove", pos = d and d.pos or {x = 0, y = 0}}) end end
      m.hunting = game.tick
    end},
  {id = "second", when = function() return held() >= 2 end,
    act = function(m)
      local d
      for _, x in ipairs(storage.derricks.list) do if x.owner == P then d = x end end
      for _, id in ipairs(m.hands) do if registry.get(id) then registry.order(id, {kind = "attackmove", pos = d.pos}) end end
    end},
  {id = "third", when = function() return held() >= 3 end,
    act = function(m)
      m.third_at = game.tick
      eva.line(P, "claim-camp")
      -- The camp's place pinged: a red ring over the fog for 15 s.
      rendering.draw_circle{color = {1, 0.2, 0.15}, radius = 14, width = 6, filled = false, target = MAST, surface = game.surfaces.nauvis,
        forces = {P}, time_to_live = 15 * 60, render_layer = "210"}
      rendering.draw_text{text = {"ert.goal-mast"}, target = {MAST.x, MAST.y - 18}, surface = game.surfaces.nauvis, forces = {P},
        color = {1, 0.4, 0.3}, scale = 2, alignment = "center", time_to_live = 15 * 60, render_layer = "210"}
    end},
  {id = "reinforce", when = function(m) return m.third_at and game.tick - m.third_at >= 60 * 60 end,
    act = function(m)
      for i = 0, 2 do common.unit("ert-shotgun-hand", {220, 56 + i * 2}, G, {kind = "attackmove", pos = {x = 165, y = 20}}) end
      common.unit("ert-buggy", {220, 64}, G, {kind = "attackmove", pos = {x = 168, y = 26}})
    end},
}

function claim.tick(tick)
  local m = storage.mission
  if not m or m.name ~= "claim" or m.result or tick % 60 ~= 3 then return end
  common.triggers(TRIGGERS, m)
  for _, d in ipairs(storage.derricks.list) do
    if d.owner == P and not m.captures[d.n] then m.captures[d.n] = game.tick end
  end
  local r = claim.result()
  if r then m.result, m.ended = r, tick end
end

function claim.objectives()
  local m = storage.mission
  local minutes = (game.tick - m.started) / 3600
  local list = {{text = {"ert.goal-derricks-3", held()}, done = held() >= 3 or m.third_at ~= nil}}
  if m.third_at then list[#list + 1] = {text = {"ert.goal-mast"}, done = mast_down()} end
  list[#list + 1] = {text = {"ert.goal-command-post"}, failed = base.count(P, "ert-command-post") == 0}
  local lost = storage.campaign and storage.campaign.stats[P] and storage.campaign.stats[P].lost["ert-engineer"] or 0
  list[#list + 1] = {text = {"ert.goal-no-engineer-lost"}, done = mast_down() and lost == 0, failed = lost > 0, optional = true}
  list[#list + 1] = {text = {"ert.goal-par", claim.par}, done = mast_down() and minutes <= claim.par, failed = minutes > claim.par, optional = true}
  return list
end

function claim.result()
  local m = storage.mission
  if not m or m.name ~= "claim" then return nil end
  if m.third_at and mast_down() then return "won" end
  if base.count(P, "ert-command-post") == 0 then return "lost" end
  if engineers() == 0 and held() == 0 and ledger.balance(P) < 500 and #production.of(P).infantry.queue == 0 then return "lost" end
end

function claim.debrief(force)
  local m = storage.mission
  local out = {}
  for n, t in pairs(m.captures) do
    out[#out + 1] = {"ert.debrief-capture", n, string.format("%d:%02d", math.floor((t - m.started) / 3600), math.floor((t - m.started) / 60) % 60)}
  end
  local b = ledger.book(force)
  out[#out + 1] = {"ert.debrief-derrick-pay", math.floor(b.earned.derricks or 0)}
  return out
end

return claim
