-- The radar's blips (DESIGN.md, The radar in team colour, 2026-12-03): every unit and building of a side drawn on the chart
-- in its side's colour (its force's custom_color, scripts/teamcolour.lua), the engine's own drawing of them taken off
-- (data-final-fixes.lua: "not-on-map"). The engine colours the chart by prototype and by friend or foe, never by force:
-- its blue and red dots for units, a red and white icon for every car, a building's fixed map_color. A blip is a
-- chart-mode render object fixed to its entity (they show on the sidebar's minimap: probe radarprobe), so it moves with
-- it and goes with it: an enemy out of the player's sight is its twin (fog.lua), and a twin gets none, so the radar shows
-- of the enemy what the player's side sees now (the sight module's, through the fog) and nothing else. With the fog off,
-- an enemy's blip waits on sight.visible itself. A building remembered in fog (fog.lua's memory) keeps a dim blip.
--   storage.blips = {mark = {[registry id] = {obj, un (its entity's unit_number), col}}, memory = {[registry id] = obj}}
local shared = require("shared")
local registry = require("scripts.registry")
local sight = require("scripts.sight")

local blips = {}
local B = shared.MINIMAP.blip
local FORCE = "player"

function blips.init() storage.blips = storage.blips or {mark = {}, memory = {}} end

local function same(a, b) return a.r == b.r and a.g == b.g and a.b == b.b end

-- A unit's blip is its side's colour lifted toward white (a dot over its own buildings still reads); a building's, the colour.
local function colour_of(rec, force)
  local c = force.color
  if rec.kind == "unit" then
    local k = B.lift
    return {r = c.r + (1 - c.r) * k, g = c.g + (1 - c.g) * k, b = c.b + (1 - c.b) * k, a = 1}
  end
  return {r = c.r, g = c.g, b = c.b, a = 1}
end

local function draw(rec, col)
  local e = rec.e
  if rec.kind == "unit" then
    return rendering.draw_circle{color = col, radius = rec.mover == "car" and B.car or B.unit, filled = true, target = e,
      surface = e.surface, render_mode = "chart"}
  end
  local box = e.prototype.collision_box
  local m = B.building_min
  local x0, y0 = math.min(box.left_top.x, -m), math.min(box.left_top.y, -m)
  local x1, y1 = math.max(box.right_bottom.x, m), math.max(box.right_bottom.y, m)
  return rendering.draw_rectangle{color = col, filled = true, left_top = {entity = e, offset = {x0, y0}},
    right_bottom = {entity = e, offset = {x1, y1}}, surface = e.surface, render_mode = "chart"}
end

-- Whether the player's side may see this record on its radar now.
local function shown(rec)
  local e = rec.e
  if rec.hidden or not e.valid or not shared.on_radar(rec.base) then return false end
  local f = e.force
  if f.name == "neutral" then return false end
  local P = game.forces[FORCE]
  if not P or f == P or P.get_friend(f) then return true end
  -- (An enemy not hidden is one the fog shows; with the fog off, sight says.)
  if storage.fog and not (storage.off and storage.off.fog) then return true end
  local p = e.position
  return sight.visible(FORCE, p.x, p.y)
end

-- One record's blip made right: drawn on its entity now, in its side's colour now, or none.
function blips.fix(rec)
  local S = storage.blips
  local m = S.mark[rec.id]
  if not shown(rec) then
    if m then if m.obj.valid then m.obj.destroy() end; S.mark[rec.id] = nil end
    return
  end
  local col = colour_of(rec, rec.e.force)
  if m and m.obj.valid and m.un == rec.e.unit_number then
    if not same(m.col, col) then m.obj.color = col; m.col = col end
    return
  end
  if m and m.obj.valid then m.obj.destroy() end
  S.mark[rec.id] = {obj = draw(rec, col), un = rec.e.unit_number, col = col}
end

-- After a swap (registry.on_swap): its old blip went with its old entity; its new one at once (or none, a twin).
function blips.on_swap(rec) if storage.blips and not (storage.off and storage.off.blips) then blips.fix(rec) end end

-- Each B.every ticks: every record's blip, the dead ones' dropped, the fog's remembered buildings drawn dim.
function blips.tick(t, recs)
  if t % B.every ~= 0 then return end
  local S = storage.blips
  local live = {}
  for _, rec in ipairs(recs) do live[rec.id] = true; blips.fix(rec) end
  for id, m in pairs(S.mark) do
    if not live[id] then if m.obj.valid then m.obj.destroy() end; S.mark[id] = nil end
  end
  local mem = storage.fog and storage.fog.memory or {}
  for id, o in pairs(S.memory) do
    if not mem[id] then if o.valid then o.destroy() end; S.memory[id] = nil end
  end
  for id, m in pairs(mem) do
    if not S.memory[id] then
      local e, rec = registry.get(id)
      if e and rec.kind == "building" then
        local c = e.force.color
        local d = B.memory
        local box = prototypes.entity[rec.base].collision_box
        S.memory[id] = rendering.draw_rectangle{color = {r = c.r * d, g = c.g * d, b = c.b * d, a = 1}, filled = true,
          left_top = {m.x + box.left_top.x, m.y + box.left_top.y}, right_bottom = {m.x + box.right_bottom.x, m.y + box.right_bottom.y},
          surface = e.surface, render_mode = "chart"}
      end
    end
  end
end

-- Tests: the record's blip, if any ({colour, entity's unit_number}); the memory blips' count.
function blips.of(id)
  local m = storage.blips and storage.blips.mark[id]
  if not (m and m.obj.valid) then return nil end
  local tg = m.obj.type == "rectangle" and m.obj.left_top or m.obj.target
  return {colour = m.obj.color, un = tg and tg.entity and tg.entity.unit_number, mode = m.obj.render_mode}
end
function blips.memories()
  local n = 0
  for _, o in pairs(storage.blips and storage.blips.memory or {}) do if o.valid then n = n + 1 end end
  return n
end

return blips
