-- Act one, mission 2, "Pay Dirt" (docs/reviews/2026-12-01-campaign-study.md, "2. Trucks ... kept and given a turn";
-- DESIGN.md, The campaign, redesigned after C&C's): a base build on Trucks's valley (slice.lua lays the map, both bases,
-- the ore and the derricks). Its beats, each once:
--   a sleeping camp: Grubstake's camp works (its trucks haul) but sends nothing until the player's first vehicle is out,
--   or at 5:00 (beats.sleep; C&C's base asleep until the MCV deployed or a deadline);
--   the turn, visible: both its first trucks dead, the foreman moves operations: a second refinery and two trucks at the
--   far field beyond the ridge, shown by a camera pan, the objective changed (beats.announce);
--   the end: its refineries gone and its claim office destroyed.
-- Grubstake's AI plays the rest (its real plan, its waves thinning as its income falls).
--   storage.mission = slice's, name "paydirt", and since = {[objective] = tick}, woke, moved, refinery2
local shared = require("shared")
local registry = require("scripts.registry")
local base = require("scripts.base")
local ore = require("scripts.ore")
local production = require("scripts.production")
local eva = require("scripts.eva")
local beats = require("scripts.missions.beats")
local slice = require("scripts.missions.slice")
local common = require("scripts.missions.common")

local pd = {}

pd.title = "Act one, mission 2: Pay Dirt"
-- (No next: Trucks, its next until 2026-12-04, is a prototype off the campaign's list since, the author's decision.)
pd.next = nil
pd.par = 20
pd.briefing = {
  "Grubstake has dug in on the east side of the valley and pays for its war with ore. Its trucks haul from a field by its camp.",
  "Its camp is quiet for now. It wakes when your first vehicle rolls out, or after five minutes, whichever comes first.",
  "Kill its trucks and its money dries up. Destroy its refinery and its claim office and the valley is yours.",
}
pd.SYMMETRY = slice.SYMMETRY
pd.tile_at = slice.tile_at
pd.spots = slice.spots
pd.decorate = slice.decorate
pd.ROAD_STYLE = slice.ROAD_STYLE
pd.ROAD_FADE = slice.ROAD_FADE
pd.road_clip = slice.road_clip

local P, G = "player", "foe"
local WAKE_AT = 5 * 60   -- seconds

-- Its map (2026-12-03): the generator's river valley on a fixed seed, not Trucks's old valley: a river down the middle
-- forded at the lanes' middles, towns at the fords, roads, points of interest, the far field beyond the river (the
-- operations' new field, on Grubstake's side). The same map every time it is played.
pd.SEED, pd.KIND = 555, "river"

function pd.start(seed, difficulty)
  slice.start(pd.SEED, difficulty, {generate = true, kind = pd.KIND})
  local m = storage.mission
  m.name = "paydirt"
  m.since = {}
  m.fired = {}
  m.started = game.tick
  -- (Asleep: brain.tick skips it; its trucks still haul, trucks.lua.)
  beats.sleep(G, {at = WAKE_AT})
  m.since.refinery = game.tick
end

local function lost(force, name)
  local c = storage.campaign
  return c and c.stats[force] and c.stats[force].lost[name] or 0
end
local function player_vehicle_out()
  for _, rec in ipairs(registry.each_car()) do
    if rec.e.valid and rec.e.force.name == P and shared.HARVESTERS[rec.base] == nil then return true end
  end
  return false
end
local function refineries() return base.count(G, "ert-refinery") end

-- The far field beyond the ridge, the AI's half's (slice.ORES' "far"): where operations move.
local function far_field()
  local best
  for _, f in ipairs(ore.fields()) do
    if f.kind == "far" and f.x > 0 and (not best or f.x > best.x) then best = f end
  end
  return best
end

local TRIGGERS = {
  -- The camp woken by the player's first vehicle (the 5:00 deadline is beats.sleep's own).
  {id = "wake", when = function(m) return beats.asleep(G) and player_vehicle_out() end,
    act = function(m) beats.wake(G, "vehicle") end},
  {id = "awake", when = function(m) return not beats.asleep(G) end,
    act = function(m) m.woke = game.tick; eva.line(P, "paydirt-awake") end},
  -- The turn: its first two trucks dead, the foreman moves operations.
  {id = "moved", when = function(m) return lost(G, "ert-ore-truck") >= 2 end,
    act = function(m)
      local f = far_field()
      if not f then return end
      -- (Free ground alone: base.can_place wants its base's reach, and the far field is out of it: no spot, the scenario.)
      local s = game.surfaces.nauvis
      local spot = ore.spot_by(f, "ert-refinery", {x = f.x + 30, y = f.y},
        function(q) return s.can_place_entity{name = "ert-refinery", position = q, force = G} end)
      if not spot then return end
      m.refinery2 = base.place(G, "ert-refinery", spot)
      for _ = 1, 2 do production.with_harvester(G, "ert-refinery", spot) end
      m.moved = game.tick
      m.since.moved = beats.announce(P, {line = "paydirt-moved", pos = {x = spot.x, y = spot.y}, label = {"ert.goal-paydirt-moved"}, radius = 12})
      for _, p in pairs(game.connected_players) do if p.force.name == P then beats.pan(p, spot, {go = 1.2, hold = 2.5, back = 1.2}) end end
    end},
}

function pd.tick(tick)
  local m = storage.mission
  if not m or m.name ~= "paydirt" or m.result or tick % 60 ~= 7 then return end
  common.triggers(TRIGGERS, m)
  local r = pd.result()
  if r then m.result, m.ended = r, tick end
end

function pd.objectives()
  local m = storage.mission
  local list = {}
  list[#list + 1] = {text = {"ert.goal-paydirt-refinery", refineries()}, done = refineries() == 0, since = m.since.refinery}
  if m.since.moved then list[#list + 1] = {text = {"ert.goal-paydirt-moved"}, done = m.refinery2 == nil or registry.get(m.refinery2) == nil, since = m.since.moved} end
  list[#list + 1] = {text = {"ert.goal-claim-office"}, done = base.count(G, "ert-claim-office") == 0}
  list[#list + 1] = {text = {"ert.goal-command-post"}, failed = base.count(P, "ert-command-post") == 0}
  list[#list + 1] = {text = {"ert.goal-trucks", lost(G, "ert-ore-truck")}, done = lost(G, "ert-ore-truck") >= 4, optional = true}
  local minutes = (game.tick - m.started) / 3600
  list[#list + 1] = {text = {"ert.goal-par", pd.par}, done = m.result == "won" and minutes <= pd.par, failed = minutes > pd.par, optional = true}
  return list
end

-- Won: its refineries gone and its claim office destroyed, or all its buildings (slice's rule). Lost: all the
-- player's (slice's rule: a side is out when its buildings are gone, its defences and walls apart).
function pd.result()
  local m = storage.mission
  if not m or m.name ~= "paydirt" then return nil end
  local function standing(force)
    for _, b in ipairs(base.list(force)) do
      local spec = shared.BUILD[b.name]
      if spec and spec.tab ~= "defenses" and b.e.valid then return true end
    end
    return false
  end
  if (refineries() == 0 and base.count(G, "ert-claim-office") == 0) or not standing(G) then return "won" end
  if not standing(P) then return "lost" end
end

function pd.debrief(force)
  local m = storage.mission
  local function at(t) return t and string.format("%d:%02d", math.floor((t - m.started) / 3600), math.floor((t - m.started) / 60) % 60) or "-" end
  return {{"ert.debrief-trucks", lost(G, "ert-ore-truck")}, {"ert.debrief-paydirt-woke", at(m.woke)}, {"ert.debrief-paydirt-moved", at(m.moved)}}
end

return pd
