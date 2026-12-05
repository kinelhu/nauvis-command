-- Upgrades shown (the author, 2026-11-28): over each unit's lower left, in alt mode as Landing Party's round mark is, a
-- small icon for each upgrade of its side that changes it, a line's with its level. Drawn for every side (scouting an
-- enemy's upgrades is the point), never on a hidden twin (a swap destroys the mark with the entity; the unit seen again
-- draws it anew).
--   rec.ins = {sig = string, objs = {render objects}}
local shared = require("shared")
local upgrades = require("scripts.upgrades")
local modifiers = require("scripts.modifiers")

local insignia = {}

local STEP, SCALE = 0.42, 0.05   -- tiles between icons; a 256 px icon at 0.05 is 0.4 of a tile

-- What of its side's upgrades changes this unit: {{icon, level or nil}}, in a stable order.
function insignia.of(rec)
  local cls = modifiers.class_of(rec)
  if not cls then return {} end
  local st = shared.STATS[rec.base] or {}
  local lines, uniq = {}, {}
  for _, u in ipairs(upgrades.of(rec.e.force.name)) do
    local fits = (not u.class or u.class == cls)
    -- (A dealt unique by warhead fits only a unit that fires it: Sabot on the tank and the rocket trooper.)
    if u.unique and u.dealt and u.warheads then fits = fits and st.warhead ~= nil and u.warheads[st.warhead] == true end
    if u.unique and u.mend then fits = shared.TAKES_BUILDINGS[rec.base] == true end
    if u.unique and u.kinds then fits = u.kinds[rec.base] == true end
    if u.unique and u.self_mend then fits = cls == "vehicle" end
    if fits then
      if u.line then
        if not lines[u.line] or u.level > lines[u.line] then lines[u.line] = u.level end
      else
        uniq[#uniq + 1] = u.unique
      end
    end
  end
  local out = {}
  for key, level in pairs(lines) do
    if shared.UPGRADE_LINES[key] then out[#out + 1] = {icon = shared.UPGRADE_LINES[key].icon, level = level, key = key} end
  end
  table.sort(uniq)
  for _, k in ipairs(uniq) do
    local icon
    for _, list in pairs(shared.UPGRADE_UNIQUES) do if list[k] then icon = list[k].icon end end
    out[#out + 1] = {icon = icon, key = k}
  end
  return out
end

local function clear(rec)
  for _, o in ipairs(rec.ins and rec.ins.objs or {}) do if o.valid then o.destroy() end end
  rec.ins = nil
end

local function draw(rec, list)
  local e = rec.e
  local sb = e.prototype.selection_box
  local objs = {}
  for i, it in ipairs(list) do
    local off = {sb.left_top.x + 0.2 + (i - 1) * STEP, sb.right_bottom.y - 0.2}
    objs[#objs + 1] = rendering.draw_sprite{sprite = "ert-up-" .. it.icon, surface = e.surface, target = {entity = e, offset = off},
      x_scale = SCALE, y_scale = SCALE, only_in_alt_mode = true, render_layer = "entity-info-icon"}
    if it.level then
      objs[#objs + 1] = rendering.draw_text{text = tostring(it.level), surface = e.surface, target = {entity = e, offset = {off[1] + 0.14, off[2] - 0.02}},
        color = {1, 1, 1}, scale = 0.6, only_in_alt_mode = true, alignment = "center", vertical_alignment = "middle"}
    end
  end
  return objs
end

-- Each 30 ticks: every unit's marks as its side's upgrades say, redrawn when they change or its entity does.
function insignia.tick(tick, recs)
  if tick % 30 ~= 11 then return end
  for _, rec in ipairs(recs) do
    if rec.kind == "unit" and rec.e.valid then
      if rec.hidden then
        if rec.ins then clear(rec) end
      else
        local list = insignia.of(rec)
        local parts = {tostring(rec.e.unit_number)}
        for _, it in ipairs(list) do parts[#parts + 1] = it.key .. (it.level or "") end
        local sig = table.concat(parts, ",")
        local alive = rec.ins and rec.ins.objs[1] and rec.ins.objs[1].valid
        if not rec.ins or rec.ins.sig ~= sig or (#list > 0 and not alive) then
          clear(rec)
          if #list > 0 then rec.ins = {sig = sig, objs = draw(rec, list)} else rec.ins = {sig = sig, objs = {}} end
        end
      end
    end
  end
end

return insignia
