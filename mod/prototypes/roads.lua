-- The road kit's pieces (scripts/roads.lua; tools/road_kit.py, its ground the Blender tiles of
-- tools/blender/road_material.py): sprites drawn by script, a cell each, one an orientation (named "<piece>-<k>", k
-- quarter turns clockwise from the piece as drawn unturned), never turned in the game: their light is the buildings'
-- sun and their ground world-aligned. 64 px a tile, drawn at scale 0.5.
local shared = require("shared")
local R = shared.ROADS
local function sprite(name, file, tiles)
  data:extend({{type = "sprite", name = name, filename = "__nauvis-command__/graphics/roads/" .. file .. ".png",
    width = tiles * 64, height = tiles * 64, scale = 0.5}})
end
for _, style in ipairs(R.styles) do
  for piece, n in pairs(R.orients) do
    -- (A piece only some styles have: the crosswalk, asphalt's.)
    if not (R.only[piece] and not R.only[piece][style]) then
      for k = 0, n - 1 do sprite("ert-road-" .. style .. "-" .. piece .. "-" .. k, style .. "-" .. piece .. "-" .. k, R.size[piece] or R.cell) end
    end
  end
end
for _, t in ipairs(R.trans) do
  for k = 0, 3 do sprite("ert-road-trans-" .. t[1] .. "-" .. t[2] .. "-" .. k, "trans-" .. t[1] .. "-" .. t[2] .. "-" .. k, R.cell) end
end
-- The city's lots (missions/city.lua): a car park, and the towns' destroyed renders' bodies as sprites (a lot of rubble
-- drawn, not a corpse: a corpse goes after ten minutes, util.ruin_corpse's), "ert-ruin-lot-<set>-<name>-<side>".
sprite("ert-road-carpark", "carpark-0", 8)
local okr, RUINS = pcall(require, "graphics.buildings.town_ruins")
if okr and type(RUINS) == "table" then
  for k, B in pairs(RUINS) do
    local set, name, side = k:match("^([^/]+)/([^/]+)/([^/]+)$")
    if set then
      data:extend({{type = "sprite", name = "ert-ruin-lot-" .. set .. "-" .. name .. "-" .. side,
        filename = "__nauvis-command__/graphics/buildings/town/" .. set .. "/" .. name .. "-destroyed/" .. side .. "/body.png",
        width = B.width, height = B.height, shift = B.shift, scale = 0.5}})
    end
  end
end
