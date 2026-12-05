-- An AI force's state and its layers' schedule (DESIGN.md, The opponent's AI). Its layers: belief (belief.lua), economy
-- and build (economy.lua), base planner (planner.lua), military (military.lua), plan and personality (here: one plan,
-- "economy", in the slice). Each layer writes what it decided to the log the debug panel shows.
--   storage.ai[force] = {faction, plan, enemy, enemy_home, facing, personality, started, log = {lines}, roles, wave, ...}
local shared = require("shared")
local belief = require("scripts.ai.belief")
local economy = require("scripts.ai.economy")
local planner = require("scripts.ai.planner")
local military = require("scripts.ai.military")
local rng = require("scripts.rng")
local own = require("scripts.own")
local deploy = require("scripts.deploy")

local brain = {}

local LOG = 40

function brain.init() storage.ai = storage.ai or {} end

brain.on_line = nil   -- set by control.lua: the after-action report's record of its decisions
function brain.log(force, text)
  local a = storage.ai[force]
  if not a then return end
  if brain.on_line then brain.on_line(force, text) end
  local l = a.log
  l[#l + 1] = string.format("%d:%02d %s", math.floor(game.tick / 3600), math.floor(game.tick / 60) % 60, text)
  if #l > LOG then table.remove(l, 1) end
  if storage.diary then
    storage.diary[#storage.diary + 1] = string.format("%d:%02d ai %s: %s", math.floor(game.tick / 3600), math.floor(game.tick / 60) % 60, force, text)
  end
end

-- An AI force starts (a mission's call): its faction, its enemy's force and where that enemy starts (the map's word,
-- as C&C's AI knows where its player begins).
-- Difficulty by the honest knobs alone (DESIGN.md: never hidden income or sight): its reaction, its scouting, how
-- often it misjudges a lane.
local DIFFICULTY = {easy = {reaction = 8, scout_every = 180, misjudge = 0.2}, normal = {reaction = 5, scout_every = 90, misjudge = 0},
  hard = {reaction = 3, scout_every = 60, misjudge = 0}}
function brain.start(force, faction, enemy, enemy_home, difficulty, plan)
  belief.add_force(force)
  -- (A slice's start draws its opening from the seed; a test or a mission may name one; storage.force_plan a test's.)
  if plan == "draw" then
    local list = shared.AI_DRAW[faction] or {"economy"}
    -- (A test's plan only where the faction has one of that name: the mirror match's Engineer draws its own.)
    local forced = storage.force_plan and shared.AI_PLANS[faction][storage.force_plan] and storage.force_plan
    plan = forced or list[rng.int("ai-plan-" .. force, 1, #list)]
  end
  local a = {force = force, faction = faction, plan = plan or "economy", enemy = enemy, enemy_home = enemy_home, started = game.tick,
    personality = {}, log = {}, roles = {}, slots = {}, wave = nil,
    last_wave = nil, earned_at_wave = 0, stats = {waves = 0, retreats = 0, scouts = 0, hunts = 0, dropped = 0}}
  -- (A copy of the defaults: table.deepcopy is the data stage's alone.)
  for k, v in pairs(shared.AI_PERSONALITY) do a.personality[k] = v end
  -- Its temper from the mission's seed (DESIGN.md: reaction 3 to 8 s; the scouting cadence a little either side).
  local r = "ai-" .. force
  local d = DIFFICULTY[difficulty or "normal"] or DIFFICULTY.normal
  a.difficulty = difficulty or "normal"
  a.personality.reaction = d.reaction + rng.int(r, -1, 1)
  a.personality.scout_every = d.scout_every + rng.int(r, -10, 10)
  a.personality.misjudge = d.misjudge
  -- (A plan's own wave and hunt numbers over the defaults.)
  local pl = shared.AI_PLANS[faction] and shared.AI_PLANS[faction][a.plan] or {}
  if pl.wave_min then a.personality.wave_min = pl.wave_min end
  if pl.hunt_reach then a.personality.hunt_reach = pl.hunt_reach end
  storage.ai[force] = a
  local ctx = brain.ctx(force)
  -- (A skirmish's start, RA2's: no headquarters, its vehicle alone. It deploys it at its first tick, brain.tick, and
  -- turns its template then.)
  if own.home(force) then
    planner.orient(ctx)
    planner.adopt(ctx)
  else
    a.undeployed = true
  end
  brain.log(force, "start: " .. faction .. ", plan " .. a.plan .. ", enemy at " .. math.floor(enemy_home.x) .. "," .. math.floor(enemy_home.y))
end

-- Its headquarters vehicle deployed where it stands (C&C's AI deploys its MCV at once), its template turned on the
-- headquarters then. Whether it now has a home.
function brain.deploy_home(force)
  local a = storage.ai[force]
  for _, rec in ipairs(own.units(force)) do
    if shared.DEPLOYS_HQ[rec.base] and rec.e.valid and deploy.into(rec.base, force) == shared.DEPLOYS_HQ[rec.base] then
      local name = rec.base
      if deploy.one(rec.id) then
        a.undeployed = nil
        local ctx = brain.ctx(force)
        planner.orient(ctx)
        planner.adopt(ctx)
        brain.log(force, "deployed its " .. name:gsub("^ert%-", "") .. " into its " .. shared.DEPLOYS_HQ[name]:gsub("^ert%-", ""))
        return true
      end
      if not a.deploy_said then brain.log(force, "no room to deploy its " .. name:gsub("^ert%-", "")); a.deploy_said = true end
    end
  end
  -- (A headquarters standing by another way, a test's or a mission's: its template from it.)
  if own.home(force) then
    a.undeployed = nil
    local ctx = brain.ctx(force)
    planner.orient(ctx)
    planner.adopt(ctx)
    return true
  end
  return false
end

-- A building a mission gives it at its start, put at its template's slot as the planner would (free).
function brain.establish(force, name) return planner.establish(brain.ctx(force), name) end

brain.bark = nil
function brain.ctx(force)
  local a = storage.ai[force]
  -- (bark: its foreman's line to its enemy, set by control.lua; the caller has checked the enemy sees what it is of.)
  -- (f: its faction's pieces, shared.AI_FACTION; a foreman's barks only for a faction that has one.)
  local f = shared.AI_FACTION[a.faction]
  return {force = force, a = a, f = f, plan = shared.AI_PLANS[a.faction][a.plan], log = function(t) brain.log(force, t) end,
    bark = function(key) if brain.bark and f.barks then brain.bark(a.enemy, key) end end}
end

-- Each second, a layer a tick apart (one tick budget: the layers never run in the same tick).
function brain.tick(tick)
  for force, a in pairs(storage.ai) do
    local phase = tick % 60
    -- (A side asleep by a mission's beat, scripts/missions/beats.lua: no economy, no plan, no orders until it wakes.)
    -- (And one making its last stand: its charge is its last order, the military's rally undid it.)
    local asleep = storage.beats and ((storage.beats.asleep and storage.beats.asleep[force]) or (storage.beats.charged and storage.beats.charged[force]))
    -- (Its headquarters vehicle first: nothing else of it runs without a home.)
    if a.undeployed then
      if not asleep and phase == 21 then brain.deploy_home(force) end
    elseif not asleep and (phase == 21 or phase == 22 or phase == 23) then
      local ctx = brain.ctx(force)
      if phase == 21 then economy.tick(ctx, tick)
      elseif phase == 22 then planner.tick(ctx, tick)
      else military.tick(ctx, tick) end
    end
  end
end

function brain.on_unit_born(force, id) local a = storage.ai[force]; if a then military.born(brain.ctx(force), id) end end

-- The panel's lines (ai/panel.lua).
function brain.lines(force)
  local a = storage.ai[force]
  if not a then return {} end
  local s = a.stats
  local out = {string.format("plan %s; waves %d, retreats %d, scouts sent %d, hunts %d, slots dropped %d", a.plan, s.waves,
    s.retreats, s.scouts, s.hunts, s.dropped)}
  for _, l in ipairs(military.lines(brain.ctx(force))) do out[#out + 1] = l end
  out[#out + 1] = "decisions:"
  for i = math.max(1, #a.log - 11), #a.log do out[#out + 1] = "  " .. a.log[i] end
  return out
end

return brain
