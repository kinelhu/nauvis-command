-- A dug-in man's sandbags (scripts/digin.lua; tools/blender/eng_sandbags.py): a ring in two parts, the back drawn under
-- the man and the front over his feet, each an animation of 32 frames: 8 facings (the horseshoe open behind the man),
-- each its 4 stages as it is built (the script shows one frame: animation_speed 0, its offset the facing and stage).
local S = require("graphics.sandbags")
for _, part in ipairs({"back", "front"}) do
  local j = S[part]
  local function layer(file, shadow)
    return {filename = "__nauvis-command__/graphics/sandbags/" .. part .. "/" .. file .. ".png", width = j.width, height = j.height,
      frame_count = j.frames, line_length = j.line_length, scale = 0.5, shift = j.shift, draw_as_shadow = shadow or nil}
  end
  data:extend({{type = "animation", name = "ert-sandbags-" .. part, layers = {layer("shadow", true), layer("body")}}})
end
