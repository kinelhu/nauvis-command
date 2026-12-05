-- The selection's cards (Landing Party's cards.lua, adapted: registry ids for unit numbers; its ranks and ammunition
-- left behind with veterancy):
--   on the map, a health bar over each selected unit's head, to its player only;
--   a panel at the bottom of the screen: a card a unit (its icon and health), or past CARD_MAX, a card a kind; a click
--     narrows the selection to it, SHIFT + click drops it, CONTROL + click a unit takes all of its kind, right-click
--     follows it in remote view;
--   one unit selected: its card beside them, the unit itself moving in it, its health and order.
-- Control groups: CONTROL + N keeps the selection as group N; N selects it again, twice quickly follows it.
-- cards.model is a function of storage alone: tests read it headless.
local shared = require("shared")
local insignia = require("scripts.insignia")
local registry = require("scripts.registry")
local garrison = require("scripts.garrison")
local derricks = require("scripts.derricks")
local command = require("scripts.command")
local production = require("scripts.production")
local words = require("scripts.words")
local trucks = require("scripts.trucks")

local cards = {}
-- A harvester's round on its card, by its state (scripts/trucks.lua).
local HARVEST_STATE = {to_ore = "ert.card-order-harvest-to-ore", filling = "ert.card-order-harvest-filling",
  to_refinery = "ert.card-order-harvest-to-refinery", queued = "ert.card-order-harvest-queued", unloading = "ert.card-order-harvest-unloading"}

local CARD_MAX = 24
local COLUMNS = 12
local REFRESH = 10           -- ticks between refreshes of the bars and the panel's numbers
local RECALL_FOLLOW = 30     -- ticks within which a second recall of a group follows it
local BOTTOM = 24            -- pixels kept free below the panel, at scale 1 (the quickbar is hidden)
cards.GROUPS = 9

function cards.init() storage.cards = storage.cards or {bars = {}, sig = {}, groups = {}, recalled = {}} end

local function share(u) return u.max_health > 0 and u.health / u.max_health or 0 end
function cards.hp_colour(s)
  if s > 0.5 then return {r = 0.2, g = 0.85, b = 0.2} end
  if s > 0.25 then return {r = 0.95, g = 0.8, b = 0.1} end
  return {r = 0.95, g = 0.2, b = 0.15}
end

