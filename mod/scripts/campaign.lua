-- The campaign's frame (DESIGN.md, The campaign): a mission by name, its briefing (the game paused until the player
-- begins), its objectives in a panel at the top left, its debrief when it ends (its numbers, a restart, the next).
-- A mission module gives: title, briefing (a list of lines), start(seed), objectives() -> {{text, done, optional}},
-- result() -> "won" | "lost" | nil, next (a mission's name or nil).
--   storage.campaign = {name, seed, started, ended, result, briefed = {[player] = true}, stats = {[force] = s}}
--   s = {built = {[name] = n}, lost = {[name] = n}, killed = {[name] = n}}
local shared = require("shared")
local ledger = require("scripts.ledger")
local aar = require("scripts.aar")
local view = require("scripts.view")
local terrain = require("scripts.missions.terrain")
local ore = require("scripts.ore")
local teamcolour = require("scripts.teamcolour")
local decals = require("scripts.decals")
local roads = require("scripts.roads")
local relief = require("scripts.missions.relief")
local drive = require("scripts.drive")
local beats = require("scripts.missions.beats")
local rules = require("scripts.rules")
local screens = require("scripts.screens")

local campaign = {}

campaign.missions = {}   -- filled by control.lua: name -> module

function campaign.init() storage.campaign = storage.campaign or nil end

local function stats(force)
  local c = storage.campaign
  if not c then return nil end
  c.stats[force] = c.stats[force] or {built = {}, lost = {}, killed = {}}
  return c.stats[force]
end

-- The missions in the screen's order; a row the build has not got shows as such. (Claim, Trucks and Pact, the
-- prototypes, off the list since 2026-12-04, the author's decision: superseded by act one's redesign. They stay
-- missions, for the tests and match.sh. The skirmish has its own screen, scripts/setup.lua.)
campaign.ORDER = {{name = "squatters"}, {name = "paydirt"}}
campaign.setup = nil    -- set by control.lua: scripts/setup.lua
campaign.ending = nil   -- set by control.lua: scripts/ending.lua

-- Whether the campaign is shown (shared.RELEASE.campaign: the first release ships the skirmish alone, the author,
-- 2026-12-05). Hidden, the mission screen is the skirmish's setup screen, and no screen offers the missions; they stay
-- missions for the tests and match.sh. A test's remote show_campaign shows it (storage.show_campaign).
function campaign.shown()
  if storage.show_campaign ~= nil then return storage.show_campaign end
  return shared.RELEASE.campaign
end

