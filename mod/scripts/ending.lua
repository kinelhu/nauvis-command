-- The end of a game (the menu pass, 2026-12-04; docs/release/menu-proposal.md 3.5 and 3.6; the author's decisions that
-- day, C&C's words, a banner in the faction's style, EVA's line). At the result the battlefield runs slow for a moment
-- with the camera on the last building to fall, EVA says it, then the game pauses under a dark plate and the banner:
-- MISSION ACCOMPLISHED or MISSION FAILED. Continue goes to the score page, drawn from the after-action record
-- (scripts/aar.lua) for both sides: Summary (bars a side, the most valuable unit, orders a minute), Graph (army worth
-- and income over time, the buildings lost on a strip; lines on the hidden surface seen through a camera,
-- scripts/preview.lua) and Trades (each kind built, lost, its kills and the worth they destroyed).
--   storage.ending = {result, phase = "slow" | "banner" | "done", till = tick, focus = {x, y}}   (a game's)
local shared = require("shared")
local aar = require("scripts.aar")
local screens = require("scripts.screens")
local preview = require("scripts.preview")
local rules = require("scripts.rules")
local view = require("scripts.view")
local skirmish = require("scripts.missions.skirmish")

local ending = {}
local K = shared.SKIRMISH
local T = shared.TEAM

ending.campaign = nil   -- set by control.lua: scripts/campaign.lua
ending.setup = nil      -- set by control.lua: scripts/setup.lua
ending.faction = nil    -- set by control.lua: production.faction
ending.say = nil        -- set by control.lua: eva.say
ending.reveal = nil     -- set by control.lua: the fog gone, every twin shown

local function thousands(n)
  local s = tostring(math.floor(n + 0.5))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end
local function clock(sec) return string.format("%d:%02d", math.floor(sec / 60), math.floor(sec) % 60) end

-- The sides: the player's force and its enemy (the mission's).
local function sides()
  local m = storage.mission
  return (m and m.player) or "player", (m and m.ai) or "foe"
end

-- The last building of the loser's to fall, from the record's moments.
local function last_fall(loser)
  local r = aar.record()
  for i = #((r and r.events) or {}), 1, -1 do
    local ev = r.events[i]
    if ev.kind == "building-lost" and ev.force == loser and ev.x then return {x = ev.x, y = ev.y} end
  end
end

-- The result: the slow-down with the camera on the last fall, EVA's line. Headless (no player to show it to) nothing
-- changes: the tests read the result as before.
function ending.on_result(result)
  local P, G = sides()
  storage.ending = {result = result, phase = "done"}
  if #game.connected_players == 0 then return end
  local slow = K.slow
  storage.ending = {result = result, phase = "slow", till = game.tick + math.ceil(slow.seconds * 60),
    focus = last_fall(result == "won" and G or P)}
  if ending.say then ending.say(P, result == "won" and "mission-accomplished" or "mission-failed") end
  if not game.is_multiplayer() then game.speed = slow.speed end
  -- (The field seen under the banner: the fog gone, the game over. The enemy's base sat dark under it, the shots.)
  if ending.reveal then ending.reveal() end
  for _, p in pairs(game.connected_players) do
    for _, n in ipairs(screens.HUD) do if p.gui.screen[n] then p.gui.screen[n].visible = false end end
    if storage.ending.focus and p.controller_type == defines.controllers.remote then view.look(p, storage.ending.focus) end
  end
end

-- Each tick: the slow-down over, the pause and the banner.
function ending.tick(tick)
  local en = storage.ending
  if not en or en.phase ~= "slow" then return end
  if tick < en.till then
    for _, p in pairs(game.connected_players) do
      for _, n in ipairs(screens.HUD) do if p.gui.screen[n] then p.gui.screen[n].visible = false end end
    end
    return
  end
  en.phase = "banner"
  if not game.is_multiplayer() then game.speed = rules.speed() end
  for _, p in pairs(game.connected_players) do ending.banner(p) end
  if not game.is_multiplayer() then game.tick_paused = true end
  for _, p in pairs(game.connected_players) do screens.shown(p, "ert_end") end
end

-- What the game was: a skirmish's map, or the mission's title; its length.
local function game_name()
  local sk = storage.skirmish
  if sk then return skirmish.map_name(sk.setup.kind, sk.setup.seed) end
  local m = ending.campaign and ending.campaign.mission()
  return m and m.title or ""
end
local function seconds()
  local c = storage.campaign
  if not c then return 0 end
  return ((c.ended or game.tick) - c.started) / 60
end

-- The banner: the plate over the frozen battlefield, the words in the player's faction's frame, Continue.
function ending.banner(p)
  local en = storage.ending
  local won = en and en.result == "won"
  local faction = ending.faction and ending.faction(p.force.name) or "engineer"
  local f = screens.open(p, "ert_end", "ert_plate_dim")
  f.style.horizontal_align = "center"
  f.add{type = "empty-widget"}.style.vertically_stretchable = true
  local known = false
  for _, k in ipairs(K.factions) do known = known or k == faction end
  local style = "ert_banner_" .. (known and faction or K.factions[1])
  local band = f.add{type = "frame", name = "ert_end_band", style = style, direction = "vertical"}
  band.style.horizontal_align = "center"
  band.style.vertical_align = "center"
  local words = band.add{type = "label", name = "ert_end_words", caption = {won and "ert.end-won" or "ert.end-lost"}, style = "ert_banner_label"}
  words.style.font_color = won and {1, 0.92, 0.62} or {1, 0.32, 0.26}
  local under = f.add{type = "flow", name = "ert_end_under", direction = "vertical"}
  under.style.horizontal_align = "center"
  under.style.width = 1100
  local sub = under.add{type = "label", name = "ert_end_sub", caption = {"ert.end-sub", game_name(), clock(seconds())}, style = "ert_screen_heading"}
  sub.style.top_margin = 18
  -- (A mission's reason for a loss that is not the army's: Squatter's Rights' office destroyed.)
  local why = not won and storage.mission and storage.mission.lost_why
  if why then under.add{type = "label", name = "ert_end_why", caption = why, style = "ert_screen_heading"}.style.top_margin = 8 end
  local go = under.add{type = "button", name = "ert_end_continue", caption = {"ert.end-continue"}, style = "ert_start_button"}
  go.style.top_margin = 18
  f.add{type = "empty-widget"}.style.vertically_stretchable = true
end
screens.relayout.ert_end = function(p) ending.banner(p) end

-- A side's numbers from the record.
function ending.numbers(force, other)
  local r = aar.record() or {sides = {}}
  local s = r.sides[force] or {kinds = {}, samples = {}}
  local o = r.sides[other] or {kinds = {}, samples = {}}
  local n = {units_built = 0, units_lost = 0, built = 0, lost = 0, kills = 0, lost_value = 0, destroyed = 0}
  local function is_unit(name)
    local b = shared.BUILD[name]
    return b and b.tab and not shared.STRUCTURE_TABS[b.tab] and not shared.ITEM_TABS[b.tab]
  end
  for name, k in pairs(s.kinds) do
    if not shared.UPGRADE[name] then
      if is_unit(name) then n.units_built, n.units_lost = n.units_built + k.built, n.units_lost + k.lost
      else n.built, n.lost = n.built + k.built, n.lost + k.lost end
      n.kills = n.kills + k.kills
      n.lost_value = n.lost_value + k.lost_value
    end
  end
  for _, k in pairs(o.kinds) do n.destroyed = n.destroyed + k.lost_value end
  local last = s.samples[#s.samples] or {}
  n.earned, n.spent = last.earned or 0, last.spent or 0
  n.efficiency = n.lost_value > 0 and n.destroyed / n.lost_value or nil
  local minutes = math.max(seconds() / 60, 1 / 60)
  n.orders = s.orders
  n.apm = s.orders and s.orders / minutes or nil
  n.mvp = s.mvp
  n.kinds = s.kinds
  n.samples = s.samples
  return n
end

local function colour_of(force)
  local c = storage.team and storage.team[force]
  return T.colours[c] or (game.forces[force] and game.forces[force].color) or {r = 1, g = 1, b = 1}
end
local function side_name(force)
  local f = ending.faction and ending.faction(force)
  return f and {"ert.faction-" .. f} or force
end

-- Summary: a row a measure, each side's bar and figure; then each side's most valuable unit.
local ROWS = {{"units_built", "ert.score-units-built"}, {"units_lost", "ert.score-units-lost"}, {"built", "ert.score-built"},
  {"lost", "ert.score-lost"}, {"earned", "ert.score-earned"}, {"spent", "ert.score-spent"}, {"destroyed", "ert.score-destroyed"}}
local function summary(pane, P, G)
  local a, b = ending.numbers(P, G), ending.numbers(G, P)
  pane.style.horizontal_align = "center"
  local t = pane.add{type = "table", name = "ert_score_summary", column_count = 3}
  t.style.horizontal_spacing, t.style.vertical_spacing = 40, 10
  t.style.top_margin = 20
  t.add{type = "empty-widget"}
  t.add{type = "label", caption = {"ert.score-side-you", side_name(P)}, style = "ert_screen_heading"}
  t.add{type = "label", caption = {"ert.score-side-enemy", side_name(G)}, style = "ert_screen_heading"}
  local function cell(v, top, force, text)
    local fl = t.add{type = "flow", direction = "horizontal"}
    fl.style.vertical_align = "center"
    local bar = fl.add{type = "progressbar", value = top > 0 and v / top or 0, style = "ert_score_bar"}
    bar.style.color = colour_of(force)
    local l = fl.add{type = "label", caption = text or thousands(v), style = "ert_score_figure"}
    l.style.width = 90
    l.style.horizontal_align = "right"
  end
  for _, row in ipairs(ROWS) do
    t.add{type = "label", caption = {row[2]}, style = "ert_score_figure"}
    local top = math.max(a[row[1]], b[row[1]])
    cell(a[row[1]], top, P)
    cell(b[row[1]], top, G)
  end
  t.add{type = "label", caption = {"ert.score-efficiency"}, tooltip = {"ert.score-efficiency-tip"}, style = "ert_score_figure"}
  for _, n in ipairs({a, b}) do
    t.add{type = "label", caption = n.efficiency and string.format("%.1f", n.efficiency) or {"ert.score-no-losses"}, style = "ert_score_figure"}
  end
  t.add{type = "label", caption = {"ert.score-apm"}, tooltip = {"ert.score-apm-tip"}, style = "ert_score_figure"}
  for i, n in ipairs({a, b}) do
    local ai = storage.ai and storage.ai[i == 1 and P or G]
    t.add{type = "label", caption = ai and {"ert.score-ai"} or (n.apm and string.format("%.0f", n.apm) or "0"), style = "ert_score_figure"}
  end
  -- The most valuable unit of each side.
  local mv = pane.add{type = "flow", name = "ert_score_mvps", direction = "horizontal"}
  mv.style.top_margin = 24
  mv.style.horizontal_spacing = 60
  for i, n in ipairs({a, b}) do
    local box = mv.add{type = "flow", direction = "horizontal"}
    box.style.vertical_align = "center"
    local force = i == 1 and P or G
    local m = n.mvp
    box.add{type = "label", caption = {i == 1 and "ert.score-mvp-you" or "ert.score-mvp-enemy"}, style = "caption_label"}
    if m then
      local spr = box.add{type = "sprite", sprite = shared.cameo(m.name, force)}
      spr.style.width, spr.style.height = 50, 40
      spr.style.stretch_image_to_widget_size = true
      box.add{type = "label", caption = {"ert.score-mvp", {"entity-name." .. m.name}, m.rank > 0 and {"ert.rank-" .. m.rank} or {"ert.score-rank-0"},
        thousands(m.value)}}
    else
      box.add{type = "label", caption = {"ert.score-none"}}
    end
  end
  -- And the mission's own lines (a skirmish's map and the enemy's opening; a mission's moments).
  local m = ending.campaign and ending.campaign.mission()
  for i, line in ipairs(m and m.debrief and m.debrief(P) or {}) do
    local l = pane.add{type = "label", name = "ert_score_line_" .. i, caption = line}
    l.style.top_margin = i == 1 and 14 or 0
  end
end

-- Graph: army worth and income a minute over time, both sides, lines on the hidden surface; the buildings lost below.
local GW, GH, GAP = 100, 24, 9
local function graph(pane, P, G, p)
  local s = preview.surface()
  local o = preview.AT.graph
  preview.clear("graph")
  local a, b = ending.numbers(P, G), ending.numbers(G, P)
  local x0, y_army, y_income = o.x - GW / 2, o.y - GAP / 2 - GH, o.y + GAP / 2
  local tiles = {}
  for x = x0 - 40, x0 + GW + 40 do for y = y_army - 30, y_income + GH + 30 do tiles[#tiles + 1] = {name = "out-of-map", position = {x, y}} end end
  s.set_tiles(tiles, true, false)
  local function keep(o2) preview.keep("graph", o2) end
  local tmax = 1
  for _, n in ipairs({a, b}) do for _, sm in ipairs(n.samples) do tmax = math.max(tmax, sm.t) end end
  local function panel(top, title, values)
    keep(rendering.draw_rectangle{surface = s, left_top = {x0, top}, right_bottom = {x0 + GW, top + GH}, color = {0.35, 0.35, 0.35}, width = 2, filled = false})
    keep(rendering.draw_text{surface = s, target = {x0, top - 2.6}, text = title, color = {0.9, 0.9, 0.9}, scale = 4})
    local vmax = 1
    for _, vs in ipairs(values) do for _, v in ipairs(vs[2]) do vmax = math.max(vmax, v[2]) end end
    keep(rendering.draw_text{surface = s, target = {x0 - 0.6, top}, text = thousands(vmax), color = {0.7, 0.7, 0.7}, scale = 3, alignment = "right"})
    keep(rendering.draw_text{surface = s, target = {x0 - 0.6, top + GH - 2.4}, text = "0", color = {0.7, 0.7, 0.7}, scale = 3, alignment = "right"})
    for _, vs in ipairs(values) do
      local c = colour_of(vs[1])
      local last
      for _, v in ipairs(vs[2]) do
        local q = {x0 + v[1] / tmax * GW, top + GH - v[2] / vmax * GH}
        if last then keep(rendering.draw_line{surface = s, from = last, to = q, color = c, width = 6}) end
        last = q
      end
    end
  end
  local function army(n) local out = {}; for _, sm in ipairs(n.samples) do out[#out + 1] = {sm.t, sm.army} end; return out end
  local function income(n)
    local out = {}
    -- (Over each sample's span; the end's last sample, seconds after the one before, read as its own span drew a spike
    -- of sixteen thousand a minute, the shots: a span under half the record's runs on into the next, and a last one
    -- left so is not drawn.)
    local every = (aar.record() or {}).every or 30
    local s0 = n.samples[1]
    for i = 2, #n.samples do
      local s1 = n.samples[i]
      local dt = s1.t - s0.t
      if dt >= every / 2 then
        out[#out + 1] = {s1.t, math.max(0, (s1.earned - s0.earned) * 60 / dt)}
        s0 = s1
      end
    end
    return out
  end
  panel(y_army, {"ert.score-graph-army"}, {{P, army(a)}, {G, army(b)}})
  panel(y_income, {"ert.score-graph-income"}, {{P, income(a)}, {G, income(b)}})
  -- The minutes along the foot, each five.
  local every = tmax > 600 and 5 or 1
  for m = 0, math.floor(tmax / 60), every do
    local x = x0 + m * 60 / tmax * GW
    keep(rendering.draw_text{surface = s, target = {x, y_income + GH + 3.6}, text = tostring(m), color = {0.7, 0.7, 0.7}, scale = 3, alignment = "center"})
  end
  -- The buildings lost, a tick each on a strip a side.
  local r = aar.record()
  for _, ev in ipairs((r and r.events) or {}) do
    if ev.kind == "building-lost" then
      local x = x0 + ev.t / tmax * GW
      local y = y_income + GH + (ev.force == P and 0.6 or 1.8)
      keep(rendering.draw_line{surface = s, from = {x, y}, to = {x, y + 1}, color = colour_of(ev.force), width = 4})
    end
  end
  pane.style.horizontal_align = "center"
  -- (Too short a game for a line: two samples, a minute, at the least.)
  local enough = #a.samples >= 2 or #b.samples >= 2
  if not enough then pane.add{type = "label", name = "ert_score_graph_short", caption = {"ert.score-graph-short"}, style = "ert_score_figure"} end
  local sw, sh = screens.size(p)
  local w = math.max(600, math.min(sw - 120, math.floor((sh - 300) * (GW + 20) / (2 * GH + GAP + 16))))
  local h = math.floor(w * (2 * GH + GAP + 16) / (GW + 20))
  local cam = pane.add{type = "camera", name = "ert_score_graph", position = {o.x, o.y + 2}, surface_index = s.index,
    zoom = w * preview.FIT / ((GW + 20) * 32)}
  cam.style.width, cam.style.height = w, h
  local key = pane.add{type = "label", caption = {"ert.score-graph-key", "[img=ert-swatch-" .. (storage.team and storage.team[P] or "blue") .. "]",
    side_name(P), "[img=ert-swatch-" .. (storage.team and storage.team[G] or "red") .. "]", side_name(G)}}
  key.style.top_margin = 6
end

-- Trades: each kind a row, both sides side by side.
local function trades(pane, P, G)
  pane.style.horizontal_align = "center"
  local fl = pane.add{type = "flow", name = "ert_score_trades", direction = "horizontal"}
  fl.style.horizontal_spacing = 60
  for i, force in ipairs({P, G}) do
    local n = ending.numbers(force, i == 1 and G or P)
    local col = fl.add{type = "flow", direction = "vertical"}
    col.add{type = "label", caption = {i == 1 and "ert.score-side-you" or "ert.score-side-enemy", side_name(force)}, style = "ert_screen_heading"}
    local sp = col.add{type = "scroll-pane", name = "ert_score_trades_" .. i}
    sp.style.maximal_height = 460
    local t = sp.add{type = "table", name = "ert_score_trades_table", column_count = 6}
    t.style.horizontal_spacing = 12
    for _, h in ipairs({"", "ert.score-col-kind", "ert.score-col-built", "ert.score-col-lost", "ert.score-col-kills", "ert.score-col-destroyed"}) do
      t.add{type = "label", caption = h ~= "" and {h} or "", style = "caption_label"}
    end
    local list = {}
    for name, k in pairs(n.kinds) do
      if not shared.UPGRADE[name] and (k.built + k.lost + k.kills) > 0 then list[#list + 1] = {name = name, k = k} end
    end
    table.sort(list, function(x, y)
      if x.k.killed_value ~= y.k.killed_value then return x.k.killed_value > y.k.killed_value end
      if x.k.built ~= y.k.built then return x.k.built > y.k.built end
      return x.name < y.name
    end)
    for _, it in ipairs(list) do
      local spr = t.add{type = "sprite", sprite = shared.cameo(it.name, force)}
      spr.style.width, spr.style.height = 40, 32
      spr.style.stretch_image_to_widget_size = true
      t.add{type = "label", caption = {"entity-name." .. it.name}}
      for _, v in ipairs({tostring(it.k.built), tostring(it.k.lost), tostring(it.k.kills), thousands(it.k.killed_value)}) do
        local l = t.add{type = "label", caption = v}
        l.style.minimal_width = 40
        l.style.horizontal_align = "right"
      end
    end
  end
end

-- The score page.
function ending.score(p, tab)
  local P, G = sides()
  local en = storage.ending or {}
  local won = en.result == "won"
  local f = screens.open(p, "ert_score")
  f.style.padding = 24
  local head = f.add{type = "flow", name = "ert_score_head", direction = "horizontal"}
  head.style.vertical_align = "center"
  local title = head.add{type = "label", caption = {"ert.score-title", {won and "ert.end-won" or "ert.end-lost"}, game_name()}, style = "ert_screen_title"}
  title.style.font_color = won and {1, 0.92, 0.62} or {1, 0.4, 0.32}
  head.add{type = "empty-widget"}.style.horizontally_stretchable = true
  head.add{type = "label", caption = {"ert.score-time", clock(seconds())}, style = "ert_screen_heading"}
  local tabs = f.add{type = "tabbed-pane", name = "ert_score_tabs"}
  tabs.style.vertically_stretchable = true
  tabs.style.horizontally_stretchable = true
  for i, k in ipairs({"summary", "graph", "trades"}) do
    local t = tabs.add{type = "tab", name = "ert_score_tab_" .. k, caption = {"ert.score-tab-" .. k}}
    local pane = tabs.add{type = "flow", name = "ert_score_pane_" .. k, direction = "vertical"}
    pane.style.padding = 12
    pane.style.horizontally_stretchable = true
    tabs.add_tab(t, pane)
    if k == "summary" then summary(pane, P, G) elseif k == "graph" then graph(pane, P, G, p) else trades(pane, P, G) end
    if tab == k then tabs.selected_tab_index = i end
  end
  if not tab then tabs.selected_tab_index = 1 end
  local foot = f.add{type = "flow", name = "ert_score_foot", direction = "horizontal"}
  foot.style.top_margin = 12
  -- (No missions to go back to while the campaign is hidden, the first release's: campaign.shown.)
  if not (ending.campaign and ending.campaign.shown and not ending.campaign.shown()) then
    foot.add{type = "button", name = "ert_score_missions", caption = {"ert.missions"}}
  end
  foot.add{type = "empty-widget"}.style.horizontally_stretchable = true
  local c = storage.campaign
  local m = ending.campaign and ending.campaign.mission()
  if storage.skirmish then
    foot.add{type = "button", name = "ert_score_setup", caption = {"ert.score-setup"}}
    foot.add{type = "button", name = "ert_score_new", caption = {"ert.setup-reroll"}}
  end
  -- (A loss: the replay the obvious one, C&C's; a win with a next mission: that one.)
  foot.add{type = "button", name = "ert_score_restart", caption = {"ert.restart"}, style = won and "button" or "ert_start_button"}
  if won and m and m.next then foot.add{type = "button", name = "ert_score_next", caption = {"ert.next-mission"}, style = "ert_start_button"} end
  storage.score_tab = storage.score_tab or {}
  storage.score_tab[p.index] = tab or "summary"
  return f, c
end
screens.relayout.ert_score = function(p)
  ending.score(p, storage.score_tab and storage.score_tab[p.index])
end

function ending.on_click(e)
  local el = e.element
  if not (el and el.valid) then return false end
  local p = game.get_player(e.player_index)
  local n = el.name
  if n == "ert_end_continue" then
    screens.close(p, "ert_end")
    ending.score(p)
    return true
  end
  if n ~= "ert_score_missions" and n ~= "ert_score_setup" and n ~= "ert_score_new" and n ~= "ert_score_restart" and n ~= "ert_score_next" then
    return false
  end
  local c = storage.campaign
  local m = ending.campaign.mission()
  screens.close(p, "ert_score")
  preview.clear("graph")
  if n == "ert_score_missions" then ending.campaign.screen(p)
  elseif n == "ert_score_setup" then ending.setup.screen(p)
  elseif n == "ert_score_new" then
    local st = ending.setup.get()
    st.seed = ending.setup.fresh_seed()
    ending.setup.start(p, st)
  elseif n == "ert_score_restart" then
    if storage.skirmish then ending.setup.start(p, storage.skirmish.setup)
    else game.tick_paused = false; ending.campaign.restart(c.name, c.seed, c.difficulty) end
  elseif n == "ert_score_next" then
    game.tick_paused = false
    ending.campaign.restart(m.next, c.seed, c.difficulty)
  end
  return true
end

-- A tab chosen: kept for a relayout.
function ending.on_tab(e)
  local el = e.element
  if not (el and el.valid and el.name == "ert_score_tabs") then return false end
  local k = ({"summary", "graph", "trades"})[el.selected_tab_index]
  storage.score_tab = storage.score_tab or {}
  storage.score_tab[e.player_index] = k
  return true
end

return ending