-- What the panel shows: {n, grouped, cards = {{kind, name, count, ids, health, max_health, share, id}}, single}.
function cards.model(pi)
  local units = command.live(pi)
  local m = {n = #units, grouped = #units > CARD_MAX, cards = {}}
  if m.grouped then
    local by = {}
    -- (By the unit's kind, not its entity's name: a man standing is ert-trooper-stand, walking ert-trooper, one kind;
    -- by name his card's picture fell back to the old icon and the two forms made two groups, the author, 2026-12-04.)
    for _, u in ipairs(units) do
      local kind = shared.base_of(u.e.name)
      local k = by[kind]
      if not k then
        k = {kind = "group", name = kind, count = 0, ids = {}, health = 0, max_health = 0}
        by[kind] = k
        m.cards[#m.cards + 1] = k
      end
      k.count = k.count + 1
      k.ids[#k.ids + 1] = u.id
      k.health, k.max_health = k.health + u.e.health, k.max_health + u.e.max_health
    end
    for _, k in ipairs(m.cards) do k.share = k.max_health > 0 and k.health / k.max_health or 0 end
  else
    for _, u in ipairs(units) do
      m.cards[#m.cards + 1] = {kind = "unit", name = shared.base_of(u.e.name), count = 1, ids = {u.id}, id = u.id,
        health = u.e.health, max_health = u.e.max_health, share = share(u.e)}
    end
  end
  if #units == 1 then
    local rec = registry.rec(units[1].id)
    m.single = {id = units[1].id, unit = units[1].e, order = rec.spec and rec.spec.kind or "idle"}
    cards.describe(m.single, rec)
  end
  for _, c in ipairs(m.cards) do
    local r = c.id and registry.rec(c.id)
    c.rank = r and r.vet and r.vet.rank or 0
  end
  if #units > 0 then m.kind = "units"; return m end
  -- No unit: the building selected, or the enemy under the cursor (seen: a twin is never selectable).
  local bid = command.building(pi)
  -- (Not `bid and registry.get(bid)`: `and` keeps one value, and the record came back nil.)
  local be, brec
  if bid then be, brec = registry.get(bid) end
  if be then
    m.kind = "building"
    m.single = {id = bid, unit = be, building = true}
    cards.describe(m.single, brec)
    local spec = shared.BUILD[brec.base]
    local tab = spec and spec.opens
    if tab then
      local t = production.of(be.force.name)[tab]
      m.single.making = t.queue[1]
      m.single.share = t.queue[1] and production.share(be.force.name, tab) or 0
      m.single.queued = #t.queue
      local prim = storage.cmd.primary[be.force.name]
      m.single.primary = prim and prim[tab] == bid
    end
    m.single.draw = spec and spec.draw
    m.single.supply = spec and spec.supply
    return m
  end
  -- One's own garrison selected: the men inside by kind, each kind's icon letting one out, and a button for all.
  local he = command.held(pi)
  if he then
    m.kind = "garrison"
    m.single = {unit = he, town = true, mine = true, garrison = true, seats = garrison.seats(he), inside = #garrison.men(he)}
    m.men = garrison.by_kind(he)
    return m
  end
  local p = game.get_player(pi)
  local hov = p and p.connected and p.selected
  local hid = hov and hov.valid and registry.id(hov)
  local hrec = hid and registry.rec(hid)
  if hrec and not hrec.hidden and hov.force ~= p.force and hov.force.name ~= "neutral" then
    m.kind = "foe"
    m.single = {id = hid, unit = hov, foe = true}
    cards.describe(m.single, hrec)
  elseif hov and hov.valid and shared.CAPTURE_SITE[hov.name] then
    -- (A site under the cursor: what it is, who holds it as the player last saw, its pay, a capture's time. The author,
    -- 2026-11-30.)
    local d = derricks.of_id(registry.id(hov))
    if d then
      local kind = d.kind or "derrick"
      local c = shared.CAPTURABLE[kind]
      local seen = d.seen or "none"
      m.kind = "foe"
      m.single = {unit = hov, site = kind, holder = seen ~= "none" and seen ~= "dead" and seen or nil, mine = seen == p.force.name,
        pay = c.income, time = (seen ~= "none") and shared.CAPTURE.held_time or shared.CAPTURE.time}
    end
  elseif hov and hov.valid and shared.GARRISON.seats[hov.name] then
    -- (A town building under the cursor: what it is, its seats, who holds it. The engine's tooltip is off.)
    local g = garrison.of(hov)
    m.kind = "foe"
    m.single = {unit = hov, town = true, seats = shared.GARRISON.seats[hov.name], inside = g and #g.men or 0,
      mine = hov.force == p.force, held = hov.force.name ~= "neutral" and hov.force ~= p.force}
  end
  return m
end

-- What a single's panel says beyond health (the UI consult's 2.4): its rank, its kills toward the next, and its
-- weapon's best and worst armour (shared.STATS and shared.WARHEAD: computed, never typed).
function cards.describe(single, rec)
  local st = shared.STATS[rec.base]
  single.base = rec.base
  single.rank = rec.vet and rec.vet.rank or 0
  local own = 0
  local b = shared.BUILD[rec.base]
  if b and shared.PRICE[b.price] then own = shared.PRICE[b.price].cost end
  local nxt = shared.VETERANCY.ranks[single.rank + 1]
  single.value = rec.vet and rec.vet.value or 0
  single.next_at = nxt and own > 0 and nxt.at * own or nil
  if st and st.warhead and shared.WARHEAD[st.warhead] then
    local best, worst, bs, ws
    for armour, sh in pairs(shared.WARHEAD[st.warhead]) do
      if not bs or sh > bs or (sh == bs and armour < best) then best, bs = armour, sh end
      if not ws or sh < ws or (sh == ws and armour < worst) then worst, ws = armour, sh end
    end
    single.warhead, single.strong, single.weak = st.warhead, best, worst
  end
end

-- A card clicked: narrow the selection to it (its unit, or its kind's), or with drop, take it out.
function cards.pick(pi, key, drop)
  local keep = {}
  for _, u in ipairs(command.live(pi)) do
    local hit = (type(key) == "number" and u.id == key) or (type(key) == "string" and shared.base_of(u.e.name) == key)
    if hit ~= (drop or false) then keep[#keep + 1] = u.id end
  end
  command.set(pi, keep)
  return #keep
end

function cards.keep_group(pi, n)
  storage.cards.groups[pi] = storage.cards.groups[pi] or {}
  local g = {}
  local k = 0
  for _, u in ipairs(command.live(pi)) do g[u.id] = true; k = k + 1 end
  storage.cards.groups[pi][n] = g
  return k
end

function cards.recall_group(pi, n, tick)
  local g = storage.cards.groups[pi] and storage.cards.groups[pi][n]
  if not g then return 0 end
  local ids, units = {}, {}
  for id in pairs(g) do
    local e = registry.get(id)
    if e then ids[#ids + 1] = id; units[#units + 1] = e else g[id] = nil end
  end
  table.sort(ids)
  command.set(pi, ids)
  tick = tick or game.tick
  local last = storage.cards.recalled[pi]
  storage.cards.recalled[pi] = {n = n, tick = tick}
  local follow = last and last.n == n and tick - last.tick <= RECALL_FOLLOW and units[1] ~= nil
  if follow then cards.follow(pi, units) end
  return #ids, follow
end

-- Remote view on a unit (the group's nearest its middle).
function cards.follow(pi, units)
  local p = game.get_player(pi)
  if not (p and p.connected and units[1]) then return end
  local x, y = 0, 0
  for _, u in ipairs(units) do x, y = x + u.position.x, y + u.position.y end
  x, y = x / #units, y / #units
  local best, bd
  for _, u in ipairs(units) do
    local d = (u.position.x - x) ^ 2 + (u.position.y - y) ^ 2
    if not bd or d < bd then best, bd = u, d end
  end
  p.centered_on = best
end

-- The bars over the selected units' heads: two rectangles each, storage.cards.bars[player][id].
local BAR_W, BAR_H = 1.0, 0.13
local function bar_geometry(u)
  local sb = u.prototype.selection_box
  local top = sb.left_top.y - 0.25
  local w = math.max(BAR_W, (sb.right_bottom.x - sb.left_top.x) * 0.9)
  return w, top
end

function cards.bars_for(pi, units)
  local all = storage.cards.bars
  local mine = all[pi] or {}
  all[pi] = mine
  local p = game.get_player(pi)
  local seen = {}
  for _, u in ipairs(units) do
    local id, e = u.id, u.e
    seen[id] = true
    local b = mine[id]
    local w, top = bar_geometry(e)
    local s = share(e)
    if not (b and b.bg.valid and b.fg.valid and b.unit == e) then
      if b then if b.bg.valid then b.bg.destroy() end; if b.fg.valid then b.fg.destroy() end end
      local players = p and {pi} or nil
      b = {unit = e,
        bg = rendering.draw_rectangle{color = {0, 0, 0, 0.75}, filled = true, surface = e.surface, players = players,
          left_top = {entity = e, offset = {-w / 2 - 0.04, top - 0.04}}, right_bottom = {entity = e, offset = {w / 2 + 0.04, top + BAR_H + 0.04}}},
        fg = rendering.draw_rectangle{color = cards.hp_colour(s), filled = true, surface = e.surface, players = players,
          left_top = {entity = e, offset = {-w / 2, top}}, right_bottom = {entity = e, offset = {-w / 2 + w * s, top + BAR_H}}}}
      mine[id] = b
    elseif b.share ~= s then
      b.fg.right_bottom = {entity = e, offset = {-w / 2 + w * s, top + BAR_H}}
      b.fg.color = cards.hp_colour(s)
    end
    b.share = s
  end
  for id, b in pairs(mine) do
    if not seen[id] then
      if b.bg.valid then b.bg.destroy() end
      if b.fg.valid then b.fg.destroy() end
      mine[id] = nil
    end
  end
  return mine
end

-- The panel.
local function signature(m)
  local s = {m.kind or "-", m.grouped and "g" or "u", m.single and m.single.id or ""}
  for _, c in ipairs(m.cards) do s[#s + 1] = (c.id or c.name) .. ":" .. c.count end
  for _, k in ipairs(m.men or {}) do s[#s + 1] = k.base .. ":" .. k.count end
  if m.kind == "garrison" then s[#s + 1] = tostring(m.single.unit.unit_number) end
  return table.concat(s, ",")
end

local function tooltip(c)
  local name = prototypes.entity[c.name].localised_name
  if c.kind == "group" then
    return {"ert.card-group-tooltip", name, c.count, math.floor(c.health + 0.5), math.floor(c.max_health + 0.5)}
  end
  return {"ert.card-unit-tooltip", name, math.floor(c.health + 0.5), math.floor(c.max_health + 0.5)}
end

local U = shared.UI
local function card_picture(name, force) return shared.cameo(name, force) end

-- The panel (the UI consult's 2.4): a fixed frame at the bottom's middle; its portrait (the thing itself, moving), its
-- details (name and rank, health, weapon, kills, order or production), and for a selection of several its cards.
local function build(p, m)
  local old = p.gui.screen.ert_cards
  if old then old.destroy() end
  if not m.kind then return end
  local frame = p.gui.screen.add{type = "frame", name = "ert_cards", direction = "horizontal"}
  frame.style.padding = 6
  frame.style.width, frame.style.height = U.panel.width, U.panel.height
  local lead = m.single and m.single.unit or (m.cards[1] and registry.get(m.cards[1].ids[1]))
  if lead and lead.valid then
    local prev = frame.add{type = "entity-preview", name = "ert_cards_preview"}
    prev.style.size = U.portrait
    prev.entity = lead
  end
  local info = frame.add{type = "flow", name = "ert_cards_info", direction = "vertical"}
  -- (380: at 300 the weapon line ran out, "weak against ar...", the screenshots showed.)
  info.style.left_margin, info.style.width, info.style.vertical_spacing = 8, 380, 2
  local head = info.add{type = "flow", name = "ert_cards_head", direction = "horizontal"}
  head.style.vertical_align = "center"
  head.add{type = "label", name = "ert_cards_name", style = "heading_2_label"}
  head.add{type = "sprite", name = "ert_cards_rank", sprite = "ert-rank-1"}.visible = false
  -- (Its side's upgrades that change it, as icons beside its rank: insignia.lua's, the world's alt-mode marks.)
  local ins = head.add{type = "flow", name = "ert_cards_ins", direction = "horizontal"}
  ins.style.left_margin, ins.style.horizontal_spacing = 6, 2
  local hp = info.add{type = "progressbar", name = "ert_cards_hp", style = "ert_card_hp_bar", value = 1}
  hp.style.width = 290
  info.add{type = "label", name = "ert_cards_health"}
  info.add{type = "label", name = "ert_cards_weapon"}
  info.add{type = "label", name = "ert_cards_extra"}
  if m.kind == "units" and m.n > 1 then
    local grid = frame.add{type = "table", name = "ert_cards_grid", column_count = U.card_columns}
    grid.style.horizontal_spacing, grid.style.vertical_spacing, grid.style.left_margin = 2, 2, 8
    for i, c in ipairs(m.cards) do
      local f = grid.add{type = "flow", name = "ert_card_" .. i, direction = "vertical"}
      f.style.vertical_spacing = 0
      local b = f.add{type = "sprite-button", name = "ert_card_button", style = "slot_button", sprite = card_picture(c.name, p.force.name),
        number = c.kind == "group" and c.count or nil, tooltip = tooltip(c), tags = {ert_card = c.id or c.name}}
      b.style.size = U.card
      -- (Its rank in its corner, Landing Party's card's child sprite.)
      local r = b.add{type = "sprite", name = "ert_card_rank", sprite = "ert-rank-1"}
      r.style.size, r.style.stretch_image_to_widget_size, r.ignored_by_interaction = 18, true, true
      r.style.left_margin = U.card - 20
      r.visible = false
      local bar = f.add{type = "progressbar", name = "ert_card_hp", style = "ert_card_hp_bar", value = c.share}
      bar.style.width = U.card
      bar.style.color = cards.hp_colour(c.share)
    end
  end
  if m.kind == "garrison" then
    -- (A garrison's men: an icon a kind with its count, a click letting one of them out; Empty lets all out.)
    local gf = frame.add{type = "flow", name = "ert_cards_garrison", direction = "vertical"}
    gf.style.left_margin, gf.style.vertical_spacing = 8, 4
    local grid = gf.add{type = "table", name = "ert_cards_men", column_count = U.card_columns}
    grid.style.horizontal_spacing = 2
    for i, k in ipairs(m.men) do
      local b = grid.add{type = "sprite-button", name = "ert_gar_out_" .. i, style = "slot_button", sprite = card_picture(k.base, p.force.name),
        number = k.count, tooltip = {"ert.card-garrison-out", prototypes.entity[k.base].localised_name}, tags = {ert_gar_out = k.base}}
      b.style.size = U.card
    end
    gf.add{type = "button", name = "ert_gar_empty", caption = {"ert.card-garrison-empty"}, tooltip = {"ert.card-garrison-empty-tip"},
      tags = {ert_gar_all = true}}
  end
  return frame
end

local function vs_line(single)
  if not single.warhead then return "" end
  return {"ert.card-weapon", {"ert.warhead-" .. single.warhead}, {"ert.armour-" .. single.strong}, {"ert.armour-" .. single.weak}}
end

local function update(frame, m)
  local info = frame.ert_cards_info
  local s = m.single
  local u = s and s.unit or (m.cards[1] and registry.get(m.cards[1].ids[1]))
  if m.kind == "units" and m.n > 1 then
    info.ert_cards_head.ert_cards_name.caption = {"ert.cards-title", m.n}
    local kinds = {}
    for _, c in ipairs(m.cards) do kinds[c.name] = (kinds[c.name] or 0) + c.count end
    local parts = {""}
    local n = 0
    for name, k in pairs(kinds) do
      if n < 4 then parts[#parts + 1] = {"", k, " ", prototypes.entity[name].localised_name, "  "}; n = n + 1 end
    end
    info.ert_cards_health.caption = parts
    local hsum, msum = 0, 0
    for _, c in ipairs(m.cards) do hsum, msum = hsum + c.health, msum + c.max_health end
    info.ert_cards_hp.value = msum > 0 and hsum / msum or 0
    info.ert_cards_hp.style.color = cards.hp_colour(info.ert_cards_hp.value)
    info.ert_cards_weapon.caption = ""
    -- (A group's pace and its stances, read nowhere else: the fun consult's "states that cannot be read".)
    local loose = storage.cmd and storage.cmd.loose and storage.cmd.loose[frame.player_index]
    local line = {"", {loose and "ert.card-pace-loose" or "ert.card-pace-one"}}
    local count = {}
    for _, c in ipairs(m.cards) do
      for _, id in ipairs(c.ids or {}) do
        local _, rec = registry.get(id)
        if rec and rec.stance then count[rec.stance] = (count[rec.stance] or 0) + 1 end
        if rec and rec.patrol then count.patrol = (count.patrol or 0) + 1 end
      end
    end
    for _, k in ipairs({"aggressive", "hold_fire", "patrol"}) do
      if count[k] then line[#line + 1] = {"", "   ", count[k], " ", {k == "patrol" and "ert.card-patrol" or "ert.card-stance-" .. k}} end
    end
    info.ert_cards_extra.caption = line
    info.ert_cards_head.ert_cards_rank.visible = false
    local grid = frame.ert_cards_grid
    for i, c in ipairs(m.cards) do
      local f = grid and grid["ert_card_" .. i]
      if f then
        f.ert_card_hp.value = c.share
        f.ert_card_hp.style.color = cards.hp_colour(c.share)
        f.ert_card_button.tooltip = tooltip(c)
        local r = f.ert_card_button.ert_card_rank
        r.visible = (c.rank or 0) > 0
        if r.visible then r.sprite = "ert-rank-" .. c.rank end
      end
    end
    return
  end
  if not (s and u and u.valid) then return end
  local name = info.ert_cards_head.ert_cards_name
  -- (Its kind's name, whatever form it stands in: standing, dug in, a fog twin.)
  local kp = prototypes.entity[shared.base_of(u.name)]
  local lname = kp and kp.localised_name or u.localised_name
  -- (The enemy named by its faction: the player may be either side's, 2026-12-04.)
  name.caption = s.foe and {"ert.card-foe", lname, words.side(u.force)} or lname
  name.style.font_color = s.foe and {1, 0.4, 0.35} or {1, 0.9, 0.7}
  if s.town or s.site then
    name.caption = u.localised_name
    local held = s.held or (s.site and s.holder and not s.mine)
    name.style.font_color = held and {1, 0.4, 0.35} or s.mine and {0.6, 1, 0.6} or {0.9, 0.88, 0.8}
  end
  local rk = info.ert_cards_head.ert_cards_rank
  rk.visible = (s.rank or 0) > 0
  if rk.visible then rk.sprite = "ert-rank-" .. s.rank end
  local ins = info.ert_cards_head.ert_cards_ins
  local urec
  if s.id then _, urec = registry.get(s.id) end
  local list = urec and insignia.of(urec) or {}
  local sig = ""
  for _, it in ipairs(list) do sig = sig .. it.key .. (it.level or "") .. "," end
  if ins.tags.sig ~= sig then
    ins.clear()
    for _, it in ipairs(list) do
      local name_ = it.level and {"ert.up-" .. it.key, it.level} or {"ert.up-" .. it.key}
      local sp = ins.add{type = "sprite", sprite = "ert-up-" .. it.icon, tooltip = {"", name_, "\n", {"ert.up-" .. it.key .. "-what"}}}
      sp.style.size, sp.style.stretch_image_to_widget_size = 20, true
    end
    ins.tags = {sig = sig}
  end
  local share = u.max_health > 0 and u.health / u.max_health or 0
  info.ert_cards_hp.value = share
  info.ert_cards_hp.style.color = cards.hp_colour(share)
  info.ert_cards_health.caption = {"ert.card-health", math.floor(u.health + 0.5), math.floor(u.max_health + 0.5)}
  info.ert_cards_weapon.caption = vs_line(s)
  -- (No weapon, no line: a building's panel stood with a blank one.)
  info.ert_cards_weapon.visible = s.warhead ~= nil
  if s.building then
    local bits = {""}
    if s.making then bits[#bits + 1] = {"ert.card-making", shared.item_name(s.making), math.floor(s.share * 100), s.queued} end
    if s.primary then bits[#bits + 1] = {"", "  ", {"ert.card-primary"}} end
    if s.draw then bits[#bits + 1] = {"", "  ", {"ert.card-draw", s.draw}} end
    if s.supply then bits[#bits + 1] = {"", "  ", {"ert.card-supply", s.supply}} end
    info.ert_cards_extra.caption = bits
  elseif s.site then
    local who = s.holder and words.side(s.holder)
    local me = game.get_player(frame.player_index)
    local state = s.mine and {"ert.card-site-mine", s.time} or s.holder and {words.key(me and me.force or "player", "card-site-held"), who, s.time}
      or {"ert.card-site-free", s.time}
    local what = {"ert.card-what-" .. s.site, s.pay}
    info.ert_cards_extra.caption = {"", what, "\n", state}
  elseif s.town then
    info.ert_cards_extra.caption = s.garrison and {"ert.card-garrison", s.inside, s.seats}
      or s.mine and {"ert.card-town-own", s.inside, s.seats}
      or s.held and {"ert.card-town-held", words.side(u.force)}
      or {"ert.card-town-free", s.seats}
  elseif s.foe then
    info.ert_cards_extra.caption = ""
  else
    local order = {"ert.card-order-" .. (s.order or "idle")}
    -- (A harvester on its round: what it is doing there, C&C's.)
    local _, hr = registry.get(s.id)
    local hs = s.order == "harvest" and hr and hr.harvest and HARVEST_STATE[hr.harvest.state]
    if hs then order = {hs} end
    -- (Its stance or its patrol beside its order: stances.lua's.)
    local _, sr = registry.get(s.id)
    if sr and sr.patrol then order = {"", order, "  ", {"ert.card-patrol"}}
    elseif sr and sr.stance then order = {"", order, "  ", {"ert.card-stance-" .. sr.stance}} end
    -- (A carrier's load; a man dug in.)
    local seats = sr and shared.TRANSPORT.carriers[sr.base]
    if seats then order = {"", order, "  ", {"ert.card-cargo", #(sr.cargo or {}), seats}} end
    if sr and sr.form == "-dug" then order = {"", order, "  ", {"ert.card-dug"}} end
    -- (A vehicle that deploys: how, on its card.)
    if sr and shared.DEPLOYS[sr.base] then order = {"", order, "  ", {"ert.card-deploy"}} end
    -- (A harvester's load in credits, its fill's share while it fills: the author, watching 8080.)
    -- (Its load as it is, grown only while it stands on ore: the old counter grew by the time since its fill began, also
    -- once it was moved away, credits piling up passively in the play test, 2026-12-05.)
    local h = sr and shared.HARVESTERS[sr.base] and sr.harvest
    if h then
      order = {"", order, "  ", {"ert.card-carried", trucks.carried(sr), shared.TRUCK.pays}}
    end
    if s.next_at then
      info.ert_cards_extra.caption = {"", order, "   ", {"ert.card-kills", math.floor(s.value), math.floor(s.next_at), {"ert.rank-" .. (s.rank + 1)}}}
    else
      info.ert_cards_extra.caption = order
    end
  end
end

-- Everything for one player, now.
function cards.refresh(pi)
  local m = cards.model(pi)
  local units = {}
  for _, c in ipairs(m.cards) do
    for _, id in ipairs(c.ids) do local e = registry.get(id); if e then units[#units + 1] = {id = id, e = e} end end
  end
  cards.bars_for(pi, units)
  local p = game.get_player(pi)
  if not (p and p.connected) then return m end
  local sig = signature(m)
  local frame = p.gui.screen.ert_cards
  if sig ~= storage.cards.sig[pi] or (m.kind ~= nil) ~= (frame ~= nil) then
    storage.cards.sig[pi] = sig
    frame = build(p, m)
  end
  if frame and frame.valid then
    update(frame, m)
    -- (Fixed: the same size and place whatever it holds; it grew and moved with each selection before.)
    local res, scale = p.display_resolution, p.display_scale
    frame.location = {x = math.floor((res.width - U.panel.width * scale) / 2), y = math.floor(res.height - (U.panel.height + BOTTOM) * scale)}
  end
  return m
end

function cards.tick(tick)
  if tick % REFRESH ~= 3 then return end
  -- (Every player, not only those with a selection: a building selected or an enemy under the cursor has a panel too.)
  local done = {}
  for pi in pairs(storage.cmd.selected) do cards.refresh(pi); done[pi] = true end
  for _, p in pairs(game.connected_players) do if not done[p.index] then cards.refresh(p.index) end end
end

function cards.on_click(e)
  local el = e.element
  -- (A garrison's card: one man of a kind out, or all.)
  if el and el.valid and el.tags and (el.tags.ert_gar_out or el.tags.ert_gar_all) then
    local he = command.held(e.player_index)
    if he then
      if el.tags.ert_gar_all then garrison.unload(he) else garrison.let_out(he, el.tags.ert_gar_out) end
    end
    cards.refresh(e.player_index)
    return true
  end
  if not (el and el.valid and el.tags and el.tags.ert_card) then return false end
  local key = el.tags.ert_card
  if e.button == defines.mouse_button_type.right then
    local units = {}
    for _, u in ipairs(command.live(e.player_index)) do
      if (type(key) == "number" and u.id == key) or (type(key) == "string" and shared.base_of(u.e.name) == key) then units[#units + 1] = u.e end
    end
    cards.follow(e.player_index, units)
  elseif e.control and type(key) == "number" then
    local u = registry.get(key)
    if u then cards.pick(e.player_index, u.name, false) end
  else
    cards.pick(e.player_index, key, e.shift)
  end
  cards.refresh(e.player_index)
  return true
end

function cards.on_display_changed(e) storage.cards.sig[e.player_index] = nil; cards.refresh(e.player_index) end

return cards
