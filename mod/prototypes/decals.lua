-- The ground's decals (scripts/decals.lua; tools/decal_kit.py): sprites drawn by script on the decals layer.
local shared = require("shared")
for kind, tiles in pairs(shared.DECALS.size) do
  for v = 0, shared.DECALS.variants - 1 do
    data:extend({{type = "sprite", name = "ert-decal-" .. kind .. "-" .. v, filename = "__nauvis-command__/graphics/decals/" .. kind .. "-" .. v .. ".png",
      width = tiles * 64, height = tiles * 64, scale = 0.5}})
  end
end
