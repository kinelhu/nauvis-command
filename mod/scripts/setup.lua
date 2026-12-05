-- The skirmish's setup screen and its loading card (the menu pass, 2026-12-04; docs/release/menu-proposal.md 3.2 and
-- 3.3; the author's decisions that day). A full-screen lobby in C&C's manner: the sides (each a faction and a colour,
-- the enemy's difficulty and opening), the settings (credits, supply cap, superweapons, favours, crates, speed) and the
-- map (its kind by a still, this seed's replica, the seed and New map). Every control writes storage.setup at once;
-- Start draws the loading card (the replica, the sides, the rule) and begins the game the tick after, so the card is
-- what the window shows while the map is laid; when it is laid the card offers Begin, the game paused until then.
--   storage.setup = {kind, seed, difficulty, plan, factions = {player, foe}, colours = {player, foe}, credits, cap,
--     superweapons, favours, crates, speed, start, units}   (kept across games: the screen opens on the last setup)
--   storage.pending = {at = tick, setup} | nil   (a begin asked for)
local shared = require("shared")
local mapgen = require("scripts.missions.mapgen")
local skirmish = require("scripts.missions.skirmish")
local screens = require("scripts.screens")
local preview = require("scripts.preview")

local setup = {}
local K = shared.SKIRMISH
local T = shared.TEAM

setup.campaign = nil   -- set by control.lua: scripts/campaign.lua (its screen, restart, brief)

-- A figure with its thousands (5,000).
local function thousands(n)
  local s = tostring(math.floor(n))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end
setup.thousands = thousands

local function fresh_seed()
  local pr = setup.campaign.progress()
  pr.seeds = (pr.seeds or 0) + 1
  return (pr.seeds * 7919 + game.tick * 31) % 1000000
end

setup.fresh_seed = fresh_seed

-- The setup now: the last one, or the defaults with a new seed and each side its faction's colour.
function setup.get()
  if not storage.setup then
    local st = skirmish.defaults()
    st.seed = fresh_seed()
    st.colours = {player = T.default[st.factions.player], foe = T.default[st.factions.foe]}
    storage.setup = st
  end
  -- (A setup kept from before the start's two settings, 2026-12-05: theirs the defaults.)
  local st = storage.setup
  if st.start == nil then st.start = K.start_default end
  if st.units == nil then st.units = K.units_default end
  return st
end

-- The two sides' colours kept apart: a side whose colour the other has takes the next free one (teamcolour's rule).
local function part_colours(st, keep)
  local other = keep == "player" and "foe" or "player"
  if st.colours[other] == st.colours[keep] then
    for _, c in ipairs(T.order) do if c ~= st.colours[keep] then st.colours[other] = c; break end end
  end
end

-- What a side's faction offers as openings: any (the seed's draw), then its plans.
local function plans_of(faction) return shared.AI_DRAW[faction] or {"economy"} end

local function layout(st) return mapgen.generate(st.seed, st.kind) end

-- The replica of the setup's map, its starts in the sides' colours.
local function draw_replica(st)
  preview.replica(layout(st), st.seed .. ":" .. st.kind .. ":" .. st.colours.player .. ":" .. st.colours.foe, st.colours)
end
setup.draw_replica = draw_replica

local function heading(parent, caption) return parent.add{type = "label", caption = caption, style = "ert_screen_heading"} end

local function swatches(parent, side, st)
  local row = parent.add{type = "flow", name = "ert_setup_colours_" .. side, direction = "horizontal"}
  for _, c in ipairs(T.order) do
    local other = side == "player" and "foe" or "player"
    local b = row.add{type = "sprite-button", name = "ert_setup_colour_" .. c, sprite = "ert-swatch-" .. c, style = "ert_swatch",
      tooltip = {"ert.colour-" .. c}, tags = {ert_setup = "colour", side = side, colour = c}}
    b.toggled = st.colours[side] == c
    -- (A colour the other side has is refused: teamcolour's rule, at the click.)
    b.enabled = st.colours[other] ~= c
  end
  return row
end

local function faction_items()
  local items = {}
  for _, f in ipairs(K.factions) do items[#items + 1] = {"ert.faction-" .. f} end
  return items
end
local function index_of(list, v) for i, x in ipairs(list) do if x == v then return i end end return 1 end

-- The sides: a row each.
local function sides(parent, st)
  local box = parent.add{type = "frame", name = "ert_setup_sides", style = "inside_deep_frame", direction = "vertical"}
  box.style.padding = 10
  box.style.horizontally_stretchable = true
  local t = box.add{type = "table", name = "ert_setup_sides_table", column_count = 2}
  t.style.vertical_spacing, t.style.horizontal_spacing = 10, 14
  for _, side in ipairs({"player", "foe"}) do
    t.add{type = "label", caption = {side == "player" and "ert.setup-you" or "ert.setup-enemy"}, style = "ert_screen_heading"}
    local col = t.add{type = "flow", name = "ert_setup_side_" .. side, direction = "vertical"}
    local top = col.add{type = "flow", name = "ert_setup_side_top", direction = "horizontal"}
    top.style.vertical_align = "center"
    top.add{type = "drop-down", name = "ert_setup_faction_" .. side, items = faction_items(),
      selected_index = index_of(K.factions, st.factions[side]), tags = {ert_setup = "faction", side = side}}
    if side == "foe" then
      local diffs = {}
      for _, d in ipairs(K.difficulties) do diffs[#diffs + 1] = {"ert." .. d} end
      top.add{type = "drop-down", name = "ert_setup_difficulty", items = diffs, selected_index = index_of(K.difficulties, st.difficulty),
        tags = {ert_setup = "difficulty"}, tooltip = {"ert.setup-difficulty-tip"}}
      local plans = plans_of(st.factions.foe)
      local items = {{"ert.plan-any"}}
      for _, pl in ipairs(plans) do items[#items + 1] = {"ert.plan-" .. pl} end
      top.add{type = "drop-down", name = "ert_setup_opening", items = items, selected_index = st.plan and (index_of(plans, st.plan) + 1) or 1,
        tags = {ert_setup = "opening"}, tooltip = {"ert.setup-opening-tip"}}
    end
    swatches(col, side, st)
  end
end

-- A setting's row: its label and a drop-down of its choices.
local function choice(t, name, caption, items, selected, tip)
  t.add{type = "label", caption = caption, tooltip = tip}
  t.add{type = "drop-down", name = "ert_setup_" .. name, items = items, selected_index = selected, tags = {ert_setup = name}, tooltip = tip}
end

local function settings(parent, st)
  local box = parent.add{type = "frame", name = "ert_setup_settings", style = "inside_deep_frame", direction = "vertical"}
  box.style.padding = 10
  box.style.horizontally_stretchable = true
  local t = box.add{type = "table", name = "ert_setup_settings_table", column_count = 2}
  t.style.vertical_spacing, t.style.horizontal_spacing = 8, 24
  local credits = {}
  for _, c in ipairs(K.credits) do credits[#credits + 1] = thousands(c) end
  choice(t, "credits", {"ert.setup-credits"}, credits, index_of(K.credits, st.credits), {"ert.setup-credits-tip"})
  -- (The start, RA2's lobby's: its headquarters vehicle or the base, and its starting units, 2026-12-05.)
  local starts = {}
  for _, b in ipairs(K.starts) do starts[#starts + 1] = {"ert.base-" .. b} end
  choice(t, "base", {"ert.setup-base"}, starts, index_of(K.starts, st.start), {"ert.setup-base-tip"})
  local units = {}
  for _, n in ipairs(K.units) do units[#units + 1] = tostring(n) end
  choice(t, "units", {"ert.setup-units"}, units, index_of(K.units, st.units), {"ert.setup-units-tip"})
  local caps = {}
  for _, c in ipairs(K.caps) do caps[#caps + 1] = tostring(c) end
  choice(t, "cap", {"ert.setup-cap"}, caps, index_of(K.caps, st.cap), {"ert.setup-cap-tip"})
  local speeds = {}
  for _, v in ipairs(K.speeds) do speeds[#speeds + 1] = {"ert.setup-speed-x", tostring(v)} end
  choice(t, "speed", {"ert.setup-speed"}, speeds, index_of(K.speeds, st.speed), {"ert.setup-speed-tip"})
  for _, k in ipairs({"superweapons", "favours", "crates"}) do
    t.add{type = "label", caption = {"ert.setup-" .. k}, tooltip = {"ert.setup-" .. k .. "-tip"}}
    t.add{type = "checkbox", name = "ert_setup_" .. k, state = st[k] ~= false, tags = {ert_setup = k}, tooltip = {"ert.setup-" .. k .. "-tip"}}
  end
end

-- The replica's side: as large as the window leaves beside the sides' column, with room for the kinds above it and
-- the map's words beside it (at 1512 by 916, the laptop's, about 570; it was a fixed 380 in a corner of the screen).
local function replica_size(p)
  local w, h = screens.size(p)
  return math.max(280, math.min(h - 330, w - 560 - 400))
end

local function map(parent, st, p)
  local box = parent.add{type = "frame", name = "ert_setup_map", style = "inside_deep_frame", direction = "vertical"}
  box.style.padding = 10
  local kinds = box.add{type = "flow", name = "ert_setup_kinds", direction = "horizontal"}
  kinds.style.horizontal_spacing = 6
  for _, kind in ipairs(K.kinds) do
    local v = kinds.add{type = "flow", name = "ert_setup_kind_" .. kind, direction = "vertical"}
    v.style.horizontal_align = "center"
    local sprite = "ert-map-" .. kind
    local b = v.add{type = "sprite-button", name = "ert_setup_kind_button", style = "ert_map_still", tags = {ert_setup = "kind", kind = kind},
      sprite = helpers.is_valid_sprite_path(sprite) and sprite or nil, tooltip = {"ert.kind-" .. kind .. "-tip"}}
    b.toggled = st.kind == kind
    v.add{type = "label", caption = {"ert.kind-" .. kind}, style = st.kind == kind and "caption_label" or "label"}
  end
  local mid = box.add{type = "flow", name = "ert_setup_map_mid", direction = "horizontal"}
  mid.style.top_margin = 8
  draw_replica(st)
  preview.camera(mid, "ert_setup_replica", replica_size(p), p)
  local side = mid.add{type = "flow", name = "ert_setup_map_side", direction = "vertical"}
  side.style.left_margin = 16
  side.style.width = 260
  side.add{type = "label", name = "ert_setup_map_name", caption = skirmish.map_name(st.kind, st.seed), style = "ert_screen_heading"}
  local about = side.add{type = "label", caption = {"ert.kind-" .. st.kind .. "-tip"}}
  about.style.single_line = false
  about.style.maximal_width = 250
  local L = layout(st)
  local legend = side.add{type = "label", name = "ert_setup_legend", caption = {"ert.setup-legend", #(L.derricks or {}), #(L.sites or {})}}
  legend.style.single_line = false
  legend.style.maximal_width = 250
  legend.style.top_margin = 8
  local row = side.add{type = "flow", name = "ert_setup_seed_row", direction = "horizontal"}
  row.style.top_margin = 12
  row.style.vertical_align = "center"
  row.add{type = "label", caption = {"ert.setup-seed"}}
  local tf = row.add{type = "textfield", name = "ert_setup_seed", text = tostring(st.seed), numeric = true, allow_decimal = false,
    allow_negative = false, tags = {ert_setup = "seed"}, tooltip = {"ert.setup-seed-tip"}}
  tf.style.width = 80
  side.add{type = "button", name = "ert_setup_reroll", caption = {"ert.setup-reroll"}, tags = {ert_setup = "reroll"}}
end

-- The screen, laid out for the player's window (made again on a display change).
function setup.screen(p)
  local st = setup.get()
  local f = screens.open(p, "ert_setup")
  f.style.padding = 24
  local head = f.add{type = "flow", name = "ert_setup_head", direction = "horizontal"}
  head.add{type = "label", caption = {"ert.skirmish"}, style = "ert_screen_title"}
  head.add{type = "empty-widget"}.style.horizontally_stretchable = true
  -- (Back to the mission screen, which the setup screen stands for while the campaign is hidden: campaign.shown.)
  if setup.campaign.shown() then
    head.add{type = "button", name = "ert_setup_back", caption = {"ert.setup-back"}, tags = {ert_setup = "back"}}
  end
  local body = f.add{type = "flow", name = "ert_setup_body", direction = "horizontal"}
  body.style.horizontal_spacing = 32
  body.style.top_margin = 12
  body.style.vertically_stretchable = true
  local left = body.add{type = "flow", name = "ert_setup_left", direction = "vertical"}
  left.style.width = 520
  heading(left, {"ert.setup-sides"})
  sides(left, st)
  heading(left, {"ert.setup-settings"}).style.top_margin = 14
  settings(left, st)
  local right = body.add{type = "flow", name = "ert_setup_right", direction = "vertical"}
  heading(right, {"ert.setup-map"})
  map(right, st, p)
  local foot = f.add{type = "flow", name = "ert_setup_foot", direction = "horizontal"}
  foot.add{type = "label", name = "ert_setup_rule", caption = {"ert.goal-skirmish", {"ert.faction-" .. st.factions.foe}}}
  foot.add{type = "empty-widget"}.style.horizontally_stretchable = true
  foot.add{type = "button", name = "ert_setup_start", caption = {"ert.setup-start"}, style = "ert_start_button", tags = {ert_setup = "start"}}
  if not game.is_multiplayer() then game.tick_paused = true end
  return f
end
screens.relayout.ert_setup = function(p) setup.screen(p) end

-- A control changed: the setup changed, the screen drawn again (its colours and openings follow the sides).
local function changed(p)
  if p.gui.screen.ert_setup then setup.screen(p) end
end

-- The begin asked for: the card now, the game the tick after (the window shows the card while the map is laid).
local function start(p, st)
  -- (A seed typed and not confirmed with Enter: taken as it stands.)
  local f = p.gui.screen.ert_setup
  local tf = f and f.ert_setup_body.ert_setup_right.ert_setup_map.ert_setup_map_mid.ert_setup_map_side.ert_setup_seed_row.ert_setup_seed
  if not st and tf and tonumber(tf.text) then setup.get().seed = math.floor(tonumber(tf.text)) end
  st = st or setup.get()
  screens.close(p, "ert_setup")
  setup.card(p, st, false)
  local copy = {}
  for k, v in pairs(st) do copy[k] = v end
  copy.factions = {player = st.factions.player, foe = st.factions.foe}
  copy.colours = {player = st.colours.player, foe = st.colours.foe}
  -- (Two ticks on: the card drawn by the window between, the click's own tick and the next.)
  storage.pending = {at = game.tick + 2, setup = copy}
  game.tick_paused = false
end
setup.start = start

function setup.on_click(e)
  local el = e.element
  if not (el and el.valid and el.tags) then return false end
  local what = el.tags.ert_setup
  local p = game.get_player(e.player_index)
  if el.name == "ert_loading_go" then setup.begin(p); return true end
  if not what then return false end
  local st = setup.get()
  if what == "colour" then
    local other = el.tags.side == "player" and "foe" or "player"
    if st.colours[other] ~= el.tags.colour then st.colours[el.tags.side] = el.tags.colour end
    changed(p)
  elseif what == "kind" then
    st.kind = el.tags.kind
    changed(p)
  elseif what == "reroll" then
    st.seed = fresh_seed()
    changed(p)
  elseif what == "back" then
    screens.close(p, "ert_setup")
    setup.campaign.screen(p)
  elseif what == "start" then
    start(p)
  else
    return false
  end
  return true
end

-- The drop-downs and switches.
function setup.on_changed(e)
  local el = e.element
  if not (el and el.valid and el.tags and el.tags.ert_setup) then return false end
  local what = el.tags.ert_setup
  local st = setup.get()
  local p = game.get_player(e.player_index)
  if what == "faction" then
    local side = el.tags.side
    local was = st.factions[side]
    st.factions[side] = K.factions[el.selected_index]
    -- (A side still on its faction's colour takes its new faction's; the other side parted from it.)
    if st.colours[side] == T.default[was] then st.colours[side] = T.default[st.factions[side]] end
    part_colours(st, side)
    if side == "foe" then st.plan = nil end
  elseif what == "difficulty" then st.difficulty = K.difficulties[el.selected_index]
  elseif what == "opening" then
    local plans = plans_of(st.factions.foe)
    st.plan = el.selected_index > 1 and plans[el.selected_index - 1] or nil
  elseif what == "credits" then st.credits = K.credits[el.selected_index]
  elseif what == "base" then st.start = K.starts[el.selected_index]
  elseif what == "units" then st.units = K.units[el.selected_index]
  elseif what == "cap" then st.cap = K.caps[el.selected_index]
  elseif what == "speed" then st.speed = K.speeds[el.selected_index]
  elseif what == "superweapons" or what == "favours" or what == "crates" then st[what] = el.state
  elseif what == "seed" then
    local n = tonumber(el.text)
    if not n then return true end
    st.seed = math.floor(n)
  else
    return false
  end
  changed(p)
  return true
end

-- The loading card: the replica and the sides, the map's name, the rule; "laying the map" until it is laid, then Begin.
function setup.card(p, st, ready)
  local f = screens.open(p, "ert_loading")
  f.style.padding = 40
  f.style.vertical_align = "center"
  local top = f.add{type = "empty-widget"}
  top.style.vertically_stretchable = true
  local row = f.add{type = "flow", name = "ert_loading_row", direction = "horizontal"}
  row.style.horizontal_spacing = 32
  row.add{type = "empty-widget"}.style.horizontally_stretchable = true
  draw_replica(st)
  local _, wh = screens.size(p)
  preview.camera(row, "ert_loading_replica", math.max(300, math.min(640, wh - 240)), p)
  local text = row.add{type = "flow", name = "ert_loading_text", direction = "vertical"}
  text.style.vertical_spacing = 8
  text.add{type = "label", caption = skirmish.map_name(st.kind, st.seed), style = "ert_screen_title"}
  local function side_line(side)
    local mark = "[img=ert-swatch-" .. st.colours[side] .. "]"
    if side == "player" then return {"ert.loading-you", mark, {"ert.faction-" .. st.factions.player}} end
    return {"ert.loading-enemy", mark, {"ert.faction-" .. st.factions.foe}, {"ert." .. st.difficulty},
      st.plan and {"ert.plan-" .. st.plan} or {"ert.plan-any"}}
  end
  text.add{type = "label", caption = side_line("player"), style = "ert_screen_heading"}
  text.add{type = "label", caption = side_line("foe"), style = "ert_screen_heading"}
  text.add{type = "label", caption = {"ert.loading-rules", thousands(st.credits), st.cap}}
  text.add{type = "label", name = "ert_loading_start", caption = {"ert.loading-start", {"ert.base-" .. (st.start or K.start_default)},
    st.units or K.units_default}}
  local off = {}
  for _, k in ipairs({"superweapons", "favours", "crates"}) do if st[k] == false then off[#off + 1] = k end end
  if #off > 0 then
    local parts = {""}
    for i, k in ipairs(off) do parts[#parts + 1] = {"ert.setup-" .. k}; if i < #off then parts[#parts + 1] = ", " end end
    text.add{type = "label", caption = {"ert.loading-off", parts}}
  end
  if st.speed ~= 1 then text.add{type = "label", caption = {"ert.loading-speed", tostring(st.speed)}} end
  local rule = text.add{type = "label", caption = {"ert.loading-win"}, style = "caption_label"}
  rule.style.top_margin = 10
  -- (With its headquarters vehicle alone, how to deploy it first: ALT + D, 2026-12-05.)
  if (st.start or K.start_default) == "mcv" then
    local dep = text.add{type = "label", name = "ert_loading_deploy", caption = {"ert.brief-skirmish-deploy-" .. st.factions.player}}
    dep.style.single_line = false
    dep.style.maximal_width = 380
  end
  -- (The player's faction's way to capture: a Grubstake player trains claim jumpers, 2026-12-04.)
  local how = text.add{type = "label", name = "ert_loading_capture", caption = {"ert.brief-skirmish-capture-" .. st.factions.player}}
  how.style.single_line = false
  how.style.maximal_width = 380
  local tip = text.add{type = "label", caption = {"ert.loading-keys"}}
  tip.style.single_line = false
  tip.style.maximal_width = 380
  local status = text.add{type = "flow", name = "ert_loading_status", direction = "horizontal"}
  status.style.top_margin = 18
  if ready then
    status.add{type = "button", name = "ert_loading_go", caption = {"ert.begin"}, style = "ert_start_button", tags = {ert_setup = "go"}}
  else
    status.add{type = "label", name = "ert_loading_laying", caption = {"ert.loading-laying", {"ert.kind-" .. st.kind}}, style = "ert_screen_heading"}
  end
  row.add{type = "empty-widget"}.style.horizontally_stretchable = true
  local bottom = f.add{type = "empty-widget"}
  bottom.style.vertically_stretchable = true
  storage.card = storage.card or {}
  storage.card[p.index] = {setup = st, ready = ready}
end
screens.relayout.ert_loading = function(p)
  local c = storage.card and storage.card[p.index]
  if c then setup.card(p, c.setup, c.ready) end
end

-- The skirmish's briefing (campaign.brief): the card, ready, the game paused until Begin.
function setup.brief(p)
  local sk = storage.skirmish
  if not sk then return false end
  setup.card(p, sk.setup, true)
  if not game.is_multiplayer() then game.tick_paused = true end
  screens.shown(p, "ert_loading")
  return true
end

-- Begin pressed on the card.
function setup.begin(p)
  local _, c = setup.campaign.mission()
  if c then c.briefed[p.index] = true end
  screens.close(p, "ert_loading")
  if storage.card then storage.card[p.index] = nil end
  game.tick_paused = false
end

-- Each tick: a begin asked for, run once its tick comes.
function setup.tick(tick)
  local pd = storage.pending
  if not pd or tick < pd.at then return end
  storage.pending = nil
  local st = pd.setup
  setup.campaign.restart("skirmish", st.seed, st.difficulty, st.plan, st)
end

return setup
