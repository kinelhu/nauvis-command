-- The sidebar (DESIGN.md, The sidebar), drawn from scripts/production.lua's model: credits and power at its head, then a
-- block a tab open. A click buys (or, on a ready structure, hands the player its cursor ghost to place); a right-click
-- cancels the last of that item queued, its paid share refunded. Placing: the player clicks the ghost down, the mod
-- checks it (base.can_place) and puts the building there, or refuses with a flash and keeps the ghost in the cursor.
--   storage.side = {placing = {[player] = tab}, sig = {[player] = string}}
local shared = require("shared")
local rules = require("scripts.rules")
local screens = require("scripts.screens")
local ledger = require("scripts.ledger")
local base = require("scripts.base")
local production = require("scripts.production")
local derricks = require("scripts.derricks")
local view = require("scripts.view")
local walls = require("scripts.walls")
local fog = require("scripts.fog")
local sight = require("scripts.sight")
local words = require("scripts.words")

local sidebar = {}

local REFRESH = 10
local CAMEO = shared.CAMEO
local COLUMNS = CAMEO.columns
local STRIP, TICK = 12, 40   -- the power strip's width; the credits' count, a tick
local WIDTH = COLUMNS * (CAMEO.width + 4) + 16 + STRIP + 4 + 12   -- pixels at scale 1 (the strip and the pane's bar
-- beside the cameos): fixed, so it sits flush with the screen's right edge

function sidebar.init() storage.side = storage.side or {placing = {}, sig = {}} end

