-- Walls laid as a line (shared.WALL_LINE; the author, 2026-12-05: 1 by 1 segments, an outline, the line previewed while
-- dragged). Once a wall or fence is bought and ready, the cursor holds ert-wall-tool, a selection tool sending the
-- engine's pre-selection events: pressed, each tile of the line from the press to the cursor is drawn, green where a
-- segment goes, red where it cannot (blocked, out of the base's reach, or past the credits), with the line's cost at
-- the cursor; released, the green tiles are laid. The line runs along the drag's longer axis, one tile thick. The first
-- segment is the one bought, each after it its price (production.place_line); the tool stays until Escape or Q.
--   storage.walls = {[player] = {render objects}}
local shared = require("shared")
local base = require("scripts.base")
local ledger = require("scripts.ledger")
local production = require("scripts.production")

local walls = {}
walls.TOOL = "ert-wall-tool"
local MOST = 200   -- tiles a line at most

function walls.init() storage.walls = storage.walls or {} end

-- The line's tile centres: from the tile where the drag began to the cursor's, along the longer axis.
-- (The drag's start is the area's corner furthest from the cursor; a click's area is a point.)
function walls.line(area, cursor)
  local a, b = area.left_top, area.right_bottom
  local sx = math.abs(a.x - cursor.x) > math.abs(b.x - cursor.x) and a.x or b.x
  local sy = math.abs(a.y - cursor.y) > math.abs(b.y - cursor.y) and a.y or b.y
  local x0, y0 = math.floor(sx), math.floor(sy)
  local x1, y1 = math.floor(cursor.x), math.floor(cursor.y)
  local out = {}
  if math.abs(x1 - x0) >= math.abs(y1 - y0) then
    local d = x1 >= x0 and 1 or -1
    for x = x0, x1, d do if #out < MOST then out[#out + 1] = {x = x + 0.5, y = y0 + 0.5} end end
  else
    local d = y1 >= y0 and 1 or -1
    for y = y0, y1, d do if #out < MOST then out[#out + 1] = {x = x0 + 0.5, y = y + 0.5} end end
  end
  return out
end

-- Each tile's verdict for a force's ready wall: {pos, ok, why}, and the cost of the ok ones (the first free while the
-- bought wall is unspent).
function walls.plan(force, tab, tiles)
  local t = production.of(force)[tab]
  local name = t and t.ready
  if not (name and shared.WALL_LINE[name]) then return {}, 0, name end
  local each = shared.PRICE[shared.BUILD[name].price].cost
  local free = t.line_laid == nil
  local left = ledger.balance(force)
  local out, cost = {}, 0
  for _, pos in ipairs(tiles) do
    local ok, why = base.can_place(force, name, pos)
    if ok then
      if free then free = false
      elseif left - cost >= each then cost = cost + each
      else ok, why = false, "funds" end
    end
    out[#out + 1] = {pos = pos, ok = ok, why = why}
  end
  return out, cost, name
end

local function clear(pi)
  for _, o in ipairs(storage.walls[pi] or {}) do if o.valid then o.destroy() end end
  storage.walls[pi] = nil
end
walls.clear = clear

-- The line drawn for its player: the tiles, and its cost at the cursor.
function walls.preview(p, tab, area, cursor)
  clear(p.index)
  local plan, cost = walls.plan(p.force.name, tab, walls.line(area, cursor))
  local objs, n, short = {}, 0, false
  for _, s in ipairs(plan) do
    if s.ok then n = n + 1 elseif s.why == "funds" then short = true end
    local c = s.ok and {0.25, 0.9, 0.35, 0.35} or {0.95, 0.25, 0.2, 0.35}
    objs[#objs + 1] = rendering.draw_rectangle{color = c, filled = true, surface = p.surface, players = {p},
      left_top = {s.pos.x - 0.45, s.pos.y - 0.45}, right_bottom = {s.pos.x + 0.45, s.pos.y + 0.45}, draw_on_ground = true}
  end
  local text = short and {"ert.wall-line-short", n, cost} or {"ert.wall-line", n, cost}
  objs[#objs + 1] = rendering.draw_text{text = text, surface = p.surface, players = {p}, color = {1, 1, 1},
    target = {cursor.x + 0.8, cursor.y - 1.2}, scale = 1.2, scale_with_zoom = true}
  storage.walls[p.index] = objs
  return n, cost
end

-- The line laid: each tile that may take a segment, in order from the drag's start. Returns the segments laid and
-- the credits paid.
function walls.commit(p, tab, area, cursor)
  clear(p.index)
  local force = p.force.name
  local laid, paid = 0, 0
  for _, s in ipairs(walls.plan(force, tab, walls.line(area, cursor))) do
    if s.ok then
      local ok, _, cost = production.place_line(force, tab, s.pos)
      if ok then laid, paid = laid + 1, paid + (cost or 0) end
    end
  end
  if paid > 0 then p.create_local_flying_text{text = "-" .. math.floor(paid), position = cursor, color = {1, 0.85, 0.3}} end
  if laid == 0 then p.play_sound{path = "utility/cannot_build"} end
  return laid, paid
end

return walls
