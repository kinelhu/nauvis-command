-- The favours on screen (favours.lua; the author, 2026-12-03):
--   the green Favours button on the sidebar's powers row (sidebar.lua) opens the tree: the side's rank, its points, the
--   kills toward the next rank, and three tiers of cards, each a favour with its icon, what it does and whether it can
--   be bought;
--   the favours bar: a column of the active favours owned, each its icon, down the left edge of the sidebar, with its
--   clock as the button's number while it charges. A click arms it: the player holds its stand-in's ghost, whose
--   picture under the cursor is what it reaches (a circle; a line favour's strip, turned with R); the click on the map
--   places it, and the favour is called there. (The engine says nothing of the cursor between clicks: its own building
--   preview is the only thing that follows it.)
--   storage.aim[player index] = {key, n (a strip's eighths of a turn)}
local shared = require("shared")
local favours = require("scripts.favours")
local rules = require("scripts.rules")

local ui = {}
local F = shared.FAVOURS

-- What a favour does, its numbers from shared.FAVOURS (never typed twice).
function ui.what(key)
  local P = F[key]
  local k = "ert.favour-" .. key .. "-what"
  if key == "flyover" then return {k, P.radius, P.last, P.every}
  elseif key == "supply" then return {k, P.crates, P.worth, P.every}
  elseif key == "repair" then return {k, P.radius, math.floor(P.share * 100), P.over, P.every}
  elseif key == "airlift" then return {k, P.units[1][2], P.units[2][2], P.every}
  elseif key == "march" then return {k, P.radius, math.floor((P.speed - 1) * 100 + 0.5), P.last, P.every}
  elseif key == "barrage" then return {k, P.ring, P.shells, P.damage, P.every}
  elseif key == "battlefield" then return {k, P.radius, P.every}
  elseif key == "technical" then return {k, P.every}
  elseif key == "ambush" then return {k, P.units[1][2], P.units[2][2], P.every}
  elseif key == "moonshine" then
    return {k, P.radius, math.floor((P.dealt - 1) * 100 + 0.5), math.floor((1 - P.taken) * 100 + 0.5), P.last, P.after, P.every}
  elseif key == "napalm" then return {k, P.drums, P.length, P.every}
  elseif key == "toxin" then return {k, P.radius, P.last, P.every, P.delay}
  elseif key == "cavein" then return {k, P.ring, P.stuck, P.every}
  elseif key == "emp" then return {k, P.ring, P.radius, P.last, P.every}
  elseif key == "smoke" then return {k, P.radius, P.last, P.every, P.delay}
  elseif key == "mines" then return {k, P.count, P.damage, P.every}
  elseif key == "gunrun" then return {k, P.length, P.ap, P.he, P.delay, P.every}
  elseif key == "sabotage" then return {k, P.last, P.every}
  elseif key == "drones" then return {k, P.count, P.every}
  else return {k} end
end

-- A count with its thousands (1,249).
local function thousands(n)
  local s = tostring(math.floor(n))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

local function tip(key) return {"", "[font=default-bold]", {"ert.favour-" .. key}, "[/font]\n", ui.what(key)} end

-- The tree (Generals' powers screen): opened and closed by the Favours button.
local STATE_COLOUR = {owned = {0.45, 0.9, 0.45}, buy = {1, 0.85, 0.35}, rank = {0.6, 0.6, 0.6}, points = {0.6, 0.6, 0.6},
  soon = {0.5, 0.5, 0.5}}
local function fill(p, f)
  f.clear()
  local force = p.force.name
  local st = favours.of(force)
  local head = f.add{type = "flow", name = "ert_fav_head", direction = "horizontal"}
  head.style.vertical_align = "center"
  head.style.horizontal_spacing = 16
  local r = head.add{type = "label", name = "ert_fav_rank", caption = {"ert.favours-rank", st.rank, #F.ranks}}
  r.style.font = "default-large-bold"
  local pts = head.add{type = "label", name = "ert_fav_points", caption = {"ert.favours-points", st.points}}
  pts.style.font = "default-bold"
  pts.style.font_color = st.points > 0 and {1, 0.85, 0.35} or {0.7, 0.7, 0.7}
  local nxt = F.ranks[st.rank + 1]
  local prog = f.add{type = "flow", name = "ert_fav_prog", direction = "vertical"}
  if nxt then
    local was = F.ranks[st.rank]
    local bar = prog.add{type = "progressbar", name = "ert_fav_bar", value = math.min(1, (st.killed - was) / (nxt - was))}
    bar.style.horizontally_stretchable = true
    prog.add{type = "label", caption = {"ert.favours-next", thousands(st.killed), thousands(nxt), st.rank + 1}}
  else
    prog.add{type = "label", caption = {"ert.favours-top", thousands(st.killed)}}
  end
  local tiers = f.add{type = "flow", name = "ert_fav_tiers", direction = "horizontal"}
  tiers.style.horizontal_spacing = 8
  for t, keys in ipairs(favours.tree(force)) do
    local col = tiers.add{type = "frame", name = "ert_fav_tier" .. t, style = "inside_shallow_frame_with_padding", direction = "vertical"}
    col.style.vertically_stretchable = true
    col.style.width = 300
    local h = col.add{type = "label", caption = {"ert.favours-tier", t, F.tier_rank[t]}}
    h.style.font = "default-bold"
    h.style.font_color = st.rank >= F.tier_rank[t] and {1, 1, 1} or {0.55, 0.55, 0.55}
    for _, key in ipairs(keys) do
      local state = favours.state(force, key)
      local card = col.add{type = "flow", name = "ert_fav_card_" .. key, direction = "horizontal"}
      card.style.top_margin = 6
      card.style.horizontal_spacing = 8
      local icon = card.add{type = "sprite-button", name = "ert_fav_icon_" .. key, sprite = "ert-favour-" .. key, tooltip = tip(key),
        style = state == "owned" and "slot_sized_button_green" or (state == "buy" and "slot_sized_button" or "slot_sized_button"),
        tags = {ert_fav_buy = key}}
      icon.enabled = state == "buy" or state == "owned"
      local txt = card.add{type = "flow", direction = "vertical"}
      txt.style.vertical_spacing = 0
      local name = txt.add{type = "label", caption = {"ert.favour-" .. key}}
      name.style.font = "default-bold"
      local what = txt.add{type = "label", caption = ui.what(key)}
      what.style.single_line = false
      what.style.maximal_width = 236
      what.style.font = "default-small"
      -- (Buyable: its button says so, no line above it.)
      if state ~= "buy" then
        local sl = txt.add{type = "label", name = "ert_fav_state_" .. key, caption = state == "rank" and {"ert.favours-state-rank", F.tier_rank[t]} or {"ert.favours-state-" .. state}}
        sl.style.font = "default-small-bold"
        sl.style.font_color = STATE_COLOUR[state] or {0.6, 0.6, 0.6}
      else
        local b = txt.add{type = "button", name = "ert_fav_buy_" .. key, caption = {"ert.favours-state-buy"}, style = "confirm_button",
          tags = {ert_fav_buy = key}}
        b.style.height, b.style.minimal_width, b.style.font = 26, 120, "default-bold"
      end
    end
  end
  local foot = f.add{type = "flow", name = "ert_fav_foot", direction = "horizontal"}
  local gap = foot.add{type = "empty-widget"}
  gap.style.horizontally_stretchable = true
  foot.add{type = "button", name = "ert_fav_close", caption = {"ert.keys-close"}}
end

function ui.toggle(pi)
  local p = game.get_player(pi)
  if not p then return end
  local f = p.gui.screen.ert_favours
  if f then f.destroy(); return end
  f = p.gui.screen.add{type = "frame", name = "ert_favours", caption = {"ert.favours-title"}, direction = "vertical"}
  fill(p, f)
  f.force_auto_center()
end
-- (Its cards again after a buy or a rank: the frame kept where it stands.)
local function redraw(p)
  local f = p.gui.screen.ert_favours
  if f then fill(p, f) end
end
ui.redraw = redraw

-- The bar: a column at the sidebar's left edge, its top at the sidebar's.
local BAR_W = 52
function ui.refresh(p, side_x, side_y)
  local force = p.force.name
  local st = favours.of(force)
  local keys = {}
  for _, tier in ipairs(favours.tree(force)) do
    for _, k in ipairs(tier) do if st.owned[k] and F.active[k] then keys[#keys + 1] = k end end
  end
  local bar = p.gui.screen.ert_favours_bar
  if #keys == 0 then if bar then bar.destroy() end; return end
  local sig = table.concat(keys, ",")
  if not bar or bar.tags.sig ~= sig then
    if bar then bar.destroy() end
    bar = p.gui.screen.add{type = "frame", name = "ert_favours_bar", direction = "vertical", tags = {sig = sig}}
    bar.style.padding = 4
    bar.style.width = BAR_W
    for _, k in ipairs(keys) do
      bar.add{type = "sprite-button", name = "ert_fav_use_" .. k, sprite = "ert-favour-" .. k, style = "slot_sized_button",
        tags = {ert_fav_use = k}, tooltip = tip(k)}
    end
  end
  local scale = p.display_scale
  bar.location = {x = math.floor(side_x - BAR_W * scale), y = side_y}
  local armed = ui.armed(p.index)
  for _, k in ipairs(keys) do
    local b = bar["ert_fav_use_" .. k]
    local w = favours.wait(force, k) or 0
    -- (Ready: lit; charging: its seconds left as the button's number; armed: pressed.)
    local style = w == 0 and "slot_sized_button_green" or "slot_sized_button"
    -- (Just ready: blinking its first 3 s.)
    local ra = st.ready_at and st.ready_at[k]
    if w == 0 and ra and game.tick - ra < 180 and game.tick % 30 < 15 then style = "slot_sized_button" end
    if b.style.name ~= style then b.style = style end
    b.number = w > 0 and w or nil
    b.toggled = armed == k
  end
end

-- The sidebar's button: "Favours", or "Favours (n)" blinking while a point waits; its tooltip the rank's progress.
function ui.button(btn, force)
  -- (No favours in this game, the skirmish's setup: no button.)
  btn.visible = rules.on("favours")
  local st = favours.of(force)
  if st.points > 0 then
    btn.caption = game.tick % 60 < 20 and {"", "[color=255,230,120]", {"ert.favours-button-points", st.points}, "[/color]"}
      or {"ert.favours-button-points", st.points}
  else
    btn.caption = {"ert.favours-button"}
  end
  local nxt = F.ranks[st.rank + 1]
  btn.tooltip = nxt and {"ert.favours-tooltip", st.rank, #F.ranks, math.floor(st.killed), nxt} or {"ert.favours-tooltip-last", st.rank, #F.ranks, math.floor(st.killed)}
end

-- The stand-in a favour is aimed with: its circle, or its strip at n eighths.
local function aim_name(key, n) return F.aim_line[key] and ("ert-aim-" .. key .. "-" .. (n or 0)) or ("ert-aim-" .. key) end
ui.give_tool = nil   -- set by control.lua: the command tool back in the cursor
local function aim_end(p)
  storage.aim = storage.aim or {}
  storage.aim[p.index] = nil
  if p.cursor_ghost then p.cursor_ghost = nil end
  if ui.give_tool then ui.give_tool(p) end
end
-- Armed: its stand-in's ghost in the cursor (a strip at the way it last pointed).
function ui.arm(pi, key)
  local p = game.get_player(pi)
  if not p then return end
  local w = favours.wait(p.force.name, key)
  if w and w > 0 then p.create_local_flying_text{text = {"ert.favour-refused-charging"}, create_at_cursor = true}; return end
  storage.aim = storage.aim or {}
  local was = storage.aim[pi]
  local n = was and was.key == key and was.n or 0
  if p.cursor_stack then p.cursor_stack.clear() end
  storage.aim[pi] = {key = key, n = n}
  p.cursor_ghost = aim_name(key, n)
  p.create_local_flying_text{text = {F.aim_line[key] and "ert.mode-favour-line" or "ert.mode-favour", {"ert.favour-" .. key}}, create_at_cursor = true}
end
function ui.armed(pi) return storage.aim and storage.aim[pi] and storage.aim[pi].key end
-- Disarmed (a right-click, its button again, Q or Esc clearing the cursor).
function ui.cancel(pi)
  local p = game.get_player(pi)
  if p then aim_end(p) end
end
-- R (and SHIFT + R): a strip turned an eighth.
function ui.rotate(pi, step)
  local a = storage.aim and storage.aim[pi]
  if not (a and F.aim_line[a.key]) then return end
  local p = game.get_player(pi)
  a.n = (a.n + step) % 8
  p.cursor_ghost = aim_name(a.key, a.n)
end
-- The cursor changed to anything but the armed favour's stand-in (Escape, a building's ghost): no longer armed.
function ui.on_cursor_changed(e)
  local a = storage.aim and storage.aim[e.player_index]
  if not a then return end
  local p = game.get_player(e.player_index)
  local g = p and p.cursor_ghost
  local name = g and g.name and (type(g.name) == "string" and g.name or g.name.name)
  if name ~= aim_name(a.key, a.n) then storage.aim[e.player_index] = nil end
end
-- Its ghost put down: taken up, and the favour called there (a strip's from its start the way it points).
function ui.place(pi, pos, key, n)
  local p = game.get_player(pi)
  local force = p.force.name
  local ok, why
  if F.aim_line[key] then
    local a = (n or 0) * math.pi / 4
    local ux, uy = math.sin(a), -math.cos(a)
    local half = key == "flyover" and 0 or F.aim_line[key] / 2
    local start = {x = pos.x - ux * half, y = pos.y - uy * half}
    ok, why = favours.use(force, key, start, {x = start.x + ux, y = start.y + uy})
  else
    ok, why = favours.use(force, key, pos)
  end
  if ok then
    aim_end(p)
  else
    p.create_local_flying_text{text = {"ert.favour-refused-" .. (why or "charging")}, position = pos}
    p.play_sound{path = "utility/cannot_build"}
  end
  return ok, why
end
-- The engine's on_built_entity: one of ours if its ghost is a stand-in.
function ui.on_built(e)
  local g = e.entity
  if not (g and g.valid and g.type == "entity-ghost" and g.ghost_name:find("^ert%-aim%-")) then return false end
  local pos = g.position
  g.destroy()
  local a = storage.aim and storage.aim[e.player_index]
  if a then ui.place(e.player_index, pos, a.key, a.n) end
  return true
end

-- Clicks: open or close the tree, buy, arm a favour. Returns true when it was one of ours.
function ui.on_click(e)
  local el = e.element
  if not (el and el.valid) then return false end
  local p = game.get_player(e.player_index)
  if el.name == "ert_side_favours" or el.name == "ert_fav_close" then ui.toggle(e.player_index); return true end
  local tags = el.tags
  if tags and tags.ert_fav_buy then
    if favours.buy(p.force.name, tags.ert_fav_buy) then
      p.play_sound{path = "utility/new_objective"}
      redraw(p)
    end
    return true
  end
  if tags and tags.ert_fav_use then
    -- (Its button again while it is armed: disarmed.)
    if ui.armed(e.player_index) == tags.ert_fav_use then ui.cancel(e.player_index) else ui.arm(e.player_index, tags.ert_fav_use) end
    return true
  end
  return false
end

return ui