local function tooltip(name)
  local pr = shared.PRICE[shared.BUILD[name].price]
  local u = shared.UPGRADE[name]
  if u then return {"ert.up-tooltip", u.label, pr.cost, pr.time, {"ert.up-" .. (u.line or u.unique) .. "-what"}} end
  -- (The rest from shared.lua, never typed: its role, its numbers, its weapon's best and worst armour, what it needs.)
  local lines = {"", {"ert.build-tooltip", prototypes.entity[name].localised_name, pr.cost, pr.time}}
  local function add(l) lines[#lines + 1] = "\n"; lines[#lines + 1] = l end
  add({"ert.role-" .. name})
  local st = shared.STATS[name]
  if st and st.health then add({"ert.tip-stats", st.health, {"ert.armour-" .. (st.armour or "structure")}}) end
  if st and st.warhead and shared.WARHEAD[st.warhead] then
    local best, worst, bv, wv
    for a, v in pairs(shared.WARHEAD[st.warhead]) do
      if not bv or v > bv then best, bv = a, v end
      if not wv or v < wv then worst, wv = a, v end
    end
    add({"ert.tip-weapon", {"ert.warhead-" .. st.warhead}, st.range or 1, {"ert.armour-" .. best}, {"ert.armour-" .. worst}})
  end
  if shared.AIR[name] then add({"ert.tip-flies"}) end
  if shared.TRANSPORT.carriers[name] then add({"ert.tip-carries", shared.TRANSPORT.carriers[name]}) end
  if st and st.min_range then add({"ert.tip-min-range", st.min_range}) end
  if st and st.chain then add({"ert.tip-chain", st.chain.jumps}) end
  local spec = shared.BUILD[name]
  if spec.needs and #spec.needs > 0 then
    local ns = {""}
    for i, n in ipairs(spec.needs) do
      if i > 1 then ns[#ns + 1] = ", " end
      ns[#ns + 1] = prototypes.entity[n] and prototypes.entity[n].localised_name or n
    end
    add({"ert.tip-needs", ns})
  end
  if spec.draw then add({"ert.tip-draw", spec.draw}) end
  if spec.supply then add({"ert.tip-supply", spec.supply}) end
  -- (Nested two deep: a localised string takes twenty parameters at most.)
  local out, cur = {""}, nil
  for i = 2, #lines do
    if not cur or #cur >= 18 then cur = {""}; out[#out + 1] = cur end
    cur[#cur + 1] = lines[i]
  end
  return out
end

local function signature(force)
  local s = {}
  for _, tab in ipairs(shared.TABS) do
    if production.open(force, tab) then s[#s + 1] = tab .. ":" .. table.concat(production.offers(force, tab), ",") end
  end
  return table.concat(s, ";")
end

local function build(p, force)
  local old = p.gui.screen.ert_side
  if old then old.destroy() end
  local f = p.gui.screen.add{type = "frame", name = "ert_side", direction = "vertical"}
  f.style.padding = 6
  f.style.width = WIDTH
  -- The credits as C&C's console shows them (the UI consult's 2.3): a large figure counting toward the balance, the
  -- income beside it, the derricks in its tooltip.
  local head = f.add{type = "flow", name = "ert_side_head", direction = "horizontal"}
  head.style.vertical_align = "bottom"
  head.add{type = "label", name = "ert_side_credits", style = "ert_credits", caption = "0"}
  local gap = head.add{type = "empty-widget"}
  gap.style.horizontally_stretchable = true
  local inc = head.add{type = "label", name = "ert_side_income"}
  inc.style.bottom_padding = 4
  -- C&C's two buttons: sell and repair the building selected (upkeep.lua; ALT + X and ALT + R too).
  local row = f.add{type = "flow", name = "ert_side_tools", direction = "horizontal"}
  row.add{type = "button", name = "ert_side_sell", caption = {"ert.sell"}, tooltip = {"ert.sell-tooltip"}}
  row.add{type = "button", name = "ert_side_repair", caption = {"ert.repair"}, tooltip = {"ert.repair-tooltip"}}
  -- The powers, each on a clock (the mechanics consult's item 5): a row of their own, each button its wait.
  local pw = f.add{type = "flow", name = "ert_side_powers", direction = "horizontal"}
  -- (Its side's own top weapon: the Engineer's missile, Grubstake's rocket storm; words.lua.)
  local P = shared.POWERS[words.faction(force) == "grubstake" and "storm" or "nuke"]
  pw.add{type = "button", name = "ert_side_strike", caption = {words.key(force, "strike")},
    tooltip = {words.key(force, "strike-tooltip"), P.ring, P.damage, P.radius, P.charge, P.shells, P.spread}}
  -- (The favours' tree, Generals' star: always there, blinking with a point to spend; favours_ui.lua's.)
  pw.add{type = "button", name = "ert_side_favours", caption = {"ert.favours-button"}, style = "confirm_button"}
  -- (The enemy's strike clock: shown while an enemy has an uplink standing.)
  local es = f.add{type = "label", name = "ert_side_enemy_strike", caption = "", tooltip = {"ert.enemy-strike-tooltip"}}
  es.style.font_color, es.style.font = {1, 0.4, 0.3}, "default-bold"
  es.visible = false
  -- The command bar: the order keys as buttons (Q, F, G, X), for the selected units.
  local cmd = f.add{type = "flow", name = "ert_side_orders", direction = "horizontal"}
  for _, k in ipairs({"attack", "stop", "guard", "scatter"}) do
    local b = cmd.add{type = "button", name = "ert_side_order_" .. k, caption = {"ert.order-" .. k}, tooltip = {"ert.order-" .. k .. "-tooltip"}, tags = {ert_order = k}}
  end
  -- The buttons share the frame's width (the engine's buttons are 108 wide at least: Repair and Scatter ran past the
  -- frame's edge, the screenshots showed).
  for _, flow in ipairs({row, cmd, pw}) do
    flow.style.horizontal_spacing = 2
    for _, b in ipairs(flow.children) do
      b.style.minimal_width, b.style.horizontally_stretchable = 0, true
      b.style.left_padding, b.style.right_padding = 2, 2
      if flow == cmd then b.style.font = "default-small-semibold" end
    end
  end
  -- Power as C&C shows it: a bar of the draw against the supply, green with room, amber near full, red when short.
  f.add{type = "label", name = "ert_side_power"}
  -- The body: the power strip down the cameos' left edge, the cameos in a pane that scrolls on a short screen. (The
  -- strip inside the pane, scrolling with the cameos: beside it, as tall as all of them, it held the body taller than
  -- the screen, the pane never scrolled and the frame cut off the tabs at its foot: the upgrades' heading showing and
  -- its cameos out of reach.)
  local body = f.add{type = "flow", name = "ert_side_body", direction = "horizontal"}
  body.style.vertically_stretchable, body.style.vertically_squashable = true, true
  local pane = body.add{type = "scroll-pane", name = "ert_side_scroll", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto-and-reserve-space"}
  pane.style.vertically_stretchable, pane.style.vertically_squashable = true, true
  pane.style.padding = 0
  local inner = pane.add{type = "flow", name = "ert_side_inner", direction = "horizontal"}
  inner.style.horizontal_spacing = 4
  local strip = inner.add{type = "flow", name = "ert_side_strip", direction = "vertical"}
  strip.style.vertical_spacing = 0
  strip.style.width = STRIP
  local top = strip.add{type = "sprite", name = "ert_strip_top", sprite = "ert-power-dark"}
  top.style.stretch_image_to_widget_size, top.style.width = true, STRIP
  local fill = strip.add{type = "sprite", name = "ert_strip_fill", sprite = "ert-power-green"}
  fill.style.stretch_image_to_widget_size, fill.style.width = true, STRIP
  local block = inner.add{type = "flow", name = "ert_side_block", direction = "vertical"}
  block.style.vertical_spacing = 2
  local rows = 0
  for _, tab in ipairs(shared.TABS) do
    -- (A tab with nothing to offer not drawn: Claim allows no defences, and its empty tab stood labelled.)
    if production.open(force, tab) and #production.offers(force, tab) > 0 then
      -- (Its key on its header, C&C's: Z, C, V, B.)
      local k = sidebar.KEYS[tab]
      block.add{type = "label", name = "ert_side_label_" .. tab, style = "caption_label",
        caption = k and {"", {"ert.tab-" .. tab}, "  [color=150,150,150][", k, "][/color]"} or {"ert.tab-" .. tab}}
      local grid = block.add{type = "table", name = "ert_side_tab_" .. tab, column_count = COLUMNS}
      rows = rows + 1 + math.ceil(#production.offers(force, tab) / COLUMNS) * 3.4
      grid.style.horizontal_spacing, grid.style.vertical_spacing = 4, 4
      for _, name in ipairs(production.offers(force, tab)) do
        -- A cameo (the UI consult, item 1): its picture on the plate, the clock wipe over it, its state's word across
        -- its foot, its price under it.
        local cell = grid.add{type = "flow", name = "ert_build_" .. name, direction = "vertical"}
        cell.style.vertical_spacing = 0
        -- (Its side's colour's cameo where it has one: the infantry's, one a team colour.)
        local pic = shared.BUILD[name].picture or shared.cameo(name, force)
        local b = cell.add{type = "sprite-button", name = "ert_build_button", style = "ert_cameo", sprite = pic,
          tooltip = tooltip(name), tags = {ert_build = name, ert_tab = tab}}
        -- (Both buttons: the right-click that holds and cancels never reached the handler in the window; the ui test
        -- calls the handler and passed.)
        b.mouse_button_filter = {"left-and-right"}
        local wipe = b.add{type = "sprite", name = "ert_cameo_wipe", sprite = "ert-wipe-0", style = "ert_cameo_wipe"}
        wipe.ignored_by_interaction, wipe.visible = true, false
        local word = b.add{type = "label", name = "ert_cameo_word", style = "ert_cameo_state", caption = ""}
        word.ignored_by_interaction = true
        -- (Over the picture: the button's children stand in its own flow; the word is pulled up onto the wipe.)
        word.style.top_margin = -(CAMEO.height - 4)
        cell.add{type = "label", name = "ert_cameo_price", style = "ert_cameo_price", caption = tostring(shared.PRICE[shared.BUILD[name].price].cost)}
      end
    end
  end
  -- (The strip as tall as the cameos, in rows of 24 px: a header one, a cameo row 3.4 of them.)
  storage.side.block_h = storage.side.block_h or {}
  storage.side.block_h[p.index] = math.floor(rows * 24)
  f.add{type = "label", name = "ert_side_units"}
  return f
end

-- A tab's grid of cameos, inside the body's pane.
function sidebar.grid(f, tab)
  local b = f.ert_side_body
  return b and b.ert_side_scroll.ert_side_inner.ert_side_block["ert_side_tab_" .. tab]
end

-- 12345 as "12,345".
local function thousands(n)
  local s = tostring(math.floor(n))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end
sidebar.thousands = thousands

local function update(p, f, force)
  local bal = math.floor(ledger.balance(force))
  local n, pay = derricks.held(force)
  -- The figure counts toward the balance, TICK a tick, with a click while it moves (C&C's ticking credits). What it
  -- shows is kept in storage: a GUI's caption is the game's state, and a module's local lost at a load desyncs.
  storage.side.shown = storage.side.shown or {}
  local shown = storage.side.shown[p.index] or bal
  if shown ~= bal then
    local step = TICK * REFRESH
    shown = shown < bal and math.min(bal, shown + step) or math.max(bal, shown - step)
    if game.tick % (2 * REFRESH) < REFRESH then p.play_sound{path = "utility/list_box_click", volume_modifier = 0.25} end
  end
  storage.side.shown[p.index] = shown
  f.ert_side_head.ert_side_credits.caption = thousands(shown)
  f.ert_side_head.ert_side_income.caption = {"ert.income", pay}
  f.ert_side_head.ert_side_income.tooltip = {"ert.income-tooltip", n, pay}
  f.ert_side_head.ert_side_credits.tooltip = {"ert.income-tooltip", n, pay}
  local units = production.headcount(force)
  f.ert_side_units.caption = {units >= rules.cap() and "ert.units-capped" or "ert.units", units, rules.cap()}
  local supply, draw, low = base.power(force)
  f.ert_side_power.caption = low and {"ert.power-low", supply, draw} or {"ert.power", supply, draw}
  f.ert_side_power.tooltip = {"ert.power-tooltip", supply, draw}
  local ew, ekind
  if sidebar.enemy_strike then ew, ekind = sidebar.enemy_strike(force) end
  local es = f.ert_side_enemy_strike
  if es then
    es.visible = ew ~= nil
    -- (Its tooltip the enemy's own weapon: a Grubstake player's enemy fires the missile.)
    if ekind then es.tooltip = {ekind == "nuke" and "ert.enemy-strike-tooltip-nuke" or "ert.enemy-strike-tooltip"} end
    if ew then es.caption = ew == 0 and {"ert.enemy-strike-ready"} or {"ert.enemy-strike", math.floor(ew / 60), string.format("%02d", ew % 60)} end
  end
  -- The favours' button: its points, blinking (favours_ui.lua).
  if sidebar.favours_button and f.ert_side_powers and f.ert_side_powers.ert_side_favours then
    sidebar.favours_button(f.ert_side_powers.ert_side_favours, force)
  end
  -- The strike's clock on its button: Strike, Strike 0:42, hidden with no uplink.
  local pw = f.ert_side_powers
  for _, k in ipairs({"strike"}) do
    local btn = pw and pw["ert_side_" .. k]
    if btn then
      local w = sidebar[k .. "_wait"] and sidebar[k .. "_wait"](force)
      btn.enabled = w == 0
      btn.visible = not (k == "strike" and w == nil)
      btn.caption = (w == nil or w == 0) and {words.key(force, k)} or {words.key(force, k .. "-wait"), math.floor(w / 60), string.format("%02d", w % 60)}
    end
  end
  -- The strip (the UI consult's 2.3): its height the supply, its fill from the foot the draw; green to 70%, amber to
  -- full, red and blinking past it.
  local h = math.max(48, storage.side.block_h and storage.side.block_h[p.index] or 200)
  local use = supply > 0 and draw / supply or (draw > 0 and 1 or 0)
  local strip = f.ert_side_body.ert_side_scroll.ert_side_inner.ert_side_strip
  local fh = math.floor(h * math.min(1, use))
  strip.ert_strip_top.style.height = h - fh
  strip.ert_strip_fill.style.height = fh
  strip.ert_strip_fill.visible = fh > 0
  strip.ert_strip_fill.sprite = low and "ert-power-red" or (use > 0.7 and "ert-power-amber" or "ert-power-green")
  if low and game.tick % 60 < 30 then strip.ert_strip_fill.sprite = "ert-power-dark" end
  storage.side.strip = storage.side.strip or {}
  storage.side.strip[p.index] = {h = h, fill = fh}
  local prod = production.of(force)
  local held = false
  for _, tab in ipairs(shared.TABS) do
    local grid = sidebar.grid(f, tab)
    if grid then
      local t = prod[tab]
      local counts = {}
      for _, q in ipairs(t.queue) do counts[q] = (counts[q] or 0) + 1 end
      local capped = not shared.STRUCTURE_TABS[tab] and not shared.ITEM_TABS[tab] and production.headcount(force) >= rules.cap()
      local busy = shared.STRUCTURE_TABS[tab] and (t.ready or t.queue[1])
      for _, cell in pairs(grid.children) do
        local name = cell.ert_build_button.tags.ert_build
        local b = cell.ert_build_button
        local m = sidebar.cameo_state(force, tab, name, t, counts, capped, busy, bal)
        if m.state == "hold" then held = true end
        b.toggled = m.state == "ready"
        b.number = m.count
        local wipe = b.ert_cameo_wipe
        wipe.visible = m.state == "building" or m.state == "hold"
        if wipe.visible then wipe.sprite = "ert-wipe-" .. math.min(15, math.floor(m.share * 16)) end
        local word = b.ert_cameo_word
        word.caption = m.word or ""
        word.style.font_color = m.colour or {1, 1, 1}
        b.style.draw_grayscale_picture = m.state == "waiting" or m.state == "capped"
        cell.ert_cameo_price.style.font_color = m.short and {1, 0.7, 0.2} or {1, 1, 1}
        b.tooltip = m.state == "ready" and {"", tooltip(name), "\n", {"ert.ready"}} or
          (m.state == "hold" and {"", tooltip(name), "\n", {"ert.stalled"}} or tooltip(name))
      end
    end
  end
  -- (Amber while a queue waits on credits: C&C's ON HOLD read at the figure too.)
  f.ert_side_head.ert_side_credits.style.font_color = held and {1, 0.72, 0.2} or {1, 1, 1}
end

-- A cameo's model (the UI consult's states): state "idle", "building" (its share, the wipe), "hold" (building, the
-- credits short: C&C's ON HOLD), "ready" (a structure built, to place), "waiting" (its tab builds another, one at a
-- time), "capped" (units at the cap); its word and colour, its queue count, whether its price is short.
function sidebar.cameo_state(force, tab, name, t, counts, capped, busy, bal)
  local price = shared.PRICE[shared.BUILD[name].price].cost
  local m = {short = bal < price, count = nil}
  local n = counts[name] or 0
  if not shared.STRUCTURE_TABS[tab] and n > 1 then m.count = n end
  if t.ready == name then m.state, m.word, m.colour = "ready", {"ert.cameo-ready"}, {0.4, 1, 0.4}
  elseif (function()
    -- (In a line now, any: lines train at once, one a producer; its furthest along shown, and how many at once.)
    local best, at = nil, 0
    for _, l in ipairs(production.lines(force, tab)) do
      if l.name == name then at = at + 1; if not best or l.share > best then best = l.share end end
    end
    m.share, m.lines = best, at
    return best ~= nil
  end)() then
    if t.stalled or t.held then m.state, m.word, m.colour = "hold", {"ert.cameo-hold"}, {1, 0.75, 0.2}
    else m.state, m.word = "building", math.floor(m.share * 100) .. "%" end
  elseif busy then m.state = "waiting"
  elseif capped then m.state, m.word, m.colour = "capped", {"ert.cameo-cap"}, {1, 0.35, 0.3}
  else m.state = "idle" end
  if n > 0 and m.state == "idle" then m.state = "queued" end
  return m
end

-- Whether the force's radar screen is on: a radar of its own standing, and its power not short.
function sidebar.radar_on(force)
  local has = false
  for name in pairs(shared.MINIMAP.radars) do if base.count(force, name) > 0 then has = true end end
  local _, _, low = base.power(force)
  return has and not low
end

-- The minimap at the sidebar's head while the radar is on; EVA says when it comes and goes.
-- The radar (the UI consult's item 7): a frame of its own over the sidebar while the radar is on. The engine's minimap
-- (it draws the chart, and the fog's eye charts the whole map), under a grid of RADAR_CELLS cells blacked where the
-- player has never seen (fog.darkness at its shroud), a held site's cell in its holder's colour (held_cells), and a box where the camera looks; a click on it takes the view
-- there. Overlays ignore clicks. (Cells of 8 px, as many as fill the slot: 32 cells of whole pixels left the map's
-- right and foot uncovered.)
local RADAR_CELL = 8
local RADAR_CELLS = math.floor((WIDTH - 12) / RADAR_CELL)
local function radar_geometry()
  local size = RADAR_CELLS * RADAR_CELL
  local half = (storage.mission and storage.mission.half) or shared.MINIMAP.half
  return size, half, size / (2 * half)
end
sidebar.radar_geometry = radar_geometry
sidebar.radar_cells = RADAR_CELLS

-- The slot, always there (the UI consult's 2.3: a section never moves once drawn): the radar's frame, the map in it
-- with a radar standing and powered, a NO SIGNAL plate without.
local function radar_frame(p)
  local r = p.gui.screen.ert_radar
  if r then return r end
  -- (The engine writes the player's name and circle on its chart; show_on_map takes them off, the probe radarprobe.)
  p.show_on_map = false
  r = p.gui.screen.add{type = "frame", name = "ert_radar", direction = "vertical"}
  r.style.padding = 6
  r.style.width, r.style.height = WIDTH, WIDTH
  return r
end

local function build_plate(r, force)
  r.clear()
  local size = radar_geometry()
  -- (Its hint's key kept on it: a plate drawn for the Engineer stayed through a restart as Grubstake, the menu shots.)
  local hint = words.key(force or "player", "radar-none-hint")
  local plate = r.add{type = "frame", name = "ert_radar_plate", style = "inside_deep_frame", direction = "vertical", tags = {hint = hint}}
  plate.style.width, plate.style.height = size, size
  local mid = plate.add{type = "flow", direction = "vertical"}
  mid.style.horizontally_stretchable, mid.style.vertically_stretchable = true, true
  mid.style.horizontal_align, mid.style.vertical_align = "center", "center"
  local l = mid.add{type = "label", name = "ert_radar_none", caption = {"ert.radar-none"}, style = "ert_alert"}
  l.style.font_color = {0.55, 0.55, 0.55}
  local h = mid.add{type = "label", name = "ert_radar_hint", caption = {hint}}
  h.style.font_color = {0.45, 0.45, 0.45}
end

local function build_radar(p, force)
  local size, half, ppt = radar_geometry()
  local r = radar_frame(p)
  r.clear()
  local box = r.add{type = "flow", name = "ert_radar_box", direction = "vertical"}
  box.style.vertical_spacing = 0
  -- (Its height pinned: a flow adds its children's heights, the overlays' negative margins taken off them.)
  box.style.width, box.style.height = size, size
  local m = box.add{type = "minimap", name = "ert_side_map", surface_index = game.surfaces.nauvis.index,
    position = {0, 0}, zoom = ppt, force = force}
  m.style.width, m.style.height = size, size
  local cell = RADAR_CELL
  local grid = box.add{type = "table", name = "ert_radar_shroud", column_count = RADAR_CELLS}
  grid.style.horizontal_spacing, grid.style.vertical_spacing, grid.style.top_margin = 0, 0, -size
  grid.ignored_by_interaction = true
  for i = 1, RADAR_CELLS * RADAR_CELLS do
    local c = grid.add{type = "sprite", name = "ert_radar_c" .. i, sprite = "ert-radar-shroud"}
    c.style.size, c.style.stretch_image_to_widget_size = cell, true
  end
  local view = box.add{type = "sprite", name = "ert_radar_view", sprite = "ert-radar-view"}
  view.style.stretch_image_to_widget_size = true
  view.ignored_by_interaction = true
  return r
end

-- The capturable sites held, by radar cell: the holder's mark, as the player's side last saw it (its own always known,
-- and a loss of its own: it is told). storage.side.held_seen[force][n] = the holder, or false.
local function held_cells(force, half, step)
  local out, ds = {}, storage.derricks and storage.derricks.list
  if not ds then return out end
  storage.side.held_seen = storage.side.held_seen or {}
  local seen = storage.side.held_seen[force] or {}
  storage.side.held_seen[force] = seen
  for n, d in ipairs(ds) do
    if d.owner == force or seen[n] == force or sight.visible(force, d.pos.x, d.pos.y) then seen[n] = d.owner or false end
    local faction = seen[n] and production.faction(seen[n])
    if faction then
      local cx, cy = math.floor((d.pos.x + half) / step), math.floor((d.pos.y + half) / step)
      if cx >= 0 and cy >= 0 and cx < RADAR_CELLS and cy < RADAR_CELLS then out[cy * RADAR_CELLS + cx + 1] = "ert-radar-held-" .. faction end
    end
  end
  return out
end
sidebar.held_cells = held_cells

local function update_radar(p, r)
  local size, half, ppt = radar_geometry()
  local box = r.ert_radar_box
  -- The shroud, each 2 s (its cells change only as the player sees more).
  if game.tick % 120 < REFRESH then
    local grid = box.ert_radar_shroud
    local step = 2 * half / RADAR_CELLS
    local held = held_cells(p.force.name, half, step)
    local i = 0
    for cy = 0, RADAR_CELLS - 1 do
      for cx = 0, RADAR_CELLS - 1 do
        i = i + 1
        local d = fog.darkness(-half + (cx + 0.5) * step, -half + (cy + 0.5) * step)
        local dark = d == nil or d >= 0.99
        -- (A clear picture, not hidden: a hidden cell takes no room in its table, and the rest slid up over the map.)
        local c = grid["ert_radar_c" .. i]
        local want = dark and "ert-radar-shroud" or held[i] or "ert-radar-clear"
        if c.sprite ~= want then c.sprite = want end
      end
    end
  end
  -- The camera's box: where it looks, as big as the screen shows at its zoom.
  local pos, zoom, res = p.position, p.zoom, p.display_resolution
  local w = math.min(size, res.width / (32 * zoom) * ppt)
  local h = math.min(size, res.height / (32 * zoom) * ppt)
  local x = math.max(0, math.min(size - w, (pos.x + half) * ppt - w / 2))
  local y = math.max(0, math.min(size - h, (pos.y + half) * ppt - h / 2))
  local v = box.ert_radar_view
  v.style.width, v.style.height = math.max(4, math.floor(w)), math.max(4, math.floor(h))
  v.style.left_margin, v.style.top_margin = math.floor(x), math.floor(y - size)
end

-- A click on the radar: the view to the map's point under it.
function sidebar.radar_click(e)
  local p = game.get_player(e.player_index)
  local r = p and p.gui.screen.ert_radar
  if not (r and e.element and e.element.valid and e.element.name == "ert_side_map") then return false end
  local at = sidebar.radar_point(p, e.cursor_display_location)
  -- A right-click: the selection sent there, as a right-click on the ground sends it (C&C's; SHIFT, an attack-move).
  if e.button == defines.mouse_button_type.right then
    if sidebar.radar_order then sidebar.radar_order(e.player_index, at, e.shift) end
    return true
  end
  -- (The player's zoom kept: view.look puts the default back.)
  local z = p.zoom
  view.look(p, at)
  p.zoom = z
  return true
end

-- The map's point under a point of the screen on the radar.
function sidebar.radar_point(p, c)
  local r = p.gui.screen.ert_radar
  local _, half, ppt = radar_geometry()
  local scale = p.display_scale
  local mx, my = (c.x - r.location.x) / scale - 6, (c.y - r.location.y) / scale - 6
  return {x = mx / ppt - half, y = my / ppt - half}
end

local function radar_screen(p, f, force)
  local on = sidebar.radar_on(force)
  storage.side.radar = storage.side.radar or {}
  local was = storage.side.radar[p.index]
  local r = radar_frame(p)
  if on and not r.ert_radar_box then build_radar(p, force)
  elseif not on and (not r.ert_radar_plate or r.ert_radar_plate.tags.hint ~= words.key(force or "player", "radar-none-hint")) then
    build_plate(r, force)
  end
  if on then update_radar(p, r) end
  if was ~= nil and was ~= on and sidebar.on_radar then sidebar.on_radar(force, on) end
  storage.side.radar[p.index] = on
  return r
end

-- Set by control.lua: EVA's radar online and offline.
sidebar.on_radar = nil

function sidebar.refresh(p)
  -- (Not under the mission screen, nor any full screen of the menus: it showed through it, the UI consult saw in
  -- 01-missions; scripts/screens.lua.)
  if screens.covered(p) then
    if p.gui.screen.ert_side then p.gui.screen.ert_side.visible = false end
    if p.gui.screen.ert_radar then p.gui.screen.ert_radar.visible = false end
    return
  end
  if p.gui.screen.ert_side then p.gui.screen.ert_side.visible = true end
  if p.gui.screen.ert_radar then p.gui.screen.ert_radar.visible = true end
  local force = p.force.name
  local sig = signature(force)
  local f = p.gui.screen.ert_side
  if not f or storage.side.sig[p.index] ~= sig then
    -- (More offered than before: "New construction options", C&C's.)
    local was = storage.side.sig[p.index]
    if was and sidebar.on_new_options then
      local _, a = sig:gsub("ert%-", ""); local _, b = was:gsub("ert%-", "")
      if a > b then sidebar.on_new_options(force) end
    end
    storage.side.sig[p.index] = sig
    f = build(p, force)
  end
  local r = radar_screen(p, f, force)
  update(p, f, force)
  -- The console: the radar's slot at the top right, the sidebar under it to the screen's foot.
  local res, scale = p.display_resolution, p.display_scale
  local x, y = math.floor(res.width - WIDTH * scale), 0
  r.location = {x = x, y = y}
  y = y + math.floor(WIDTH * scale)
  f.location = {x = x, y = y}
  local h = math.floor((res.height - y) / scale)
  if f.style.minimal_height ~= h then f.style.height = h end
  -- (The favours' bar down the sidebar's left edge.)
  if sidebar.favours_bar then sidebar.favours_bar(p, x, y) end
end

function sidebar.tick(tick)
  if tick % REFRESH ~= 5 then return end
  for _, p in pairs(game.connected_players) do sidebar.refresh(p) end
end

-- While a ghost is held, where it may go: each anchor building's box grown by its reach (a defence's further), drawn
-- for the player.
local function hide_reach(p)
  storage.side.reach = storage.side.reach or {}
  for _, obj in ipairs(storage.side.reach[p.index] or {}) do if obj.valid then obj.destroy() end end
  storage.side.reach[p.index] = nil
end
local function show_reach(p, name)
  hide_reach(p)
  local out, more = {}, base.reach_bonus(name)
  for _, b in ipairs(base.list(p.force.name)) do
    if b.e.valid and not shared.NOT_ANCHORS[b.name] then
      local box = b.e.bounding_box
      local r = (shared.ANCHOR_REACH[b.name] or shared.BUILD_REACH) + more
      out[#out + 1] = rendering.draw_rectangle{color = {0.3, 0.9, 0.4, 0.35}, width = 2, filled = false,
        left_top = {box.left_top.x - r, box.left_top.y - r}, right_bottom = {box.right_bottom.x + r, box.right_bottom.y + r},
        surface = b.e.surface, players = {p}, draw_on_ground = true}
    end
  end
  storage.side.reach[p.index] = out
end
sidebar.reach_shown = function(pi) return #((storage.side.reach or {})[pi] or {}) end

-- Placing: the ghost of the tab's ready structure in the cursor.
-- (A wall or fence: the wall tool instead, its line dragged and previewed, scripts/walls.lua.)
local function start_placing(p, tab, name)
  if p.cursor_stack then p.cursor_stack.clear() end
  if shared.WALL_LINE[name] then
    p.cursor_ghost = nil
    if p.cursor_stack then p.cursor_stack.set_stack{name = walls.TOOL} end
  else
    p.cursor_ghost = name
  end
  storage.side.placing[p.index] = tab
  show_reach(p, name)
end

sidebar.start_placing = start_placing

local function holds_wall_tool(p)
  local cs = p.cursor_stack
  return cs and cs.valid_for_read and cs.name == walls.TOOL
end

local function stop_placing(p)
  hide_reach(p)
  walls.clear(p.index)
  storage.side.placing[p.index] = nil
  p.cursor_ghost = nil
  if holds_wall_tool(p) then p.cursor_stack.clear() end
  view.give_tool(p)
end

sidebar.stop_placing = stop_placing

-- Placing called off (a right-click): the structure stays ready on its tab; a wall line's bought wall is spent if any
-- segment went down. Whether there was any placing.
function sidebar.cancel_placing(pi)
  local p = game.get_player(pi)
  local tab = p and storage.side.placing[pi]
  if not tab then return false end
  production.end_line(p.force.name, tab)
  stop_placing(p)
  return true
end

-- Set by control.lua: the sell and repair of the player's selected building.
sidebar.tools = nil
-- Set by control.lua: the command bar's orders.
sidebar.orders = nil

function sidebar.on_click(e)
  local el = e.element
  if el and el.valid and (el.name == "ert_side_sell" or el.name == "ert_side_repair") and sidebar.tools then
    sidebar.tools(e.player_index, el.name == "ert_side_sell" and "sell" or "repair")
    return true
  end
  if el and el.valid and el.name == "ert_side_strike" and sidebar.strike_mode then
    sidebar.strike_mode(e.player_index)
    return
  end
  if sidebar.favours_click and sidebar.favours_click(e) then return true end
  if el and el.valid and el.tags and el.tags.ert_order and sidebar.orders then
    sidebar.orders(e.player_index, el.tags.ert_order)
    return true
  end
  if not (el and el.valid and el.tags and el.tags.ert_build) then return false end
  local p = game.get_player(e.player_index)
  local name, tab = el.tags.ert_build, el.tags.ert_tab
  local force = p.force.name
  local t = production.of(force)[tab]
  if e.button == defines.mouse_button_type.right then
    -- C&C's two steps (the UI consult's 2.3): the first right-click on what builds puts it on hold, the second cancels it
    -- and refunds what it paid; on anything else (a ready structure, a unit queued behind) it cancels at once.
    if t.queue[1] == name and not t.held then
      t.held = true
    else
      t.held = nil
      production.cancel(force, tab, name)
    end
    if storage.side.placing[p.index] == tab and not production.of(force)[tab].ready then stop_placing(p) end
  elseif t.ready == name then
    start_placing(p, tab, name)
  elseif t.held and t.queue[1] == name then
    -- (A left-click on what is on hold takes it off hold, not another of it.)
    t.held = nil
  else
    local ok, why = production.buy(force, name)
    if not ok then p.create_local_flying_text{text = {"ert.buy-" .. why}, create_at_cursor = true} end
    if ok then
      storage.side.last = storage.side.last or {}
      storage.side.last[p.index] = storage.side.last[p.index] or {}
      storage.side.last[p.index][tab] = name
    end
  end
  sidebar.refresh(p)
  return true
end

-- A ghost the player clicked down: the ready structure put there, or refused.
-- A section's key (Z structures, C defences, V infantry, B vehicles; the UI consult's 2.3): a building section's ready
-- structure taken in hand; a unit section's last unit bought there, bought again. Returns what it did, or nil.
sidebar.KEYS = {structures = "Z", defenses = "C", infantry = "V", vehicles = "B"}
function sidebar.key(pi, tab)
  local p = game.get_player(pi)
  if not p then return nil end
  local force = p.force.name
  local t = production.of(force)[tab]
  if not t then return nil end
  if shared.STRUCTURE_TABS[tab] then
    if t.ready then start_placing(p, tab, t.ready); return "placing" end
    return nil
  end
  local last = storage.side.last and storage.side.last[pi] and storage.side.last[pi][tab]
  if last then
    local ok, why = production.buy(force, last)
    if not ok then p.create_local_flying_text{text = {"ert.buy-" .. why}, create_at_cursor = true} end
    sidebar.refresh(p)
    return ok and "bought" or nil
  end
end

function sidebar.on_built(e)
  local g = e.entity
  if not (g and g.valid) then return end
  local p = game.get_player(e.player_index)
  if g.type ~= "entity-ghost" or not p then g.destroy(); return end
  local name, pos = g.ghost_name, g.position
  g.destroy()
  local tab = storage.side.placing[p.index]
  local t = tab and production.of(p.force.name)[tab]
  if not (t and t.ready == name) then return end
  -- (A wall line: the cursor kept, segment after segment; a dragged segment that lands on the last is no fault.)
  if shared.WALL_LINE[name] then
    local ok, why, cost = production.place_line(p.force.name, tab, pos)
    if ok then
      if cost and cost > 0 then p.create_local_flying_text{text = "-" .. math.floor(cost), position = pos, color = {1, 0.85, 0.3}} end
      sidebar.refresh(p)
    elseif why ~= "blocked" then
      p.create_local_flying_text{text = {"ert.place-" .. why}, position = pos}
      p.play_sound{path = "utility/cannot_build"}
    end
    return
  end
  local ok, why = production.place(p.force.name, tab, pos)
  if ok then
    stop_placing(p)
    sidebar.refresh(p)
  else
    p.create_local_flying_text{text = {"ert.place-" .. why}, position = pos}
    p.play_sound{path = "utility/cannot_build"}
  end
end

-- The cursor emptied by the player (Q) while placing: the structure stays ready on the sidebar.
function sidebar.on_cursor_changed(e)
  local p = game.get_player(e.player_index)
  if p and storage.side.placing[p.index] and not p.cursor_ghost and not holds_wall_tool(p) then
    walls.clear(p.index)
    -- (A wall line's end: its bought wall spent if any segment went down.)
    production.end_line(p.force.name, storage.side.placing[p.index])
    storage.side.placing[p.index] = nil; hide_reach(p)
  end
end

return sidebar