-- opts: what a start takes beyond its seed and difficulty (a skirmish's setup: missions/skirmish.lua), passed to its
-- start.
function campaign.begin(name, seed, difficulty, opts)
  local m = campaign.missions[name]
  assert(m, "no mission " .. tostring(name))
  storage.campaign = {name = name, seed = seed or 12345, difficulty = difficulty or "normal", started = game.tick, briefed = {}, stats = {},
    opts = opts}
  -- (Its after-action record from the first tick: the AI's start line is its first decision.)
  aar.start({"player", "foe"})
  -- (The last mission's relief gone: a mission with relief lays its own.)
  storage.relief = nil
  storage.sites = nil
  beats.reset()
  -- (A mission's own rules, scripts/rules.lua: Squatter's Rights keeps the favours out.)
  if m.rules then
    local r = {}
    for k, v in pairs(m.rules) do r[k] = v end
    rules.set(r)
  end
  m.start(seed or 12345, difficulty or "normal", opts)
  -- Each side its colour (scripts/teamcolour.lua), the factions the mission set, the colours its start was given.
  -- (The player's the Engineer unless a mission said: its faction is stored only when set, and the player went uncoloured,
  -- the shot.)
  local factions = {player = "engineer"}
  for f, fac in pairs(storage.faction or {}) do factions[f] = fac end
  teamcolour.apply(factions, storage.mission and storage.mission.colours)
  -- (The game's speed: a skirmish's setup's, else the engine's own 1; scripts/rules.lua.)
  rules.apply_speed()
  -- The map dressed from the seed over the mission's layout (scripts/missions/terrain.lua); a test's off.terrain keeps
  -- the bare layout.
  local sm = storage.mission
  -- (A handmade map dresses itself: m.dressed, Squatter's Rights.)
  if m.tile_at and m.spots and not m.dressed and not (storage.off and storage.off.terrain) then
    -- (A cliff's square is no ground for a road or a tree: the router goes round it, as round the edge of the map.)
    local function tile_at(x, y) if relief.walled(x, y) then return "out-of-map" end return m.tile_at(x, y) end
    terrain.dress(tile_at, m.spots(), (sm and sm.lanes) or m.PASSES, (sm and sm.half) or 225, seed or 12345, m.SYMMETRY)
    -- Its sites after the dressing, off its roads (scripts/missions/sites.lua).
    if m.decorate then m.decorate(game.surfaces.nauvis, seed or 12345) end
    -- Its roads drawn in the road kit's style, where the mission names one (scripts/roads.lua), clipped by its yards.
    if m.ROAD_STYLE and storage.terrain and storage.terrain.cells then
      roads.lay(game.surfaces.nauvis, storage.terrain.cells, {style = m.ROAD_STYLE, half = storage.terrain.half,
        clip = m.road_clip and m.road_clip(), style_at = m.road_style_at, kerbs = m.ROAD_KERBS ~= false, walks = m.ROAD_WALKS, fade = m.ROAD_FADE})
    end
    -- Its ore fields' ground (ore.lua: the dressing repainted it), then its decals (scripts/decals.lua).
    ore.dress(game.surfaces.nauvis)
    decals.lay(game.surfaces.nauvis, (sm and sm.half) or (storage.terrain and storage.terrain.half) or 225)
  end
  drive.prepare(game.surfaces.nauvis)
  -- The camera on the player's base: it stayed at the map's middle, and Pact's base is in a corner, so the player saw
  -- nothing but fog (the author, 2026-11-28).
  local home = m.spots and m.spots().player
  for _, p in pairs(game.connected_players) do
    if home then view.look(p, home) end
    campaign.brief(p)
  end
end

function campaign.mission() local c = storage.campaign; return c and campaign.missions[c.name], c end

-- The briefing: a frame in the middle of the screen, the game paused (single player) until "Begin".
function campaign.brief(p)
  local m, c = campaign.mission()
  if not m or c.briefed[p.index] then return end
  -- (A skirmish's briefing is its loading card, ready: scripts/setup.lua.)
  if m.skirmish and campaign.setup and campaign.setup.brief(p) then return end
  if p.gui.screen.ert_brief then p.gui.screen.ert_brief.destroy() end
  local f = p.gui.screen.add{type = "frame", name = "ert_brief", caption = m.title, direction = "vertical"}
  f.style.width = 520
  -- (A mission's briefing may be a function: a skirmish's names its sides.)
  local brief = type(m.briefing) == "function" and m.briefing(c.opts) or m.briefing
  for i, line in ipairs(brief) do
    local l = f.add{type = "label", name = "ert_brief_" .. i, caption = line}
    l.style.single_line = false
    l.style.maximal_width = 490
  end
  f.add{type = "button", name = "ert_brief_go", caption = {"ert.begin"}, style = "confirm_button"}
  f.force_auto_center()
  if not game.is_multiplayer() then game.tick_paused = true end
end

function campaign.on_click(e)
  local el = e.element
  if not (el and el.valid) then return false end
  local p = game.get_player(e.player_index)
  if el.name == "ert_brief_go" then
    local _, c = campaign.mission()
    if c then c.briefed[p.index] = true end
    if p.gui.screen.ert_brief then p.gui.screen.ert_brief.destroy() end
    game.tick_paused = false
    return true
  elseif el.name == "ert_missions_skirmish_go" then
    screens.close(p, "ert_missions")
    campaign.setup.screen(p)
    return true
  elseif el.tags and el.tags.ert_mission then
    local f = p.gui.screen.ert_missions
    local dd = f and f.ert_missions_diff_row and f.ert_missions_diff_row.ert_missions_difficulty
    local diff = dd and shared.SKIRMISH.difficulties[dd.selected_index] or "normal"
    -- (Read before the screen goes: the button is the screen's, and destroying it leaves el invalid.)
    local name = el.tags.ert_mission
    game.tick_paused = false
    screens.close(p, "ert_missions")
    if campaign.restart then campaign.restart(name, 12345, diff) end
    return true
  end
  return false
end

-- Progress kept across missions (not wiped by a reset): each mission's best time won.
function campaign.progress() storage.progress = storage.progress or {won = {}}; return storage.progress end

-- The mission screen: the campaign's missions (a row each: its title, its best time, Begin) under their difficulty, and
-- the skirmish's own screen a button below; the game paused under it, the HUD hidden.
function campaign.screen(p)
  if p.gui.screen.ert_missions then p.gui.screen.ert_missions.destroy() end
  -- (The campaign hidden: the skirmish's own screen is the first.)
  if not campaign.shown() then campaign.setup.screen(p); return end
  local f = p.gui.screen.add{type = "frame", name = "ert_missions", caption = {"ert.missions-title"}, direction = "vertical"}
  f.style.width = 560
  local pr = campaign.progress()
  local dr = f.add{type = "flow", name = "ert_missions_diff_row", direction = "horizontal"}
  dr.style.vertical_align = "center"
  dr.add{type = "label", caption = {"ert.missions-difficulty"}}
  dr.add{type = "drop-down", name = "ert_missions_difficulty", items = {{"ert.easy"}, {"ert.normal"}, {"ert.hard"}}, selected_index = 2}
  for i, row in ipairs(campaign.ORDER) do
    local m = campaign.missions[row.name]
    local line = f.add{type = "flow", name = "ert_missions_row_" .. i, direction = "horizontal"}
    line.style.vertical_align = "center"
    local title = m and m.title or {"ert.mission-" .. row.name}
    local l = line.add{type = "label", name = "ert_missions_title", caption = title}
    l.style.width = 300
    local won = pr.won[row.name]
    line.add{type = "label", name = "ert_missions_best", caption = won and {"ert.missions-won", string.format("%d:%02d", math.floor(won), math.floor(won * 60) % 60)} or ""}
    if row.missing or not m then
      line.add{type = "label", name = "ert_missions_missing", caption = {"ert.missions-missing"}}
    else
      line.add{type = "button", name = "ert_missions_go", caption = {"ert.begin"}, tags = {ert_mission = row.name}}
    end
  end
  -- The skirmish: its own screen (scripts/setup.lua), as C&C's is.
  f.add{type = "line"}.style.top_margin = 8
  local sk = f.add{type = "flow", name = "ert_missions_skirmish", direction = "horizontal"}
  sk.style.vertical_align = "center"
  local l = sk.add{type = "label", caption = {"ert.missions-skirmish"}}
  l.style.single_line = false
  l.style.width = 420
  sk.add{type = "button", name = "ert_missions_skirmish_go", caption = {"ert.skirmish"}, style = "confirm_button"}
  f.force_auto_center()
  screens.hud(p)
  if not game.is_multiplayer() then game.tick_paused = true end
end

-- The objectives panel, each second.
local function objectives(p, m)
  local f = p.gui.screen.ert_goals
  if not f then
    f = p.gui.screen.add{type = "frame", name = "ert_goals", caption = {"ert.objectives"}, direction = "vertical"}
    f.location = {12, 90}
  end
  f.clear()
  -- (Its timers first, red in their last minute; an objective announced since NEW_FOR marked new: beats.lua.)
  for i, t in ipairs(beats.timer_lines()) do f.add{type = "label", name = "ert_timer_" .. i, caption = t.caption} end
  for i, o in ipairs(m.objectives()) do
    local mark = o.done and "[color=100,220,100]done[/color]" or (o.failed and "[color=255,90,70]failed[/color]" or "")
    if mark == "" and beats.is_new(o.since) then mark = "[color=255,220,90]new[/color]" end
    f.add{type = "label", name = "ert_goal_" .. i, caption = {"", o.optional and {"ert.optional"} or "", o.text, mark ~= "" and ("  " .. mark) or ""}}
  end
end

local function count(t) local n = 0; for _, v in pairs(t) do n = n + v end; return n end

-- What the debrief shows: its numbers for a force.
function campaign.numbers(force)
  local c = storage.campaign
  local s = stats(force)
  local b = ledger.book(force)
  return {minutes = ((c.ended or game.tick) - c.started) / 3600, built = count(s.built), lost = count(s.lost),
    killed = count(s.killed), earned = b.earned, spent = b.spent}
end

function campaign.tick(tick)
  local m, c = campaign.mission()
  if not m or tick % 60 ~= 17 then return end
  if not c.result then
    local r = m.result()
    if r then
      c.result, c.ended = r, tick
      aar.finish(r)
      -- (The end: C&C's slow-down, banner and score page, scripts/ending.lua.)
      if campaign.ending then campaign.ending.on_result(r) end
      if r == "won" then
        local pr = campaign.progress()
        local minutes = (tick - c.started) / 3600
        if not pr.won[c.name] or minutes < pr.won[c.name] then pr.won[c.name] = minutes end
      end
    end
  end
  for _, p in pairs(game.connected_players) do
    if not c.briefed[p.index] and not p.gui.screen.ert_brief and not p.gui.screen.ert_loading then campaign.brief(p) end
    objectives(p, m)
  end
end

-- What every mission counts: units built, lost and killed, by side.
function campaign.on_built_unit(force, name) local s = stats(force); if s then s.built[name] = (s.built[name] or 0) + 1 end end
function campaign.on_died(e)
  local en = e.entity
  if not (en and en.valid and storage.campaign) then return end
  local name = shared.base_of(en.name)
  local s = stats(en.force.name)
  s.lost[name] = (s.lost[name] or 0) + 1
  if e.force then local k = stats(e.force.name); k.killed[name] = (k.killed[name] or 0) + 1 end
end

return campaign
