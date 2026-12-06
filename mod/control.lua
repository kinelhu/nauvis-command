-- nauvis-command (working name): the control stage. Step 3 of the order of work (DESIGN.md): sight and the fog, the
-- commander's view, the command tool and the selection's cards.

-- The mod's own games alone (docs/release/checklist.md): on_init and the player's events took over any game the mod was
-- loaded in, a freeplay save lost its character to the commander's view. A game is the mod's when its scenario is one
-- of the mod's (mod/scenarios/*), or the test harness or the film plugin loaded it (each stages its scene on a freeplay
-- map). Any other game is marked storage.inert in on_init (a new game, or a save the mod is added to), and every
-- handler below returns at once in it: `script` here is the engine's, its on_event wrapped. A save from before the mark
-- carries none, and plays on as before. Checked by scripts/takeover.sh.
local engine_script = script
local function own_game()
  return script.level.mod_name == script.mod_name or script.active_mods["ert-sim"] ~= nil
    or script.active_mods["ert-film-hooks"] ~= nil
end
local script = setmetatable({on_event = function(event, f, filters)
  local gated = f and function(e) if not storage.inert then return f(e) end end
  -- (A nil filters argument is refused for a list of events or a custom input: passed only when given.)
  if filters then engine_script.on_event(event, gated, filters) else engine_script.on_event(event, gated) end
end}, {__index = engine_script})
local shared = require("shared")
local registry = require("scripts.registry")
local orders = require("scripts.orders")
local deaths = require("scripts.deaths")
local sight = require("scripts.sight")
local fog = require("scripts.fog")
local blips = require("scripts.blips")
local crush = require("scripts.crush")
local scatter = require("scripts.scatter")
local treefire = require("scripts.treefire")
local drive = require("scripts.drive")
local gunnery = require("scripts.gunnery")
local veterancy = require("scripts.veterancy")
local threats = require("scripts.threats")
local view = require("scripts.view")
local command = require("scripts.command")
local cards = require("scripts.cards")
local ledger = require("scripts.ledger")
local derricks = require("scripts.derricks")
local blockers = require("scripts.blockers")
local base = require("scripts.base")
-- (Each building's visible body, tools/building_bodies.py's: the scenario fullbase reads roofs over ground from it.)
local BODIES = require("graphics.buildings.bodies")
local production = require("scripts.production")
local sidebar = require("scripts.sidebar")
local engage = require("scripts.engage")
local belief = require("scripts.ai.belief")
local military = require("scripts.ai.military")
local economy = require("scripts.ai.economy")
local ai_panel = require("scripts.ai.panel")
local trucks = require("scripts.trucks")
local ore = require("scripts.ore")
local flags = require("scripts.flags")
local aar = require("scripts.aar")
aar.supply = function(f) return production.headcount(f) end
aar.faction = function(f) return production.faction(f) end
local brain = require("scripts.ai.brain")
local devlog = require("scripts.devlog")
local rng = require("scripts.rng")
local slice = require("scripts.missions.slice")
local relief = require("scripts.missions.relief")
local upkeep = require("scripts.upkeep")
local powers = require("scripts.powers")
local favours = require("scripts.favours")
local favours_ui = require("scripts.favours_ui")
local words = require("scripts.words")
local stand = require("scripts.stand")
local digin = require("scripts.digin")
local transport = require("scripts.transport")
local crates = require("scripts.crates")
local garrison = require("scripts.garrison")
-- A town building emptied: whoever was attacking it stands down (an attack holds while its target stands, and
-- Grubstake's clearers fired on for good at an empty, neutral building).
-- (And whoever shoots it as a distraction: the AI's clearers go on an attack-move, which takes the building as a
-- distraction, and that kept firing at it empty and neutral. Its own order given again drops the distraction.)
garrison.on_emptied = function(b)
  for _, rec in ipairs(registry.each()) do
    local sp = rec.spec
    if sp and sp.kind == "attack" and rec.e.valid and registry.target(sp) == b then registry.order(rec.id, {kind = "hold"})
    elseif rec.e.valid and rec.kind == "unit" then
      local c = rec.e.commandable
      local dc = c and c.distraction_command
      if dc and dc.target == b then
        if sp then registry.order(rec.id, sp) else c.set_command({type = defines.command.stop, distraction = defines.distraction.by_enemy}) end
      end
    end
  end
end
local holes = require("scripts.holes")
local poi_mod = require("scripts.missions.poi")
local roads_mod = require("scripts.roads")
local beats = require("scripts.missions.beats")
local clocks = require("scripts.clocks")
local lines = require("scripts.lines")
local walls = require("scripts.walls")
local idle = require("scripts.idle")
local town_mod = require("scripts.missions.town")
local upgrades = require("scripts.upgrades")
local modifiers = require("scripts.modifiers")
local insignia = require("scripts.insignia")
local stances = require("scripts.stances")
local keys = require("scripts.keys")
local campaign = require("scripts.campaign")
local eva = require("scripts.eva")
local claim = require("scripts.missions.claim")
local squatters = require("scripts.missions.squatters")
local paydirt = require("scripts.missions.paydirt")
local pact = require("scripts.missions.pact")
local wild = require("scripts.wild")
local rules = require("scripts.rules")
local screens = require("scripts.screens")
local setup = require("scripts.setup")
local ending = require("scripts.ending")
-- The menus (the menu pass): the skirmish's setup and loading card, the end's banner and score page.
setup.campaign = campaign
campaign.setup = setup
campaign.ending = ending
ending.campaign = campaign
ending.setup = setup
ending.faction = function(f) return production.faction(f) end
ending.say = function(f, k) eva.say(f, k) end
veterancy.on_kill = function(rec) aar.mvp(rec) end
-- (An order a player gave: the score page's orders a minute.)
-- The fog gone for everyone, every hidden twin shown (a spectator's; the end's, so the banner is over the field).
local function reveal()
  if storage.fog then
    for _, c in pairs(storage.fog.cells) do for _, o in pairs(c.obj) do if o.valid then o.destroy() end end end
    for _, m in pairs(storage.fog.memory or {}) do if m.obj and m.obj.valid then m.obj.destroy() end end
    storage.fog = nil
  end
  -- (Every hidden twin shown: with the fog gone none is hidden.)
  for _, rec in ipairs(registry.each()) do
    if rec.hidden and rec.e.valid then registry.swap(rec, false) end
  end
end
ending.reveal = reveal
local function counted(pi)
  local p = game.get_player(pi)
  if p then aar.order(p.force.name) end
end
campaign.missions.slice = slice
campaign.missions.trucks = slice
campaign.missions.claim = claim
campaign.missions.squatters = squatters
campaign.missions.paydirt = paydirt
campaign.missions.pact = pact
-- The skirmish: a map of its own from the seed (missions/mapgen.lua), the sides and rules its setup screen chose
-- (missions/skirmish.lua, scripts/setup.lua). Its setup's kind is the map's; "skirmish" alone is the valley.
local skirmish = require("scripts.missions.skirmish")
campaign.missions.skirmish = skirmish.mission("valley")
-- The skirmish's other map kinds (missions/mapgen.lua's KINDS): each a mission of its own, so a match can be asked for
-- on one.
for _, kind in ipairs(shared.SKIRMISH.kinds) do
  if kind ~= "valley" then campaign.missions[kind] = skirmish.mission(kind) end
end

registry.builder = orders.build
command.on_select.cards = cards.refresh
registry.on_swap.base = base.on_swap
registry.on_swap.vet = veterancy.on_swap
registry.on_swap.dig = digin.on_swap
registry.on_swap.blips = blips.on_swap
registry.before_order = stand.chain(digin.before_order)
command.digin = digin
command.transport = transport
command.garrison = garrison
production.garrisoned = function(force) return garrison.riders(force) end
command.devlog = devlog
production.primary_of = command.primary
production.rally_of = command.rally_of
production.on_spawn = function(force, name, id)
  campaign.on_built_unit(force, name)
  aar.built(force, name)
  if id then favours.on_trained(force, id) end
end
-- The favours (favours.lua): EVA's line on a rank (a point to spend), on a landing; the cap's count; the trace.
favours.on_rank = function(force) eva.say(force, "favour") end
trucks.on_idle = function(force, pos) if eva.say(force, "harvester-idle") then eva.at(force, pos) end end
favours.on_drop = function(force, pos, n) if eva.say(force, "reinforcements") then eva.at(force, pos) end end
-- (A favour called: its side's EVA line where it has one; every enemy warned of what it can see coming.)
local FAVOUR_SAID = {gunrun = "airstrike-inbound", barrage = "artillery-inbound", napalm = "artillery-inbound",
  flyover = "recon-inbound", supply = "supplies-inbound", drones = "drones-away"}
local FAVOUR_WARN = {gunrun = "enemy-airstrike", napalm = "enemy-airstrike", cavein = "enemy-tremor", emp = "enemy-emp"}
favours.on_used = function(force, key, pos)
  aar.power(force, key, pos)
  if not storage.eva then return end
  if FAVOUR_SAID[key] then eva.say(force, FAVOUR_SAID[key]) end
  local warn = FAVOUR_WARN[key]
  if warn then
    for _, f in pairs(game.forces) do
      -- (The gun run's strip is shown to every side; the rumble and the pulse to those that see their point.)
      if f.name ~= force and #f.players > 0 and not f.get_friend(game.forces[force])
          and (key == "gunrun" or sight.visible(f.name, pos.x, pos.y)) then
        if eva.say(f.name, warn) then eva.at(f.name, pos) end
      end
    end
  end
end
favours.on_ready = function(force, key) eva.say(force, "favour-ready") end
favours.on_sabotaged = function(force, pos) if storage.eva and eva.say(force, "sabotaged") then eva.at(force, pos) end end
aar.roles = function(f) return storage.ai and storage.ai[f] and storage.ai[f].roles end
favours.headcount = function(force) return production.headcount(force) end
production.on_done = function(force, tab, name)
  eva.say(force, shared.UPGRADE[name] and "upgrade" or (shared.STRUCTURE_TABS[tab] and "complete" or "ready"))
end
production.on_stall = function(force) eva.say(force, "funds") end

local function init()
  registry.init()
  sight.init()
  crush.init()
  scatter.init()
  drive.init()
  fog.init()
  blips.init()
  view.init()
  command.init()
  lines.init()
  walls.init()
  cards.init()
  ledger.init()
  derricks.init()
  blockers.init()
  base.init()
  production.init()
  sidebar.init()
  belief.init()
  ai_panel.init()
  brain.init()
  rng.init()
  upkeep.init()
  powers.init()
  upgrades.init()
  campaign.init()
  eva.init()
end

-- A world reset, for a restart or the next mission: every entity the mod knows destroyed, its drawings cleared, its
-- state dropped and made again, the fog drawn again for each player.
local STATE = {"reg", "sight", "fog", "view", "cmd", "cards", "ledger", "derricks", "base", "prod", "faction", "side",
  "belief", "ai_panel", "ai", "rng", "upkeep", "campaign", "mission", "base_low", "base_dark", "trucks_filled", "trucks_unloaded", "crush", "scatter", "treefire", "prod_rally", "drive",
  -- (And what came since, each a game's: a restart carried the last game's upgrades, charges and strikes into the next.
  -- Kept across games: progress, the mission screen's best times; off, a test's switches.)
  "rules", "skirmish", "ending",
  "eva", "powers", "upgrades", "strikes", "seq_strike", "sight_timed", "sight_seq", "sites", "relief", "terrain", "wild", "slice_gen", "scouted", "diary", "favours", "favour_fx", "crates", "crates_taken", "garrisons", "holes", "holes_rebuilt", "town_buildings", "silo_open", "roads", "poi", "decals", "city"}
local function reset()
  for _, rec in ipairs(registry.each()) do if rec.e.valid then rec.e.destroy() end end
  for _, d in ipairs((storage.derricks or {list = {}}).list) do
    local e = d.id and registry.get(d.id)
    if e then e.destroy() end
  end
  rendering.clear("nauvis-command")
  for _, p in pairs(game.players) do
    -- (And the last game's end: its banner and score page. Not the loading card, up while the next game is laid.)
    for _, n in ipairs({"ert_side", "ert_cards", "ert_goals", "ert_debrief", "ert_brief", "ert_ai_panel", "ert_end", "ert_score"}) do
      if p.gui.screen[n] then p.gui.screen[n].destroy() end
    end
  end
  for _, k in ipairs(STATE) do storage[k] = nil end
  drive.reset_clearance()
  init()
  fog.place_eye()
  for _, p in pairs(game.players) do view.setup(p) end
end
campaign.restart = function(name, seed, difficulty, plan, opts)
  reset()
  -- (Grubstake's opening as the mission screen chose it, or the seed's draw: brain.start reads it.)
  storage.force_plan = plan
  campaign.begin(name, seed, difficulty, opts)
end

-- The freeplay scenario's intro off (missions will be scenarios of their own): its cutscene left "Press Tab to skip the
-- cutscene" on screen under the commander's view, and its crash site stood at the origin, troopers stuck in its wreck.
-- Its remote calls must come before the first player is created.
local function quiet_freeplay()
  if not remote.interfaces.freeplay then return end
  for fn, v in pairs({set_disable_crashsite = true, set_skip_intro = true, set_created_items = {}, set_respawn_items = {}}) do
    if remote.interfaces.freeplay[fn] then remote.call("freeplay", fn, v) end
  end
end

script.on_init(function()
  if not own_game() then storage.inert = true; return end
  quiet_freeplay()
  init()
  fog.place_eye()
end)
script.on_configuration_changed(function() if not storage.inert then init() end end)

script.on_event(defines.events.on_tick, function(e)
  local t = e.tick
  local recs
  if t % shared.FOG.every == 0 then
    local off = storage.off
    recs = registry.each()
    local moves = (off and off.sight) and {} or sight.update(recs)
    if not (off and off.fog) then fog.update(recs, moves) end
  end
  if t % 10 == 0 then
    recs = recs or registry.each()
    derricks.tick(t, recs)
    if not (storage.off and storage.off.engage) then engage.tick(t, recs) end
    if t % 30 == 0 then command.guard_tick(recs); command.waypoint_tick(recs) end
    belief.update(t, recs)
    trucks.tick(t, recs)
    veterancy.tick(t, recs)
    if t % 60 == 0 then orders.unstick(t, recs) end
  end
  crush.tick(t)
  scatter.tick(t)
  derricks.pay_tick(t)
  if t % 2 == 0 then deaths.tick(t) end
  if t % 10 == 0 then treefire.tick(t) end
  threats.tick(t)
  -- Cars: their driver and their guns, each tick (shared.MOVER).
  do
    local cars = registry.each_car()
    if #cars > 0 then drive.tick(t, cars); gunnery.tick(t, cars) end
  end
  -- (The radar's blips in team colour, each half second: scripts/blips.lua.)
  if t % shared.MINIMAP.blip.every == 0 and not (storage.off and storage.off.blips) then blips.tick(t, recs or registry.each()) end
  insignia.tick(t, registry.each())
  stances.tick(t, registry.each())
  -- (High ground's band for infantry, and its mark: each 5 ticks.)
  if t % 5 == 2 then gunnery.units(t, registry.each()) end
  ai_panel.tick(t)
  -- (off = ai: the opponent's AI stopped, a scenario of the map's script alone.)
  if not (storage.off and storage.off.ai) then brain.tick(t) end
  slice.tick(t)
  claim.tick(t)
  squatters.tick(t)
  paydirt.tick(t)
  pact.tick(t)
  campaign.tick(t)
  setup.tick(t)
  ending.tick(t)
  screens.tick(t)
  eva.tick(t)
  if t % 60 == 31 then
    for force in pairs(storage.base) do local _, _, low = base.power(force); eva.power(force, low) end
    eva.massing()
  end
  upkeep.tick(t)
  powers.tick(t)
  favours.tick(t)
  digin.tick(t)
  stand.tick(t)
  transport.tick(t)
  crates.tick(t)
  garrison.tick(t)
  holes.tick(t)
  clocks.tick(t)
  beats.tick(t)
  lines.tick(t)
  flags.tick(t)
  aar.tick(t)
  view.tick()
  cards.tick(t)
  production.tick(t)
  base.tick(t)
  base.low_icons(t)
  base.hq_income(t)
  sidebar.tick(t)
end)

script.on_event(defines.events.on_player_created, function(e) view.setup(game.get_player(e.player_index)) end)
script.on_event(defines.events.on_player_joined_game, function(e) view.setup(game.get_player(e.player_index)) end)
script.on_event(defines.events.on_player_controller_changed, view.on_controller_changed)
script.on_event(defines.events.on_player_cursor_stack_changed, function(e)
  command.on_cursor_changed(e)
  sidebar.on_cursor_changed(e)
  favours_ui.on_cursor_changed(e)
  view.on_cursor_changed(e)
end)
-- (A favour's stand-in put down is its aim's; any other ghost the sidebar's placing.)
local function on_built(e) if not favours_ui.on_built(e) then sidebar.on_built(e) end end
script.on_event(defines.events.on_built_entity, on_built)
script.on_event("ert-aim-rotate-back", function(e) favours_ui.rotate(e.player_index, -1) end)
local function display_changed(e) cards.on_display_changed(e); screens.on_display_changed(e) end
script.on_event(defines.events.on_player_display_resolution_changed, display_changed)
script.on_event(defines.events.on_player_display_scale_changed, display_changed)

-- (A wall line's drag: previewed while it is made, laid on release; scripts/walls.lua.)
local function wall_tab(e)
  if e.item ~= walls.TOOL then return nil end
  local p = game.get_player(e.player_index)
  local tab = p and storage.side.placing[p.index]
  return tab and p, tab
end
local function wall_drag(e)
  local p, tab = wall_tab(e)
  if p then walls.preview(p, tab, e.area, e.cursor_position) end
end
script.on_event(defines.events.on_player_start_selected_area, wall_drag)
script.on_event(defines.events.on_player_change_selected_area, wall_drag)
script.on_event(defines.events.on_player_cancel_selected_area, function(e) if e.item == walls.TOOL then walls.clear(e.player_index) end end)
local function wall_laid(e)
  local p, tab = wall_tab(e)
  if not p then return false end
  walls.commit(p, tab, e.area, e.cursor_position)
  sidebar.refresh(p)
  return true
end
script.on_event(defines.events.on_player_selected_area, function(e) if not wall_laid(e) then command.on_selected_area(e, false) end end)
script.on_event(defines.events.on_player_alt_selected_area, function(e) if not wall_laid(e) then command.on_selected_area(e, true) end end)
-- (A right-click while a favour is armed disarms it, no order given.)
local function right_click(e)
  if favours_ui.armed(e.player_index) then favours_ui.cancel(e.player_index); return end
  -- (A right-click while placing puts the structure back on the sidebar, ready: Factorio keeps Esc for its menu.)
  if not e.in_gui and sidebar.cancel_placing(e.player_index) then return end
  counted(e.player_index)
  command.on_order(e, false)
end
script.on_event("ert-order", right_click)
script.on_event("ert-order-attack-move", function(e) counted(e.player_index); command.on_order(e, true) end)
script.on_event("ert-force-fire", function(e)
  counted(e.player_index)
  if command.force_fire(e.player_index, e.cursor_position) > 0 then command.ack(e.player_index, "attack") end
end)
script.on_event("ert-stop", function(e) counted(e.player_index); command.stop(e.player_index) end)
script.on_event("ert-stop-key", function(e) counted(e.player_index); command.stop(e.player_index) end)
script.on_event("ert-attack-mode", function(e) command.set_mode(e.player_index, "attack") end)
script.on_event("ert-guard-mode", function(e) command.set_mode(e.player_index, "guard") end)
script.on_event("ert-scatter", function(e) counted(e.player_index); command.scatter(e.player_index, rng) end)
for _, st in ipairs({"aggressive", "guard", "hold-fire"}) do
  script.on_event("ert-stance-" .. st, function(e) counted(e.player_index); command.set_stance(e.player_index, (st:gsub("%-", "_"))) end)
end
script.on_event("ert-patrol", function(e) command.set_mode(e.player_index, "patrol") end)
script.on_event("ert-deploy", function(e) counted(e.player_index); command.deploy(e.player_index) end)
script.on_event("ert-keys", function(e) keys.toggle(game.get_player(e.player_index)) end)
for _, tab in ipairs({"structures", "defenses", "infantry", "vehicles"}) do
  script.on_event("ert-key-" .. tab, function(e) sidebar.key(e.player_index, tab) end)
end
script.on_event("ert-group-pace", function(e)
  local on = command.toggle_group_pace(e.player_index)
  local p = game.get_player(e.player_index)
  if p then p.create_local_flying_text{text = {on and "ert.group-pace-on" or "ert.group-pace-off"}, create_at_cursor = true} end
end)
-- (R while a favour's strip is aimed turns it an eighth: the retreat's R blocked the game's rotate, and the input
-- linked to it, so a strip never turned.)
local function on_retreat_key(pi)
  if favours_ui.armed(pi) then favours_ui.rotate(pi, 1); return "rotate" end
  counted(pi); if command.retreat(pi) > 0 then command.ack(pi, "move") end
  return "retreat"
end
script.on_event("ert-retreat", function(e) on_retreat_key(e.player_index) end)
script.on_event("ert-waypoint", function(e) counted(e.player_index); command.waypoint(e.player_index, e.cursor_position, false) end)
script.on_event("ert-select-kind", function(e) command.select_kinds(e.player_index) end)
script.on_event("ert-next-idle", function(e) idle.next(e.player_index, command.set, view.look) end)
script.on_event("ert-prev-idle", function(e) idle.next(e.player_index, command.set, view.look, true) end)
script.on_event("ert-view-home", function(e)
  local p = game.get_player(e.player_index)
  for _, b in ipairs(base.list(p.force.name)) do
    if shared.HEADQUARTERS[b.name] then p.set_controller{type = defines.controllers.remote, position = b.e.position, surface = b.e.surface}; return end
  end
end)
script.on_event("ert-view-alert", function(e)
  local p = game.get_player(e.player_index)
  local at = eva.last_at(p.force.name)
  if at then p.set_controller{type = defines.controllers.remote, position = at, surface = game.surfaces.nauvis} end
end)
local function act(pi, what, id)
  local p = game.get_player(pi)
  if what == "sell" then
    local ok, why = upkeep.sell(p.force.name, id)
    if not ok then p.create_local_flying_text{text = {"ert.sell-" .. why}, create_at_cursor = true} end
  else
    upkeep.toggle_repair(p.force.name, id)
  end
end
command.on_tool = act
local function tool(pi, what)
  local id = command.building(pi)
  local p = game.get_player(pi)
  -- (No building selected: the button arms its cursor, each click a building, C&C's.)
  if not (id and p) then if p then command.set_mode(pi, what) end; return end
  if what == "sell" then
    local ok, why = upkeep.sell(p.force.name, id)
    if ok then command.select_building(pi, nil) else p.create_local_flying_text{text = {"ert.sell-" .. why}, create_at_cursor = true} end
  else
    upkeep.toggle_repair(p.force.name, id)
  end
end
sidebar.tools = tool
threats.radar_on = sidebar.radar_on
sidebar.on_new_options = function(force) eva.say(force, "new-options") end
sidebar.strike_mode = function(pi) command.set_mode(pi, "strike") end
-- The favours on screen (favours_ui.lua): the sidebar's button, the bar beside it, their clicks; a favour armed is
-- its mode, whose click uses it or says why not. (Its planes come from its side's headquarters.)
favours.home = function(force)
  for _, b in ipairs(base.list(force)) do if shared.HEADQUARTERS[b.name] and b.e.valid then return b.e.position end end
end
sidebar.favours_button = favours_ui.button
sidebar.favours_bar = favours_ui.refresh
sidebar.favours_click = favours_ui.on_click
favours_ui.give_tool = view.give_tool
-- (A rank reached: the tree, if open, shows it.)
local rank_say = favours.on_rank
favours.on_rank = function(force, rank)
  rank_say(force, rank)
  for _, p in pairs(game.forces[force].connected_players) do favours_ui.redraw(p) end
end
sidebar.strike_wait = function(force) return powers.strike_wait(force) end
-- (An enemy's uplink put down: every enemy of its side warned and shown it 5 s, its fog keeping it; the clock public.)
base.on_placed = function(force, name, pos)
  -- (Every building into the after-action record: its count and the worth spent on it.)
  aar.placed(force, name)
  if not shared.UPLINKS[name] then return end
  pos = {x = pos.x or pos[1], y = pos.y or pos[2]}
  for _, f in pairs(game.forces) do
    if f.name ~= force and f.is_enemy(game.forces[force]) and storage.eva then
      eva.say(f.name, "enemy-uplink")
      eva.at(f.name, pos)
      sight.timed(f.name, pos.x, pos.y, 6, game.tick + 5 * 60)
    end
  end
end
-- A strike called: every enemy of its side that sees the point warned, the ring its place.
powers.on_strike = function(st)
  aar.power(st.force, st.kind, {x = st.x, y = st.y})
  for _, f in pairs(game.forces) do
    if f.name ~= st.force and f.is_enemy(game.forces[st.force]) and storage.eva and sight.visible(f.name, st.x, st.y) then
      -- (A favour's salvo, the barrage's or the napalm's, is artillery, not the top weapon's rockets.)
      local line = (st.kind == "barrage" or st.kind == "napalm") and "enemy-artillery" or "enemy-strike"
      if eva.say(f.name, line) then eva.at(f.name, {x = st.x, y = st.y}) end
    end
  end
end
-- The enemy's strike clock on a side's powers row: the first enemy of it with an uplink, its seconds left.
sidebar.enemy_strike = function(force)
  for _, f in pairs(game.forces) do
    if f.name ~= force and game.forces[force] and f.is_enemy(game.forces[force]) then
      local w = powers.strike_wait(f.name)
      if w then return w, powers.kind_of(f.name) end
    end
  end
end
command.on_strike = function(pi, pos)
  local p = game.get_player(pi)
  if not powers.strike(p.force.name, pos) then p.create_local_flying_text{text = {words.key(p.force, "strike-refused")}, create_at_cursor = true} end
end
powers.on_ready = function(force, what) eva.say(force, what .. "-ready") end
-- EVA on derricks: its holder warned of a capture, told of one taken and one lost.
derricks.on_alarm = function(d, by)
  if eva.say(d.owner, "derrick-capture") then eva.at(d.owner, d.pos) end
end
derricks.on_owner = function(d, was, now)
  aar.event(now or was, now and "site-taken" or "site-lost", (d.kind or "derrick") .. (was and (" from " .. was) or ""), d.pos)
  if now then eva.say(now, "derrick-captured") end
  if was and eva.say(was, "derrick-lost") then eva.at(was, d.pos) end
  -- Grubstake's foreman: a derrick of its taken by the player, or one of the player's taken by its jumper.
  local function barks(f) return storage.ai[f] and shared.AI_FACTION[storage.ai[f].faction].barks end
  if was and barks(was) and now == storage.ai[was].enemy then eva.radio(now, "radio-derrick-lost") end
  if now and barks(now) and was == storage.ai[now].enemy then eva.radio(was, "radio-derrick-taken") end
end
brain.bark = function(force, key) eva.radio(force, key) end
brain.on_line = function(force, text) aar.ai_line(force, text) end
aar.spots = function() local m = campaign.mission(); if m and m.spots then return m.spots() end; return slice.spots() end
sidebar.on_radar = function(force, on) eva.line(force, on and "radar-on" or "radar-off") end
-- A right-click on the radar: the selection's order at its point, as one on the ground (SHIFT, an attack-move).
sidebar.radar_order = function(pi, pos, shift) command.on_order({player_index = pi, cursor_position = pos, tick = game.tick}, shift) end
sidebar.orders = function(pi, k)
  if k == "attack" then command.set_mode(pi, "attack")
  elseif k == "guard" then command.set_mode(pi, "guard")
  elseif k == "stop" then command.stop(pi)
  elseif k == "scatter" then command.scatter(pi, rng) end
end
script.on_event("ert-sell", function(e) tool(e.player_index, "sell") end)
script.on_event("ert-repair", function(e) tool(e.player_index, "repair") end)
for n = 1, cards.GROUPS do
  script.on_event("ert-group-keep-" .. n, function(e) cards.keep_group(e.player_index, n) end)
  script.on_event("ert-group-" .. n, function(e) cards.recall_group(e.player_index, n, e.tick) end)
end
local function on_gui_click(e)
  if setup.on_click(e) or ending.on_click(e) then return end
  -- (A cameo or a sidebar order clicked: an order, for the score page.)
  local el = e.element
  if el and el.valid and el.tags and el.tags.ert_build then counted(e.player_index) end
  if keys.on_click(e) then return end
  if sidebar.radar_click(e) then return end
  if not campaign.on_click(e) and not cards.on_click(e) then sidebar.on_click(e) end
end
script.on_event(defines.events.on_gui_click, on_gui_click)

script.on_event(defines.events.on_ai_command_completed, orders.on_completed)
script.on_event(defines.events.on_script_path_request_finished, drive.on_path)
registry.car_order = drive.order
registry.car_go = drive.go
-- The tesla coil's shot (its ammo's script trigger): the lightning, from the top of its head.
script.on_event(defines.events.on_script_trigger_effect, function(e)
  if e.effect_id ~= "ert-tesla-coil" then return end
  local src, t = e.source_entity, e.target_entity
  if not (src and src.valid and t and t.valid) then return end
  local p = src.position
  gunnery.chain(src, shared.STATS["ert-tesla-coil"], t, {x = p.x, y = p.y - shared.STATS["ert-tesla-coil"].crown}, src.name:sub(-4) == "-hid")
end)
script.on_event(defines.events.on_object_destroyed, blockers.on_destroyed)
-- (A mission's camera pan ended or skipped: the commander's remote view given back where it was.)
beats.give_back = function(p, cam) view.look(p, cam); if cam.zoom then p.zoom = cam.zoom end end
-- (A mission's word on EVA's lines: Squatter's Rights silences the base's while it has none.)
eva.keeps = function(force, kind)
  local m = campaign.mission()
  if m and m.eva_keeps then return m.eva_keeps(force, kind) end
  return true
end
script.on_event({defines.events.on_cutscene_finished, defines.events.on_cutscene_cancelled}, beats.on_cutscene_end)
-- A body keeps its side's colour (its team mask): a corpse is laid neutral, and its mask showed the engine's default
-- orange (Fable's renders). The colour kept at the death, a double's from the man it stands for (set by deaths.lua),
-- given to the corpses after (on_post_entity_died's own force is the killer's).
local function body_colour(en)
  if en and en.valid and en.type == "unit" and en.unit_number then
    storage.died_colour = storage.died_colour or {}
    if not storage.died_colour[en.unit_number] then storage.died_colour[en.unit_number] = en.force.color end
  end
end
script.on_event(defines.events.on_post_entity_died, function(e)
  local c = e.unit_number and storage.died_colour and storage.died_colour[e.unit_number]
  if not c then return end
  storage.died_colour[e.unit_number] = nil
  for _, body in pairs(e.corpses or {}) do if body.valid then body.color = c end end
end)

script.on_event(defines.events.on_entity_died, function(e)
  body_colour(e.entity)
  -- (A death effect's double falling: nobody's unit, nothing to count.)
  if deaths.is_double(e.entity) then return end
  deaths.on_died(e)
  transport.on_died(e)
  crates.on_died(e)
  garrison.on_died(e)
  holes.on_died(e)
  favours.on_died(e)
  -- (The diary, a test's: who died, to what, where.)
  local en0 = e.entity
  if storage.diary and en0.valid and (en0.type == "unit" or en0.type == "car" or registry.id(en0)) then
    local by = e.cause and e.cause.valid and shared.base_of(e.cause.name):gsub("^ert%-", "") or "?"
    storage.diary[#storage.diary + 1] = string.format("%d:%02d died %s %s at %d,%d to %s %s", math.floor(game.tick / 3600),
      math.floor(game.tick / 60) % 60, en0.force.name, shared.base_of(en0.name):gsub("^ert%-", ""), math.floor(en0.position.x),
      math.floor(en0.position.y), e.force and e.force.name or "?", by)
  end
  veterancy.on_died(e)
  threats.died(e)
  belief.on_died(e.entity)
  campaign.on_died(e)
  aar.died(e)
  wild.on_died(e)
  local en = e.entity
  -- (A truck of an AI's killed by its enemy: the foreman's line to the killer.)
  if en.valid and en.name:find("^ert%-ore%-truck") and storage.ai and storage.ai[en.force.name] and e.force and e.force.name == storage.ai[en.force.name].enemy
      and shared.AI_FACTION[storage.ai[en.force.name].faction].barks then
    eva.radio(e.force.name, "radio-truck")
  end
  if en.valid and (en.type == "unit" or en.type == "car") and e.force and e.force ~= en.force and storage.eva then
    if eva.say(en.force.name, "lost") then eva.at(en.force.name, en.position) end
  end
  if e.entity.unit_number then registry.forget(e.entity.unit_number) end
end)
script.on_event("ert-debug-panel", function(e) ai_panel.toggle(e.player_index) end)
-- (One handler: a second registration would replace the first.) A derrick's hits to the dev log; a building of a side
-- hit by another side: its base under attack.
script.on_event(defines.events.on_entity_damaged, function(e)
  modifiers.on_damaged(e)
  beats.on_damaged(e)
  deaths.on_damaged(e)
  local en = e.entity
  if not en.valid then return end
  if en.type == "simple-entity-with-force" then garrison.on_damaged(e) end
  -- A site (a derrick, the oil works, an outpost, a yard) takes harm only from a unit ordered to attack it: splash and
  -- strays undone. (Spectating. In mirror games both sides' rifles, rockets and grenades killed them by the dozen.)
  if en.force.name == "neutral" and shared.CAPTURE_SITE[en.name] then
    local ordered = false
    local c = e.cause
    local cid = c and c.valid and registry.id(c)
    if cid then
      local _, rec = registry.get(cid)
      ordered = rec and rec.spec and rec.spec.kind == "attack" and rec.spec.target == registry.id(en) or false
    end
    if not ordered then en.health = math.min(en.max_health, en.health + e.final_damage_amount); return end
  end
  if en.name == "ert-derrick" then devlog.on_damaged(e); threats.derrick_hit(e); return end
  -- (EVA's "under attack" for buildings; a unit's hit is its own call: threats.lua.)
  if en.type == "unit" or en.type == "car" then threats.unit_hit(e); stances.on_hit(e); return end
  -- (Its claim office under half, hit by its enemy: the foreman's line to the hitter.)
  if en.name:find("^ert%-claim%-office") and storage.ai and storage.ai[en.force.name] and shared.AI_FACTION[storage.ai[en.force.name].faction].barks
      and en.health < en.max_health * 0.5 and e.cause and e.cause.valid
      and e.cause.force.name == storage.ai[en.force.name].enemy then
    eva.radio(e.cause.force.name, "radio-office")
  end
  if e.cause and e.cause.valid and e.cause.force ~= en.force and en.force.name ~= "neutral" then
    if eva.say(en.force.name, "attack") then eva.at(en.force.name, en.position) end
  end
end, {{filter = "name", name = "ert-derrick"}, {filter = "type", type = "simple-entity-with-force"}, {filter = "type", type = "ammo-turret"},
  {filter = "type", type = "wall"}, {filter = "type", type = "unit"}, {filter = "type", type = "car"}})
local function on_gui_changed(e) if not setup.on_changed(e) then ai_panel.on_gui(e) end end
script.on_event(defines.events.on_gui_selection_state_changed, on_gui_changed)
script.on_event(defines.events.on_gui_checked_state_changed, on_gui_changed)
script.on_event(defines.events.on_gui_confirmed, function(e) setup.on_changed(e) end)
script.on_event(defines.events.on_gui_selected_tab_changed, function(e) ending.on_tab(e) end)

-- What the headless tests drive (tests/ert-sim): the same functions the events call, with a player index that may have
-- no player behind it.
remote.add_interface("nauvis-command", {
  -- (Whether this game is the mod's: scripts/takeover.sh.)
  active = function() return not storage.inert end,
  spawn = function(name, pos, force)
    local e = game.surfaces.nauvis.create_entity{name = name, position = pos, force = force or "player"}
    return e and registry.add(e)
  end,
  entity = function(id) return (registry.get(id)) end,
  rec = function(id)
    local e, rec = registry.get(id)
    if not rec then return nil end
    return {name = e and e.name, hidden = rec.hidden, spec = rec.spec, unit_number = e and e.unit_number,
      position = e and e.position, health = e and e.health, harvest = rec.harvest and rec.harvest.state}
  end,
  order = function(id, spec) return registry.order(id, spec) end,
  select = function(pi, ids) command.set(pi, ids) end,
  stats_of = function(name) return shared.STATS[name] end,
  warhead_share = function(w, armour) return shared.WARHEAD[w][armour] end,
  selected = function(pi) local o = {}; for id in pairs(storage.cmd.selected[pi] or {}) do o[#o + 1] = id end; table.sort(o); return o end,
  select_area = function(pi, area, add)
    local es = game.surfaces.nauvis.find_entities_filtered{area = area}
    return command.select(pi, es, add)
  end,
  command_order = function(pi, pos, attackmove) return command.order(pi, pos, attackmove) end,
  stop = function(pi) return command.stop(pi) end,
  keep_group = function(pi, n) return cards.keep_group(pi, n) end,
  recall_group = function(pi, n, tick) return cards.recall_group(pi, n, tick) end,
  pick = function(pi, key, drop) return cards.pick(pi, key, drop) end,
  model = function(pi)
    local m = cards.model(pi)
    local sg = m.single
    local out = {n = m.n, grouped = m.grouped, kind = m.kind, cards = {}, single = sg and {id = sg.id, order = sg.order, rank = sg.rank,
      strong = sg.strong, weak = sg.weak, next_at = sg.next_at, making = sg.making, primary = sg.primary, building = sg.building, foe = sg.foe}}
    for _, c in ipairs(m.cards) do out.cards[#out.cards + 1] = {kind = c.kind, name = c.name, count = c.count, share = c.share, rank = c.rank, id = c.id} end
    return out
  end,
  visible = function(force, x, y) return sight.visible(force, x, y) end,
  margin = function(force, x, y) return sight.margin(force, x, y) end,
  darkness = function(x, y) return fog.darkness(x, y) end,
  swaps = function() return storage.reg.swaps end,
  retries = function() return storage.reg.retries or 0 end,
  derrick_add = function(pos, kind) return derricks.add(pos, kind) end,
  place_free = function(name, pos, force) return (base.place(force or "player", name, pos)) end,
  can_place = function(force, name, pos) return base.can_place(force, name, pos) end,
  can_place_why = function(force, name, pos) local ok, why = base.can_place(force, name, pos); return {ok = ok, why = why} end,
  buy = function(force, name) return production.buy(force, name) end,
  cancel = function(force, tab, name) return production.cancel(force, tab, name) end,
  place = function(force, tab, pos) return production.place(force, tab, pos) end,
  prod = function(force, tab)
    local t = production.of(force)[tab]
    return {queue = t.queue, progress = t.prog[1] or 0, paid = t.pay[1] or 0, lines = #production.lines(force, tab), capacity = production.capacity(force, tab), ready = t.ready, stalled = t.stalled, held = t.held,
      open = production.open(force, tab), offers = production.offers(force, tab)}
  end,
  power = function(force) local s, d, low = base.power(force); return {supply = s, draw = d, low = low} end,
  count = function(force, name) return base.count(force, name) end,
  dark_icons = function()
    local n = 0
    for _, o in pairs(storage.base_dark or {}) do if o.valid then n = n + 1 end end
    return n
  end,
  low_icons = function(force)
    local n = 0
    for _, o in pairs((storage.base_low or {})[force] or {}) do if o.valid then n = n + 1 end end
    return n
  end,
  ammo = function(id) local e = registry.get(id); return e and e.get_item_count("firearm-magazine") end,
  derrick = function(n)
    local d = storage.derricks.list[n]
    return d and {id = d.id, owner = d.owner, pos = d.pos, dead = d.id == nil, seen = d.seen}
  end,
  hands = function() return storage.derricks.hands end,
  derrick_own = function(n, force) derricks.set_owner(storage.derricks.list[n], force) end,
  derricks_held = function(force) return (derricks.held(force)) end,
  balance = function(force) return ledger.balance(force) end,
  -- (A truck given a load, as if on its way back from the ore: shots' crate.)
  truck_loaded = function(id) local _, rec = registry.get(id); if rec then rec.harvest = {state = "to_refinery", load = 1, worth = 1} end end,
  crates = function() local n = 0; for _, k in ipairs(storage.crates or {}) do if k.e.valid then n = n + 1 end end
    return {lying = n, taken = storage.crates_taken or 0} end,
  book = function(force) return ledger.book(force) end,
  set_balance = function(force, v) ledger.set(force, v) end,
  capturing = function(id) local _, rec = registry.get(id); return rec and rec.capture ~= nil end,
  ai_force = function(force) belief.add_force(force) end,
  mission_start = function(seed) campaign.begin("slice", seed) end,
  campaign_begin = function(name, seed, difficulty, opts) campaign.begin(name, seed, difficulty, opts) end,
  campaign_restart = function(name, seed, difficulty, plan, opts) campaign.restart(name, seed, difficulty, plan, opts) end,
  -- The mission screen for a player (the campaign scenario opens it).
  mission_screen = function(pi) campaign.screen(game.get_player(pi)) end,
  -- The campaign shown or hidden over shared.RELEASE.campaign (nil: the release's own), for the tests of its screens.
  show_campaign = function(on) storage.show_campaign = on end,
  -- A button pressed as the player presses it: the same handler on_gui_click runs.
  click = function(pi, el, right) on_gui_click{element = el, player_index = pi, tick = game.tick,
    button = right and defines.mouse_button_type.right or defines.mouse_button_type.left} end,
  progress = function() return campaign.progress() end,
  campaign_numbers = function(force) return campaign.numbers(force) end,
  -- The wild (mission 3): its nests, biters (and how many hidden as twins), the structures it took, the pact.
  wild_state = function()
    local w = storage.wild
    if not w then return nil end
    local out = {nests = 0, biters = 0, hidden = 0, lost = w.lost, pact = w.pact}
    for i = 1, #w.nests do if wild.nest_alive(i) then out.nests = out.nests + 1 end end
    for _, rec in ipairs(registry.each()) do
      if rec.base == "ert-biter" then out.biters = out.biters + 1; if rec.hidden then out.hidden = out.hidden + 1 end end
    end
    return out
  end,
  biters_near = function(force, r)
    local n = 0
    for _, rec in ipairs(registry.each()) do
      if rec.base == "ert-biter" and rec.e.valid then
        for _, b in ipairs(base.list(force)) do
          local q, p = b.e.position, rec.e.position
          if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 <= r * r then n = n + 1; break end
        end
      end
    end
    return n
  end,
  eva_said = function(force) local e = storage.eva[force]; return e and e.said or {} end,
  eva_spoke = function(force) local e = storage.eva[force]; return e and e.spoke end,
  brief_begin = function(pi)
    local p = game.get_player(pi)
    local _, c = campaign.mission()
    if c then c.briefed[pi] = true end
    if p.gui.screen.ert_brief then p.gui.screen.ert_brief.destroy() end
    -- (A skirmish's briefing is its loading card: Begin on it.)
    if p.gui.screen.ert_loading then setup.begin(p) end
    game.tick_paused = false
  end,
  -- The menus (the menu pass): the setup as it stands, its screen, a control changed as the engine gives it (a
  -- drop-down's, a checkbox's or the seed's), the game's rules, the skirmish's state, the end's.
  setup_get = function() return setup.get() end,
  screen_event = function() return screens.EVENT end,
  setup_screen = function(pi) setup.screen(game.get_player(pi)) end,
  gui_changed = function(pi, el) return setup.on_changed{element = el, player_index = pi, tick = game.tick} end,
  gui_tab = function(pi, el) return ending.on_tab{element = el, player_index = pi, tick = game.tick} end,
  rules = function() return storage.rules end,
  skirmish = function() return storage.skirmish end,
  campaign_state = function() local c = storage.campaign; return c and {name = c.name, seed = c.seed, difficulty = c.difficulty, result = c.result} end,
  skirmish_debrief = function() local m = campaign.mission(); return m and m.debrief and m.debrief("player") or {} end,
  ending = function() return storage.ending end,
  game_speed = function() return game.speed end,
  pending = function() return storage.pending end,
  score_numbers = function(force, other) local n = ending.numbers(force, other); n.kinds, n.samples = nil, nil; return n end,
  team = function() return storage.team end,
  order_count = function(force) aar.order(force) end,
  fog_drawn = function(pi)
    local n = 0
    for _, c in pairs(storage.fog.cells) do local o = c.obj[pi]; if o and o.valid then n = n + 1 end end
    return n
  end,
  objectives = function() local m = campaign.mission(); return m and m.objectives() end,
  mission = function() return storage.mission end,
  terrain = function() return storage.terrain end,
  poi = function() return storage.poi end,
  slice_towns = function() return slice.towns() end,
  -- (The city map's: what missions/city.lua laid, and the road kit's pieces and kerbs.)
  city = function() return storage.city end,
  city_park = function()
    local L = slice.layout()
    for _, b in ipairs(L.city and L.city.blocks or {}) do if b.kind == "park" and b.canon then return {x = b.x, y = b.y} end end
  end,
  city_spots = function() return storage.city and {spots = storage.city.spots, parks = storage.city.parks} end,
  road_styles = function() return shared.ROADS.styles end,
  roads_laid = function() local r = storage.roads; return r and {count = r.count, kerbs = #(r.kerbs or {})} end,
  decals = function() return storage.decals end,
  eva_say = function(force, kind, pos) if eva.say(force, kind) and pos then eva.at(force, pos) end end,
  eva_last_at = function(force) return eva.last_at(force) end,
  -- (A side's faction, its last line's words and kind, the sound it last played; a key's words for a side: the
  -- player-as-Grubstake tests'.)
  faction = function(force) return production.faction(force) end,
  eva_last = function(force)
    local e = storage.eva[force]
    local l = e and e.lines[#e.lines]
    return {text = l and l.text, kind = l and l.kind, heard = e and e.heard}
  end,
  eva_sound = function(force, key) return eva.sound(force, key) end,
  debrief_lines = function(force) local m = campaign.mission(); return m and m.debrief and m.debrief(force) end,
  words_key = function(force, key) return words.key(force, key) end,
  eva_lines = function(force)
    local out = {}
    for _, l in ipairs(storage.eva[force] and storage.eva[force].lines or {}) do out[#out + 1] = l.kind .. "@" .. l.tick end
    return out
  end,
  road_sample = function(style, x, y) local st = roads_mod.sample(game.surfaces.nauvis, style, x, y); return st.count end,
  poi_lay = function(name, x, y, turn) return poi_mod.lay(game.surfaces.nauvis, name, x, y, turn or 0) end,
  road_sample_line = function(x0, y0, x1, y1) return roads_mod.sample_line(game.surfaces.nauvis, x0, y0, x1, y1).count end,
  road_sample_mixed = function(x, y) return roads_mod.sample_mixed(game.surfaces.nauvis, x, y).count end,
  road_sample_town = function(x, y) local st = roads_mod.sample_town(game.surfaces.nauvis, x, y); return {count = st.count, kerbs = #(st.kerbs or {})} end,
  sight_timed = function(force, x, y, r, ticks) sight.timed(force, x, y, r, game.tick + ticks) end,
  derrick_state = function(n) local d = storage.derricks.list[n]; return d and {owner = d.owner} end,
  strip = function(i) return storage.side.strip and storage.side.strip[i] end,
  has_grid = function(i, tab) local f = game.get_player(i).gui.screen.ert_side; return f ~= nil and sidebar.grid(f, tab) ~= nil end,
  relief = function() local r = storage.relief; return r and {pieces = r.pieces, refused = r.refused, walls = r.walls, ramps = r.ramps} end,
  relief_lay = function(ramps) local L = slice.layout(); return relief.lay(game.surfaces.nauvis, L.high, 225, ramps and L.ramps or {}) end,
  layout = function() local L = slice.layout(); return {home = L.home, ai = L.ai, derricks = L.derricks, sites = L.sites, ore = L.ore,
    ramps = L.ramps, lanes = L.lanes, attempts = L.attempts, refused = L.refused, mesas = L.mesas, dry = L.dry, seed = L.seed,
    skeleton = L.skeleton, middle = L.middle} end,
  height_at = function(x, y) return relief.height_at(x, y) end,
  walled = function(x, y) return relief.walled(x, y) end,
  clearance = function(x, y) return drive.clearance(game.surfaces.nauvis, x, y) end,
  sites = function() return storage.sites end,
  capture_sites = function()
    local out = {}
    for _, d in ipairs(storage.derricks.list) do out[#out + 1] = {n = d.n, kind = d.kind or "derrick", pos = d.pos, owner = d.owner, id = d.id} end
    return out
  end,
  set_sight = function(id, r) local _, rec = registry.get(id); if rec then rec.sight = r end end,
  layout_grid = function()
    -- (A schematic for the contact sheet, tools/mapsheet.py: a character a 4-tile point, ~ water, ^ high, . low.)
    local L = slice.layout()
    local rows = {}
    for k = -56, 56 do
      local row = {}
      for i = -56, 56 do
        local x, y = i * 4, k * 4
        local t = L.tile_at(x + 0.5, y + 0.5)
        row[#row + 1] = t:find("water") and "~" or (L.high(x, y) and "^" or ".")
      end
      rows[#rows + 1] = table.concat(row)
    end
    return {rows = rows, derricks = L.derricks, sites = L.sites, ramps = L.ramps, home = L.home, ai = L.ai, ore = L.ore, seed = L.seed}
  end,
  retreat = function(pi) return command.retreat(pi) end,
  mended = function(id) local _, rec = registry.get(id); return rec and rec.mended or 0 end,
  force_plan = function(p) storage.force_plan = p end,
  stats = function(name) return shared.STATS[name] end,
  ack_voice = function(pi) return storage.cmd.ack_voice and storage.cmd.ack_voice[pi] end,
  ack = function(pi, kind) storage.cmd.acked = {}; return command.ack(pi, kind) end,
  hg_marked = function(id) local _, rec = registry.get(id); return rec ~= nil and rec.hg_mark ~= nil and rec.hg_mark.valid end,
  ai_target_for = function(force, ids) return military.target_for(brain.ctx(force), ids) end,
  diary_on = function() storage.diary = storage.diary or {} end,
  diary = function() return storage.diary or {} end,
  ai_wave = function(force, ids, pos) military.wave_for(brain.ctx(force), ids, pos) end,
  ai_air_share = function(force) return belief.air_share(force) end,
  ai_pick = function(force, tab) return economy.pick(brain.ctx(force), tab) end,
  defence_share = function(force) return belief.defence_share(force) end,
  mod_dealt = function(id, wh) local _, rec = registry.get(id); return rec and modifiers.dealt(rec, wh) end,
  mod_taken = function(id, wh) local _, rec = registry.get(id); return rec and modifiers.taken(rec, wh) end,
  has_upgrade = function(force, name) return upgrades.has(force, name) end,
  insignia = function(id) local _, rec = registry.get(id); if not rec then return nil end
    local out = {}; for _, it in ipairs(insignia.of(rec)) do out[#out + 1] = it.key .. (it.level or "") end
    return {list = out, drawn = rec.ins and #rec.ins.objs or 0} end,
  grant_upgrade = function(force, name) return upgrades.apply(force, name) ~= nil end,
  strike = function(force, pos) return powers.strike(force, pos) end,
  strike_wait = function(force) return powers.strike_wait(force) end,
  strike_need = function(force) return powers.strike_need(force) end,
  -- (A sidebar button's tooltip by what it builds, as text: the uitest's.)
  cameo_tooltip = function(pi, name)
    local function find(el)
      if el.tags and el.tags.ert_build == name then return el end
      for _, c in ipairs(el.children) do local f = find(c); if f then return f end end
    end
    local side = game.get_player(pi).gui.screen.ert_side
    local b = side and find(side)
    return b and serpent.line(b.tooltip, {comment = false}) or ""
  end,
  log_lines = function(pi) local f = game.get_player(pi).gui.screen.ert_eva_log; return f and #f.children or 0 end,
  order_lines = function(pi) return lines.count(pi) end,
  trucks_idle_said = function() return storage.trucks_idle_said or 0 end,
  next_idle = function(pi, back) return idle.next(pi, command.set, view.look, back) end,
  idle_ids = function(force) return idle.list(force) end,
  clock_lines = function(pi) local f = game.get_player(pi).gui.screen.ert_clocks; local o = {}
    if f then for _, c in ipairs(f.children) do o[#o + 1] = serpent.line(c.caption, {comment = false}) end end; return o end,
  silo_open = function() local n = 0; for _, o in pairs(storage.silo_open or {}) do if o.valid then n = n + 1 end end; return n end,
  strike_charge = function(force, n) storage.powers[force] = storage.powers[force] or {}; storage.powers[force].strike_charge = n end,
  stance = function(id, st) local _, rec = registry.get(id); if rec then stances.set(rec, st) end end,
  group_pace = function(pi) return command.toggle_group_pace(pi) end,
  -- (The card panel's state line, now, as text: the uitest's.)
  cards_extra = function(pi)
    cards.refresh(pi)
    local f = game.get_player(pi).gui.screen.ert_cards
    return f and f.ert_cards_info and serpent.line(f.ert_cards_info.ert_cards_extra.caption) or ""
  end,
  patrol = function(id, pos) local _, rec = registry.get(id); if rec then stances.patrol(rec, pos) end end,
  patrol_passes = function(id) local _, rec = registry.get(id); return rec and rec.patrol and rec.patrol.passes end,
  strikes = function() return powers.rings() end,
  favour_state = function(force)
    local st = favours.of(force)
    local w = {}
    for k in pairs(shared.FAVOURS.active) do w[k] = favours.wait(force, k) end
    return {rank = st.rank, points = st.points, killed = st.killed, owned = st.owned, waits = w}
  end,
  favour_buy = function(force, key) return favours.buy(force, key) end,
  favour_use = function(force, key, pos, pos2) local ok, why = favours.use(force, key, pos, pos2); if ok then return true end; return why end,
  -- (An armed favour's stand-in put down at a point, as the engine's on_built_entity gives it: the uitest's.)
  aim_place = function(pi, pos)
    local a = storage.aim and storage.aim[pi]
    if not a then return "not-armed" end
    local ok, why = favours_ui.place(pi, pos, a.key, a.n)
    if ok then return true end
    return why
  end,
  aim_rotate = function(pi, step) favours_ui.rotate(pi, step) end,
  retreat_key = function(pi) return on_retreat_key(pi) end,
  -- (A ghost the player put down, as the engine's on_built_entity gives it; a tab's structure ready: the uitest's.)
  ghost_built = function(pi, name, pos)
    local g = game.surfaces.nauvis.create_entity{name = "entity-ghost", inner_name = name, position = pos, force = game.get_player(pi).force}
    if g then on_built{entity = g, player_index = pi, tick = game.tick} end
  end,
  -- A wall line's drag from one point to another (scripts/walls.lua): its preview's segments and cost, or the line laid.
  wall_preview = function(pi, from, to)
    local p = game.get_player(pi)
    local area = {left_top = {x = math.min(from.x, to.x), y = math.min(from.y, to.y)}, right_bottom = {x = math.max(from.x, to.x), y = math.max(from.y, to.y)}}
    return walls.preview(p, storage.side.placing[pi], area, to)
  end,
  wall_commit = function(pi, from, to)
    local p = game.get_player(pi)
    local area = {left_top = {x = math.min(from.x, to.x), y = math.min(from.y, to.y)}, right_bottom = {x = math.max(from.x, to.x), y = math.max(from.y, to.y)}}
    local laid, paid = walls.commit(p, storage.side.placing[pi], area, to)
    sidebar.refresh(p)
    return laid, paid
  end,
  wall_shown = function(pi) return #((storage.walls or {})[pi] or {}) end,
  cursor_item = function(pi) local cs = game.get_player(pi).cursor_stack; return cs and cs.valid_for_read and cs.name or nil end,
  tab_ready = function(force, tab, name) production.of(force)[tab].ready = name end,
  tab_state = function(force, tab) local t = production.of(force)[tab]; return {ready = t.ready, laid = t.line_laid} end,
  start_placing = function(pi, tab, name) sidebar.start_placing(game.get_player(pi), tab, name) end,
  cursor_ghost = function(pi) local g = game.get_player(pi).cursor_ghost; return g and g.name and (type(g.name) == "string" and g.name or g.name.name) end,  blinded = function(force, x, y) return sight.blinded(force, x, y) end,
  favour_off = function(id) return registry.off(id) end,
  -- (The signal smokes' plumes rising now: tone and point each.)
  favour_plume = function(x, y, tone)
    for _, p in ipairs(storage.favour_fx and storage.favour_fx.plumes or {}) do
      if p.tone == tone and (p.x - x) ^ 2 + (p.y - y) ^ 2 <= 4 then return true end
    end
    return false
  end,
  favour_kills = function(force, n) favours.of(force).killed = n; favours.rank_up(force) end,
  -- (A unit's or building's price and seconds, shared.PRICE's through shared.BUILD: a test reads them, never types
  -- them.)
  buildings = function(force)
    local out = {}
    for _, b in ipairs(base.list(force)) do
      if b.e.valid then
        local bb, p = b.e.bounding_box, b.e.position
        local F = shared.FOOTPRINT[b.name]
        out[#out + 1] = {name = b.name, x = p.x, y = p.y, box = {bb.left_top.x, bb.left_top.y, bb.right_bottom.x, bb.right_bottom.y},
          foot = F and {p.x - F[1] / 2, p.y - F[2] / 2, p.x + F[1] / 2, p.y + F[2] / 2} or nil,
          body = BODIES[b.name] and {p.x + BODIES[b.name][1], p.y + BODIES[b.name][2], p.x + BODIES[b.name][3], p.y + BODIES[b.name][4]} or nil}
      end
    end
    return out
  end,
  price = function(name) local b = shared.BUILD[name]; local p = b and shared.PRICE[b.price]; return p and {cost = p.cost, time = p.time} end,
  favour_grant = function(force, n, rank) local st = favours.of(force); st.points = st.points + n; if rank then st.rank = rank end end,
  favour_ready = function(force) local st = favours.of(force); for k in pairs(st.used) do st.used[k] = -1e9 end end,
  -- (A town of one set at a point, on ground made there first: the shots' sets.)
  lay_town = function(x, y, set, seed)
    local s = game.surfaces.nauvis
    s.request_to_generate_chunks({x, y}, 2); s.force_generate_chunk_requests()
    for _, e in pairs(s.find_entities_filtered{area = {{x - 20, y - 20}, {x + 20, y + 20}}, type = {"tree", "simple-entity", "cliff"}}) do e.destroy() end
    local n = town_mod.lay(s, x, y, 3, 3, seed or 7, false, nil, set)
    return n
  end,
  garrison_men = function(pos) local e = game.surfaces.nauvis.find_entities_filtered{position = pos, radius = 0.5, type = "simple-entity-with-force"}[1]
    local g = garrison.of(e)
    return {n = #garrison.men(e), force = e and e.force.name, mark = g and g.mark and g.mark.valid and g.mark.text or nil} end,
  garrison_unload = function(pos) local e = game.surfaces.nauvis.find_entities_filtered{position = pos, radius = 0.5, type = "simple-entity-with-force"}[1]
    return garrison.unload(e) end,
  -- (The garrison a player has selected, its unit number; the refused force-fires so far: the ui test's.)
  held = function(pi) local e = command.held(pi); return e and e.unit_number end,
  cards_refresh = function(pi) cards.refresh(pi) end,
  dig = function(id) return digin.start(id) end,
  reform = function(id, form) local _, rec = registry.get(id); if rec then registry.reform(rec, form) end end,
  board = function(ids, carrier) return transport.board(ids, carrier) end,
  headcount = function(force) return production.headcount(force) end,
  unload = function(carrier) return transport.unload(carrier) end,
  cargo = function(carrier) local _, rec = registry.get(carrier); return rec and rec.cargo or {} end,
  dig_rise = function(id) return digin.rise(id) end,
  dig_form = function(id) local _, rec = registry.get(id); return rec and rec.form end,
  dig_bags = function(id) return digin.bags(id) end,
  radio_said = function(force) local e = storage.eva[force]; return e and e.said or {} end,
  side_key = function(pi, tab) return sidebar.key(pi, tab) end,
  deploy = function(pi) return command.deploy(pi) end,
  deploy_one = function(id) return command.deploy_one(id) end,
  keys_panel = function(pi) return keys.toggle(game.get_player(pi)) end,
  ai_role_units = function(force, role)
    local out = {}
    for id, r in pairs(storage.ai[force] and storage.ai[force].roles or {}) do
      if r == role then
        local e, rec = registry.get(id)
        if e then out[#out + 1] = {id = id, name = e.name, x = e.position.x, y = e.position.y, kind = rec.spec and rec.spec.kind,
          state = rec.dv and rec.dv.state, last = rec.dv and rec.dv.last, h = relief.height_at(e.position.x, e.position.y)} end
      end
    end
    return out
  end,
  radar_point = function(i, c) return sidebar.radar_point(game.get_player(i), c) end,
  blip_of = function(id) return blips.of(id) end,
  -- A click on the radar at a point of the screen (left, or right with SHIFT or not), as on_gui_click gives it.
  radar_click = function(pi, c, right, shift)
    local r = game.get_player(pi).gui.screen.ert_radar
    return sidebar.radar_click{player_index = pi, tick = game.tick, element = r and r.ert_radar_box and r.ert_radar_box.ert_side_map,
      cursor_display_location = c, button = right and defines.mouse_button_type.right or defines.mouse_button_type.left, shift = shift or false}
  end,
  blip_memories = function() return blips.memories() end,
  on_radar = function(name) return shared.on_radar(name) end,
  sidebar_refresh = function(pi) sidebar.refresh(game.get_player(pi)) end,
  force_fire = function(pi, pos) return command.force_fire(pi, pos) end,
  vet_set = function(id, rank) local _, rec = registry.get(id); if rec then veterancy.set(rec, rank) end end,
  vet = function(id) local _, rec = registry.get(id); return rec and rec.vet and {value = rec.vet.value, rank = rec.vet.rank, marked = rec.vet.mark and rec.vet.mark.valid or false} or nil end,
  drive_state = function(id) local _, rec = registry.get(id); local v = rec and rec.dv; return v and {state = v.state, last = v.last,
    bl = v.bl, bd = v.bd, ba = v.ba, waited = v.waited, wp = v.wp, n = v.path and #v.path, speed = rec.e.speed, o = rec.e.orientation} or nil end,
  crushed = function(force) return storage.crush and storage.crush.n[force] or 0 end,
  -- (The scatter from crushers: how many men ran, and whether one is running now.)
  scattered = function() return storage.scatter and storage.scatter.n or 0 end,
  -- (The trees set alight so far, scripts/treefire.lua.)
  treefires = function() return treefire.count() end,
  scattering = function(id) local _, rec = registry.get(id); return rec ~= nil and rec.scatter ~= nil end,
  shared_of = function(k) return shared[k] end,
  -- (The sites' pay shown: how many, the last, and the texts up now with whom they show to.)
  pay_shown = function()
    local s = storage.derricks
    local up = {}
    for _, x in ipairs(s.texts or {}) do
      if x.obj.valid then
        local fs = {}
        for _, f in pairs(x.obj.forces or {}) do fs[#fs + 1] = f.name end
        up[#up + 1] = {text = x.obj.text, forces = fs, y = x.obj.target.position.y, colour = x.obj.color}
      end
    end
    return {n = s.shown and s.shown.n or 0, last = s.shown and s.shown.last, up = up}
  end,
  tab_of = function(name) local b = shared.BUILD[name]; return b and b.tab end,
  price_of = function(name) local s = shared.BUILD[name]; return s and shared.PRICE[s.price].cost or 0 end,
  -- (A faction's AI choices, shared.AI_FACTION's, for tests: its spare defence, its deployable, its refinery.)
  ai_faction = function(faction) return shared.AI_FACTION[faction] end,
  -- Every unit of a force: {id, name, x, y, order} (the tests' scripted Engineer reads its own army so).
  select_building = function(pi, id) command.select_building(pi, id) end,
  -- (The buildings selected, the primary first; the rally lines its player sees; the tool's selection over an area,
  -- a click when the area is under a tile, at this tick: the ui test's.)
  buildings_selected = function(pi) return command.buildings(pi) end,
  rally_lines = function(pi) return command.rally_lines(pi) end,
  rally_of = function(id) return command.rally_of(id) end,
  tool_select = function(pi, area, add)
    local es = game.surfaces.nauvis.find_entities_filtered{area = area}
    command.on_selected_area({item = "ert-command-tool", player_index = pi, area = {left_top = {x = area[1][1], y = area[1][2]},
      right_bottom = {x = area[2][1], y = area[2][2]}}, entities = es, tick = game.tick}, add)
    return command.buildings(pi)
  end,
  select_kind = function(pi, name, centre, w, h) return command.select_kind(pi, name, centre, w, h) end,
  guard = function(pi, target) return command.guard(pi, target) end,
  scatter = function(pi) return command.scatter(pi, rng) end,
  waypoint = function(pi, pos, attackmove) return command.waypoint(pi, pos, attackmove) end,
  set_mode = function(pi, mode) command.set_mode(pi, mode) end,
  placing = function(pi, on)
    local p = game.get_player(pi)
    if on then sidebar.start_placing(p, "structures", "ert-generator") else sidebar.stop_placing(p) end
    return sidebar.reach_shown(pi)
  end,
  ack_last = function(pi) return storage.cmd.ack_kind and storage.cmd.ack_kind[pi] end,
  mode_of = function(pi) return storage.cmd.mode and storage.cmd.mode[pi] end,
  right_click = function(pi, pos) right_click({player_index = pi, cursor_position = pos, tick = game.tick}) end,
  placing_tab = function(pi) return storage.side.placing[pi] end,
  -- The radar's held marks for the player's side: {[cell] = sprite}, counted by sprite.
  radar_held = function(pi)
    local p = game.get_player(pi)
    local _, half = sidebar.radar_geometry()
    local out = {}
    for _, s in pairs(sidebar.held_cells(p.force.name, half, 2 * half / sidebar.radar_cells)) do out[s] = (out[s] or 0) + 1 end
    return out
  end,
  mode_click = function(pi, pos)
    -- A mode's click, as the tool's zero-area selection gives it.
    -- (What stands at the point is the selection's entity, as a click on it gives it.)
    local ents = game.surfaces.nauvis.find_entities_filtered{area = {{pos.x - 0.5, pos.y - 0.5}, {pos.x + 0.5, pos.y + 0.5}}}
    command.on_selected_area({item = "ert-command-tool", player_index = pi, area = {left_top = pos, right_bottom = pos}, entities = ents, tick = game.tick}, false)
  end,
  set_primary = function(pi, id) command.select_building(pi, id) end,
  sell = function(force, id) return upkeep.sell(force, id) end,
  repair = function(force, id) return upkeep.toggle_repair(force, id) end,
  base_list = function(force)
    local out = {}
    for _, b in ipairs(base.list(force)) do out[#out + 1] = {id = b.id, name = b.name, x = b.e.position.x, y = b.e.position.y, health = b.e.health} end
    return out
  end,
  units = function(force)
    local out = {}
    for _, rec in ipairs(registry.each()) do
      if rec.kind == "unit" and rec.e.force.name == force then
        local p = rec.e.position
        out[#out + 1] = {id = rec.id, name = rec.base, x = p.x, y = p.y, order = rec.spec and rec.spec.kind or "none",
          health = rec.e.health / rec.e.max_health, hidden = rec.hidden}
      end
    end
    return out
  end,
  wave_log = function(force) local a = storage.ai[force]; return a and a.wave_log or {} end,
  mission_tile = function(x, y) return slice.tile_at(x, y) end,
  mission_spots = function()
    local m = campaign.mission()
    local sp = (m and m.spots) and m.spots() or slice.spots()
    -- (Its functions left out, the city map's: a remote call copies no function.)
    local out = {}
    for k, v in pairs(sp) do if type(v) ~= "function" then out[k] = v end end
    return out
  end,
  ai_start = function(force, faction, enemy, enemy_home, difficulty, plan) brain.start(force, faction, enemy, enemy_home, difficulty, plan) end,
  -- A building of its template at its kind's first free slot, free (the missions' way; the bench's base).
  ai_establish = function(force, name) return brain.establish(force, name) end,
  ai_template = function(faction) return shared.AI_TEMPLATES[faction] end,
  -- A mission beat by name (scripts/missions/beats.lua), for the tests: beats(fn, args...).
  beats = function(fn, ...) return beats[fn](...) end,
  beats_pan = function(pi, pos, opts) return beats.pan(game.get_player(pi), pos, opts) end,
  ore_lay = function(list) ore.lay(game.surfaces.nauvis, list) end,
  ai_role = function(force, id, role) storage.ai[force].roles[id] = role end,
  -- (A test's word on an AI's state: one field.)
  ai_set = function(force, k, v) storage.ai[force][k] = v end,
  ai_lines = function(force) return brain.lines(force) end,
  ai_state = function(force)
    local a = storage.ai[force]
    if not a then return nil end
    local roles = {}
    for _, r in pairs(a.roles) do roles[r] = (roles[r] or 0) + 1 end
    return {stats = a.stats, roles = roles, wave = a.wave, last_wave = a.last_wave, facing = a.facing, home = a.home,
      slots = a.slots, log = a.log, order_done = a.order_done, grudge = a.grudge, plan = a.plan, faction = a.faction,
      -- (Its opening's first-attack window: the tests' bounds.)
      first_attack = (shared.AI_PLANS[a.faction][a.plan] or {}).first_attack or shared.AI.first_attack}
  end,
  -- (Each of a side's wave or push units: its order, retries and holds, tests/ert-sim's match dump.)
  -- The driver's diary (drive.lua note): its events, each kind's ticks under way and at a standstill.
  -- Cars within r of x,y: each one's box, heading, state, goal and the way it follows (drive.lua), for a snapshot.
  drive_cars_near = function(x, y, r)
    local out = {}
    for _, rec in ipairs(registry.each()) do
      if rec.mover == "car" and rec.e.valid then
        local p = rec.e.position
        if (p.x - x) ^ 2 + (p.y - y) ^ 2 <= r * r then
          local v, way = rec.dv or {}, {}
          for i, w in ipairs(v.path or {}) do way[i] = {w.position.x, w.position.y} end
          local b = rec.e.prototype.collision_box
          out[#out + 1] = {id = rec.id, base = rec.base, force = rec.e.force.name, x = p.x, y = p.y, o = rec.e.orientation,
            box = {b.left_top.x, b.left_top.y, b.right_bottom.x, b.right_bottom.y}, state = v.state, goal = v.goal, wp = v.wp, way = way}
        end
      end
    end
    return out
  end,
  drive_log = function() local d = storage.drive or {}; return {log = d.log or {}, lost = d.lost or {}, under = d.under or {}, yielded = d.yielded or 0, lost_by = d.lost_by or {}, reqs = d.reqs or 0, req_wait = d.req_wait or 0, arrived = d.arrived or 0, gave_up = d.gave_up or 0} end,
  ai_wave_units = function(force)
    local a = storage.ai[force]
    if not a then return nil end
    local out = {}
    for id, role in pairs(a.roles) do
      if role == "wave" then
        local e, rec = registry.get(id)
        if e and e.valid then
          out[#out + 1] = {name = e.name, x = e.position.x, y = e.position.y, health = e.health, spec = rec.spec, retries = rec.retries,
            kept = a.treads and a.treads.kept[id] and true, scatter = a.treads and a.treads.scatter[id] and true, breach = a.breach and a.breach[id] and true,
            moving = e.commandable and e.commandable.moving_state}
        end
      end
    end
    return {units = out, push = a.push and {state = a.push.state, sent = a.push.sent, target = a.push.target, went = a.push.went, seen_at = a.push.seen_at}}
  end,
  set_faction = function(force, faction) production.set_faction(force, faction) end,
  ore = function(pos, amount, name)
    local e = game.surfaces.nauvis.create_entity{name = name or shared.ORE_NAME, position = pos, amount = amount or 5000}
    if e then ore.note(e.position.x, e.position.y) end
    return e
  end,
  id_of = function(e) return registry.id(e) end,
  trucks = function() return {filled = storage.trucks_filled or 0, unloaded = storage.trucks_unloaded or 0} end,
  flag_seen = function(key, viewer) return flags.seen(key, viewer) end,
  flag_tint = function(key, viewer) return flags.tint(key, viewer) end,
  supply_cap = function() return rules.cap() end,
  -- A spectator: the fog gone for everyone, the player's briefing skipped, the player a free spectator.
  spectate = function(pi)
    reveal()
    if storage.campaign then storage.campaign.briefed[pi] = true end
    local p = game.get_player(pi)
    if p then
      if p.gui.screen.ert_brief then p.gui.screen.ert_brief.destroy() end
      p.set_controller{type = defines.controllers.spectator}
    end
    game.tick_paused = false
  end,
  aar = function() return aar.record() end,
  supply_of = function(name) return shared.supply_of(name) end,
  -- A harvester's numbers (tests time their rounds by them).
  harvest_numbers = function() return {fill = shared.HARVEST.fill, unload = shared.HARVEST.unload, pays = shared.TRUCK.pays,
    derrick = shared.DERRICK.income} end,
  -- The map's ore fields, each with what is left (a test's reading).
  ore_fields = function()
    local out = {}
    for _, f in ipairs(ore.fields()) do
      out[#out + 1] = {n = f.n, kind = f.kind, x = f.x, y = f.y, x0 = f.x0, y0 = f.y0, size = f.size, placed = f.placed, want = f.want, left = ore.left(f)}
    end
    return out
  end,
  harvest = function(id) local _, rec = registry.get(id); return rec and rec.harvest and rec.harvest.state end,
  -- A harvester's round as a test reads it: its state, load, credits carried, refinery and dock, and the docks' holders.
  harvest_info = function(id)
    local _, rec = registry.get(id)
    local h = rec and rec.harvest
    if not h then return nil end
    local d = h.ref and storage.trucks_docks and storage.trucks_docks[h.ref]
    return {state = h.state, load = h.load or 0, carried = trucks.carried(rec), ref = h.ref, claim = h.claim,
      dock = d and {x = d.x, y = d.y}, at = h.at, resumed = storage.trucks_resumed or 0,
      drive = rec.dv and ((rec.dv.reverse and "reverse-" or "") .. tostring(rec.dv.state))
        or (rec.e.valid and rec.e.commandable and string.format("cmd %s moving %s distr %s",
          tostring(rec.e.commandable.command and rec.e.commandable.command.type), tostring(rec.e.commandable.moving_state), tostring(rec.e.commandable.distraction_command ~= nil))),
      speed = rec.e.valid and rec.e.speed}
  end,
  dock_of = function(ref_id) local d = storage.trucks_docks and storage.trucks_docks[ref_id]; return d and {x = d.x, y = d.y, by = d.by} end,
  memories = function() local n = 0; for _ in pairs(storage.fog.memory or {}) do n = n + 1 end; return n end,
  belief_lines = function(force) return ai_panel.lines(force) end,
  belief_unit = function(force, id)
    local b = belief.of(force); local u = b and b.units[id]
    return u and {kind = u.kind, x = u.x, y = u.y, seen = u.seen, weight = belief.weight(u)}
  end,
  belief_structure = function(force, id) local b = belief.of(force); return b and b.structures[id] ~= nil end,
  belief_derrick = function(force, n) local b = belief.of(force); return b and b.derricks[n] end,
  belief_strength = function(force, x, y, r) return belief.strength(force, x, y, r) end,
  belief_counts = function(force) local b = belief.of(force); return b and {reads = b.reads, peeks = b.peeks} end,
  -- A module switched off, for measuring its cost or seeing its checks fail (tests only): "sight", "fog", "engage".
  off = function(name) storage.off = storage.off or {}; storage.off[name] = true end,
  on = function(name) if storage.off then storage.off[name] = nil end end,
})
