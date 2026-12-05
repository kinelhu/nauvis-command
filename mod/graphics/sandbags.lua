-- Written from tools/blender/sandbags_remote.sh's sheet.json files: frame size, count and shift in tiles (scale 0.5).
-- Keys are folders under __nauvis-command__/graphics/sandbags/ (body.png, shadow.png).
return {
  ["back"] = {width = 172, height = 109, frames = 32, line_length = 8, shift = {0.140625, -0.6171875}},
  ["front"] = {width = 170, height = 114, frames = 32, line_length = 8, shift = {0.125, 0.421875}},
}
