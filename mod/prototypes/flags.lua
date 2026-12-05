-- Ownership flags (scripts/flags.lua; tools/blender/eng_flag.py): each side's pole (a sprite) and cloth (an animation,
-- 16 frames), each with its shadow, drawn apart so the cloth climbs the pole as a capture goes.
local S = require("graphics.flags")

local function layer(key, file, j, shadow)
  local l = {filename = "__nauvis-command__/graphics/flags/" .. key .. "/" .. file .. ".png", width = j.width, height = j.height,
    scale = 0.5, shift = j.shift}
  if j.frames > 1 then l.frame_count, l.line_length = j.frames, j.line_length end
  if shadow then l.draw_as_shadow = true end
  return l
end

for _, side in ipairs({"eng", "gs"}) do
  local p, c = S[side .. "-pole"], S[side .. "-cloth"]
  data:extend({
    {type = "sprite", name = "ert-flag-" .. side .. "-pole",
      layers = {layer(side .. "-pole", "shadow", p, true), layer(side .. "-pole", "body", p)}},
    {type = "animation", name = "ert-flag-" .. side .. "-cloth", animation_speed = 0.3,
      layers = {layer(side .. "-cloth", "shadow", c, true), layer(side .. "-cloth", "body", c)}},
    -- The cloth's field alone, a lit grey (eng_flag.py's MASK pass): scripts/flags.lua draws it over the cloth tinted
    -- by the holder's team colour. An animation of its own: a script's drawing is tinted whole, not a layer of it.
    {type = "animation", name = "ert-flag-" .. side .. "-team", animation_speed = 0.3,
      layers = {layer(side .. "-cloth", "team", c)}},
  })
end
