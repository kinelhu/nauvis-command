-- Written from tools/blender/flag_remote.sh's sheet.json files: frame size, count and shift in tiles (scale 0.5).
-- Keys are folders under __nauvis-command__/graphics/flags/ (body.png, shadow.png).
return {
  ["eng-pole"] = {width = 233, height = 211, frames = 1, line_length = 1, shift = {1.5703125, -1.34375}},
  ["eng-cloth"] = {width = 249, height = 170, frames = 16, line_length = 8, shift = {1.9296875, -1.3671875}},
  ["gs-pole"] = {width = 218, height = 201, frames = 1, line_length = 1, shift = {1.453125, -1.234375}},
  ["gs-cloth"] = {width = 240, height = 168, frames = 16, line_length = 8, shift = {1.859375, -1.3828125}},
}
