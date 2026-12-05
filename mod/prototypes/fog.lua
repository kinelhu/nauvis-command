-- The fog's sprites, one per darkness level 0.025 apart and the shroud's 0.995 (tools/fog_sprite.py writes them: each
-- covers its cell and 2 tiles beyond, its edges shaped so that neighbours' overlaps blend their levels).
local levels = {995}
for k = 25, 975, 25 do levels[#levels + 1] = k end
for _, k in ipairs(levels) do
  data:extend({{type = "sprite", name = "ert-fog-" .. k, filename = "__nauvis-command__/graphics/fog/fog-" .. k .. ".png",
    size = 64, flags = {"no-crop"}}})
end
