-- The AI's debug panel (DESIGN.md: every layer writes to it): CONTROL + SHIFT + B. What each AI force believes, as text
-- (panel.lines, which tests read headless) and, with "map" ticked, drawn on the map for that player: a cell of
-- shared.AI.cell tiles shaded by the enemy value believed in it, a ring at each unit believed in, fading as it fades.
-- It reads the belief alone, never the world.
--   storage.ai_panel = {[player] = {force, map, drawn = {objects}}}
local belief = require("scripts.ai.belief")
local brain = require("scripts.ai.brain")

local panel = {}

local REFRESH = 60

function panel.init() storage.ai_panel = storage.ai_panel or {} end

local function forces()
  local out = {}
  for f in pairs(storage.belief) do out[#out + 1] = f end
  table.sort(out)
  return out
end

function panel.lines(force)
  local b = belief.of(force)
  if not b then return {"no belief for " .. tostring(force)} end
  local tick = game.tick
  local kinds, n, value = {}, 0, 0
  for _, u in pairs(b.units) do
    local w = belief.weight(u, tick)
    kinds[u.kind] = (kinds[u.kind] or 0) + w
    n, value = n + w, value + belief.value_of(u.kind) * w
  end
  local names = {}
  for k in pairs(kinds) do names[#names + 1] = k end
  table.sort(names)
  local lines = {string.format("%s: %.1f units believed, worth %d", force, n, math.floor(value))}
  for _, k in ipairs(names) do lines[#lines + 1] = string.format("  %s %.1f", k:gsub("^ert%-", ""), kinds[k]) end
  local s = 0
  for _ in pairs(b.structures) do s = s + 1 end
  lines[#lines + 1] = "structures believed: " .. s
  local held = {}
  for _, d in pairs(b.derricks) do
    local k = d.dead and "dead" or (d.owner or "neutral")
    held[k] = (held[k] or 0) + 1
  end
  local hs = {}
  for k, v in pairs(held) do hs[#hs + 1] = k .. " " .. v end
  table.sort(hs)
  lines[#lines + 1] = "derricks as last seen: " .. (#hs > 0 and table.concat(hs, ", ") or "none seen")
  lines[#lines + 1] = string.format("enemy reads %d, outside its sight %d", b.reads, b.peeks)
  for _, l in ipairs(brain.lines(force)) do lines[#lines + 1] = l end
  return lines
end

local function clear_map(st)
  for _, o in ipairs(st.drawn or {}) do if o.valid then o.destroy() end end
  st.drawn = {}
end

local function draw_map(p, st)
  clear_map(st)
  local s, C, tick = game.surfaces.nauvis, belief.CELL, game.tick
  for _, c in pairs(belief.cells(st.force)) do
    if c.value > 0 then
      local a = math.min(0.45, 0.08 + c.value / 4000)
      st.drawn[#st.drawn + 1] = rendering.draw_rectangle{color = {0.9 * a, 0.15 * a, 0.1 * a, a}, filled = true, surface = s,
        left_top = {c.cx * C, c.cy * C}, right_bottom = {(c.cx + 1) * C, (c.cy + 1) * C}, players = {p.index}, draw_on_ground = true}
    end
  end
  local b = belief.of(st.force)
  for _, u in pairs(b and b.units or {}) do
    local w = belief.weight(u, tick)
    st.drawn[#st.drawn + 1] = rendering.draw_circle{color = {1, 0.4, 0.2, w}, radius = 0.9, width = 2, filled = false,
      target = {u.x, u.y}, surface = s, players = {p.index}}
  end
end

local function build(p, st)
  if p.gui.screen.ert_ai_panel then p.gui.screen.ert_ai_panel.destroy() end
  local f = p.gui.screen.add{type = "frame", name = "ert_ai_panel", caption = "AI", direction = "vertical"}
  f.location = {16, 160}
  local row = f.add{type = "flow", name = "ert_ai_row", direction = "horizontal"}
  local list = forces()
  local sel = 1
  for i, name in ipairs(list) do if name == st.force then sel = i end end
  row.add{type = "drop-down", name = "ert_ai_force", items = list, selected_index = #list > 0 and sel or 0}
  row.add{type = "checkbox", name = "ert_ai_map", caption = "map", state = st.map or false}
  local l = f.add{type = "label", name = "ert_ai_text"}
  l.style.single_line = false
  l.style.maximal_width = 360
  return f
end

function panel.toggle(pi)
  local p = game.get_player(pi)
  if not p then return end
  local st = storage.ai_panel[pi]
  if st then
    clear_map(st)
    if p.gui.screen.ert_ai_panel then p.gui.screen.ert_ai_panel.destroy() end
    storage.ai_panel[pi] = nil
    return
  end
  st = {force = forces()[1], map = false, drawn = {}}
  storage.ai_panel[pi] = st
  build(p, st)
  panel.refresh(p, st)
end

function panel.refresh(p, st)
  local f = p.gui.screen.ert_ai_panel
  if not f then return end
  f.ert_ai_text.caption = table.concat(st.force and panel.lines(st.force) or {"no AI force"}, "\n")
  if st.map and st.force then draw_map(p, st) else clear_map(st) end
end

function panel.tick(tick)
  if tick % REFRESH ~= 11 then return end
  for pi, st in pairs(storage.ai_panel) do
    local p = game.get_player(pi)
    if p and p.connected then panel.refresh(p, st) end
  end
end

function panel.on_gui(e)
  local el = e.element
  if not (el and el.valid) then return false end
  local st = storage.ai_panel[e.player_index]
  if not st then return false end
  local p = game.get_player(e.player_index)
  if el.name == "ert_ai_force" then st.force = el.items[el.selected_index]; panel.refresh(p, st); return true end
  if el.name == "ert_ai_map" then st.map = el.state; panel.refresh(p, st); return true end
  return false
end

return panel
