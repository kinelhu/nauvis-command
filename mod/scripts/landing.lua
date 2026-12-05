-- Where a landing comes down: the airlift's men, the supply drop's crates, the ambush's men out of the ground. A spot
-- is free when a man could stand there (no water, no cliff, no footprint: can_place_entity) and it lies outside every
-- building's drawn picture, which its selection box covers from its footprint's south edge up to its roof line
-- (prototypes/util.lua, roof_top; DESIGN.md "A building is its picture"). The author, 2026-12-04, of the trailer's
-- airlift.
local shared = require("shared")
local landing = {}
local SUF = shared.TWIN_SUFFIX

-- (What a man may come down on or beside: things that are no picture of a building or a prop.)
local PASS = {unit = true, car = true, character = true, corpse = true, ["character-corpse"] = true, ["item-entity"] = true,
  resource = true, ["land-mine"] = true, fire = true, sticker = true, projectile = true, ["entity-ghost"] = true,
  ["smoke-with-trigger"] = true, explosion = true, ["highlight-box"] = true, ["flying-text"] = true, decorative = true,
  ["optimized-decorative"] = true, ["tile-ghost"] = true, ["spider-vehicle"] = true}
-- (A man's half width and the room his figure takes above his feet, kept off a picture's edge.)
local MARGIN = 0.5
local GAP = 1.6       -- (between two spots, and the grid's step: the airlift's men stood 1.8 apart round its point)
local REACH = 24      -- (the farthest a spot is looked for from the point)

-- The pictures (selection boxes, widened by MARGIN) round pos within r: a list of {x0, y0, x1, y1}.
local function pictures(s, pos, r)
  local out = {}
  -- (A roof rises up to 9 tiles north of its entity: the search reaches that far south of the area.)
  for _, e in pairs(s.find_entities_filtered{area = {{pos.x - r - 6, pos.y - r - 6}, {pos.x + r + 6, pos.y + r + 14}}}) do
    if e.valid and not PASS[e.type] then
      -- (An enemy's building in the fog is its twin, which has no box: its own building's, the picture it will show.)
      local real = e.name:sub(-#SUF) == SUF and prototypes.entity[e.name:sub(1, -#SUF - 1)]
      local q = e.position
      local pb = real and real.selection_box
      local b = pb and {left_top = {x = q.x + pb.left_top.x, y = q.y + pb.left_top.y}, right_bottom = {x = q.x + pb.right_bottom.x, y = q.y + pb.right_bottom.y}}
        or e.selection_box
      if b then
        out[#out + 1] = {b.left_top.x - MARGIN, b.left_top.y - MARGIN, b.right_bottom.x + MARGIN, b.right_bottom.y + MARGIN}
      end
    end
  end
  return out
end

local function inside(boxes, x, y)
  for _, b in ipairs(boxes) do
    if x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] then return true end
  end
  return false
end

-- Whether a man (name, a unit's prototype; a crate is tested as a trooper) could come down at x, y.
local function ok(s, boxes, x, y, name)
  local t = s.get_tile(x, y)
  if not (t and t.valid) or t.collides_with("water_tile") then return false end
  if inside(boxes, x, y) then return false end
  return s.can_place_entity{name = name, position = {x, y}}
end

-- (off=landing, the tests' switch: every spot free, none chosen, the old rings round the point.)
local function off() return storage.off and storage.off.landing end

function landing.free(s, pos, name)
  if off() then return true end
  return ok(s, pictures(s, pos, 1), pos.x, pos.y, (name and prototypes.entity[name] and prototypes.entity[name].type == "unit") and name or "ert-trooper")
end

-- Up to n free spots, the nearest to pos first, GAP apart: a list of {x, y}. Fewer when the ground round pos holds
-- fewer (none within REACH: an empty list).
function landing.spots(s, pos, n, name)
  if off() then return {} end
  name = (name and prototypes.entity[name] and prototypes.entity[name].type == "unit") and name or "ert-trooper"
  local boxes = pictures(s, pos, REACH)
  local cand = {}
  local k = math.floor(REACH / GAP)
  for i = -k, k do
    for j = -k, k do
      -- (Every other row shifted half a step: the men in a loose cluster, not a parade's grid.)
      local x, y = pos.x + (i + (j % 2) * 0.5) * GAP, pos.y + j * GAP * 0.87
      local d = (x - pos.x) ^ 2 + (y - pos.y) ^ 2
      if d <= REACH * REACH then cand[#cand + 1] = {x = x, y = y, d = d} end
    end
  end
  table.sort(cand, function(a, b)
    if a.d ~= b.d then return a.d < b.d end
    if a.y ~= b.y then return a.y < b.y end
    return a.x < b.x
  end)
  local out = {}
  for _, c in ipairs(cand) do
    if #out >= n then break end
    if ok(s, boxes, c.x, c.y, name) then out[#out + 1] = {x = c.x, y = c.y} end
  end
  return out
end

-- The spots shown to the caller's side until each lands (a small ring each in the aims' one green, tools/aim_kit.py):
-- the engine tells a mod nothing of the cursor between clicks, so the held aim cannot show them; they show from the
-- call on.
landing.GREEN = {70 / 255, 235 / 255, 95 / 255, 0.9}
function landing.mark(s, force, at)
  return rendering.draw_circle{color = landing.GREEN, radius = 0.45, width = 2, filled = false, target = at, surface = s,
    forces = {force}, draw_on_ground = true}
end

return landing
