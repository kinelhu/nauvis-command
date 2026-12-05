-- The skirmish (the menu pass, 2026-12-04; docs/release/menu-proposal.md): a generated map of a kind (missions/mapgen.lua)
-- and a seed, two sides, the rules its setup screen chose (scripts/setup.lua). It plays on the slice's machinery
-- (missions/slice.lua: the layout, the bases, the dressing, the result) with words of its own: one objective, C&C's rule,
-- and its own lines on the score page (Trucks' trucks and derricks were the skirmish's until today).
--
-- The interface with the player-side Grubstake work (another branch, 2026-12-04; agreed by message):
--   start(seed, difficulty, opts), opts the setup: {kind, seed, difficulty, plan, factions = {player, foe},
--     colours = {player, foe}, credits, cap, superweapons, favours, crates, speed, start, units}; any field left out
--     takes its default (skirmish.defaults: each side its headquarters vehicle alone and four of its starting force,
--     RA2's start, 2026-12-05).
--   It calls slice.start(seed, difficulty, {skirmish = true, generate = true, kind, plan, credits, factions, colours,
--     start, units}).
--   slice.start lays each side by opts.factions and calls production.set_faction for both. What was laid is read back
--   (production.faction) into storage.skirmish.laid, and storage.skirmish.fallback is true when it differs from what was
--   asked (since the two branches were merged, 2026-12-04, never: scenario skirmish part 1 begins a Grubstake player
--   against the Engineer and checks both laid).
--   storage.skirmish = {setup = the setup resolved, laid = {player, foe}, fallback}   (a game's: dropped by a reset)
local shared = require("shared")
local slice = require("scripts.missions.slice")
local rules = require("scripts.rules")
local production = require("scripts.production")
local mapgen = require("scripts.missions.mapgen")

local skirmish = {}
local K = shared.SKIRMISH

-- The setup a skirmish begins on when nothing was chosen: the Engineer against Grubstake, each its faction's colour,
-- normal, the opening drawn from the seed, the valley, every switch on, the defaults' credits, cap and speed, each side
-- its headquarters vehicle alone with the default force.
function skirmish.defaults()
  return {kind = K.kinds[1], difficulty = "normal", plan = nil, factions = {player = K.factions[1], foe = K.factions[2]},
    colours = {}, credits = K.credits_default, cap = shared.CAP, superweapons = true, favours = true, crates = true, speed = 1,
    start = K.start_default, units = K.units_default}
end

-- A setup with every field filled: opts' own over the defaults.
function skirmish.resolve(opts, seed, difficulty, kind)
  local st = skirmish.defaults()
  for k, v in pairs(opts or {}) do st[k] = v end
  st.factions = {player = (opts and opts.factions and opts.factions.player) or K.factions[1],
    foe = (opts and opts.factions and opts.factions.foe) or K.factions[2]}
  -- (Each side's colour the setup's, else its faction's own; the second side off the first's, teamcolour's rule.)
  local T = shared.TEAM
  st.colours = {player = opts and opts.colours and opts.colours.player or T.default[st.factions.player],
    foe = opts and opts.colours and opts.colours.foe or T.default[st.factions.foe]}
  if st.colours.foe == st.colours.player then
    for _, c in ipairs(T.order) do if c ~= st.colours.player then st.colours.foe = c; break end end
  end
  st.seed = seed or st.seed or 12345
  st.difficulty = difficulty or st.difficulty
  st.kind = (opts and opts.kind) or kind or st.kind
  if not mapgen.KINDS[st.kind] then st.kind = K.kinds[1] end
  -- (A start or a force not offered, an old save's setup or a test's typo: the default.)
  local ok = false
  for _, s in ipairs(K.starts) do if s == st.start then ok = true end end
  if not ok then st.start = K.start_default end
  st.units = math.max(0, math.min(K.units[#K.units], math.floor(tonumber(st.units) or K.units_default)))
  return st
end

-- The map's name: its kind and its seed ("Valley 4242").
function skirmish.map_name(kind, seed) return {"ert.map-name", {"ert.kind-" .. kind}, seed} end

-- What a kind's map lays its roads with, over the slice's gravel (campaign.begin reads them after the start). The city
-- (the author, 2026-12-04, of the trailer's gun run): its roads to it asphalt, its own streets the kerbed street and
-- its old town cobbled (their cells' own styles, mapgen.lua's plan; missions/city.lua). No kerbs of Communal Comforts':
-- flat, but on the water_tile layer, which the driver's path requests collide with (drive.lua), they walled every
-- street, and 287 of 296 tanks' orders in the city found no path, scenario traffic. The kit's asphalt draws its kerb.
skirmish.ROADS = {city = {ROAD_STYLE = "asphalt", ROAD_KERBS = false, ROAD_WALKS = true}}

-- The enemy's faction as laid, else as asked, else Grubstake.
local function foe_faction()
  local sk = storage.skirmish
  return sk and (sk.laid and sk.laid.foe or sk.setup.factions.foe) or K.factions[2]
end

-- The skirmish of a kind, as a mission of the campaign's frame (scripts/campaign.lua). Its kind is the setup's when the
-- setup names one: the screen begins every kind as "skirmish".
function skirmish.mission(kind)
  -- (Its roads by the kind begun, the setup's: a city begun as "skirmish" lays the city's.)
  local m = setmetatable({}, {__index = function(_, k)
    local sk = storage.skirmish
    local r = skirmish.ROADS[sk and sk.setup.kind or kind]
    if r and r[k] ~= nil then return r[k] end
    return slice[k]
  end})
  m.title = {"ert.skirmish"}
  m.next = nil
  m.skirmish = true
  -- (Its briefing is the loading card, scripts/setup.lua; these lines stand in where no card is drawn: the enemy named,
  -- the player's faction's way to capture, a city's streets.)
  function m.briefing()
    local sk = storage.skirmish
    local st = sk and sk.setup or skirmish.resolve(nil, nil, nil, kind)
    local out = {{"ert.goal-skirmish", {"ert.faction-" .. foe_faction()}}}
    if st.start == "mcv" then out[#out + 1] = {"ert.brief-skirmish-deploy-" .. st.factions.player} end
    out[#out + 1] = {"ert.brief-skirmish-capture-" .. st.factions.player}
    if st.kind == "city" then out[#out + 1] = {"ert.brief-city"} end
    out[#out + 1] = {"ert.brief-keys"}
    return out
  end
  function m.start(seed, difficulty, opts)
    local st = skirmish.resolve(opts, seed, difficulty, kind)
    rules.set({cap = st.cap, superweapons = st.superweapons, favours = st.favours, crates = st.crates, speed = st.speed,
      credits = st.credits})
    slice.start(st.seed, st.difficulty, {skirmish = true, generate = true, kind = st.kind, plan = st.plan, credits = st.credits,
      factions = st.factions, colours = st.colours, start = st.start, units = st.units})
    local laid = {player = production.faction("player"), foe = production.faction("foe")}
    storage.skirmish = {setup = st, laid = laid, fallback = laid.player ~= st.factions.player or laid.foe ~= st.factions.foe}
    if storage.skirmish.fallback then
      log("ert skirmish: asked " .. st.factions.player .. " v " .. st.factions.foe .. ", laid " .. laid.player .. " v " .. laid.foe)
    end
  end
  -- One objective, C&C's rule (slice.result's): every enemy building but its defences.
  function m.objectives()
    local r = storage.mission and storage.mission.result
    return {{text = {"ert.goal-skirmish", {"ert.faction-" .. foe_faction()}}, done = r == "won", failed = r == "lost"}}
  end
  -- Its lines for the score page: the map and the enemy's opening, to play the same again or know what beat you.
  function m.debrief(force)
    local sk = storage.skirmish
    local a = storage.ai and storage.mission and storage.ai[storage.mission.ai]
    if not sk then return {} end
    return {{"ert.debrief-map", skirmish.map_name(sk.setup.kind, sk.setup.seed),
      a and {"ert.opening-of", {"ert.faction-" .. a.faction}, {"ert.plan-" .. a.plan}} or {"ert.plan-any"}}}
  end
  return m
end

return skirmish
