-- Written by tools/blender/town_sheets_lua.py from each sheet.json: frame size, count and shift in tiles (scale 0.5).
-- Keys are folders under __nauvis-command__/graphics/buildings/town/ (body.png, shadow.png; the shadow drawn as a shadow).
return {
  ["assay"] = {width = 537, height = 538, frames = 1, line_length = 1, shift = {1.6875, -1.453125}, layers = {"body", "shadow"}},
  ["barrels"] = {width = 101, height = 92, frames = 1, line_length = 1, shift = {0.203125, -0.15625}, layers = {"body", "shadow"}},
  ["boarding"] = {width = 728, height = 632, frames = 1, line_length = 1, shift = {2.5390625, -1.8359375}, layers = {"body", "shadow"}},
  ["fence"] = {width = 313, height = 84, frames = 1, line_length = 1, shift = {0.3984375, -0.21875}, layers = {"body", "shadow"}},
  ["lamp"] = {width = 234, height = 198, frames = 1, line_length = 1, shift = {1.5859375, -1.1171875}, layers = {"body", "shadow"}},
  ["orecart"] = {width = 189, height = 120, frames = 1, line_length = 1, shift = {0.4140625, -0.3203125}, layers = {"body", "shadow"}},
  ["saloon"] = {width = 690, height = 620, frames = 1, line_length = 1, shift = {2.0625, -1.8671875}, layers = {"body", "shadow"}},
  ["saloon_damaged"] = {width = 702, height = 621, frames = 1, line_length = 1, shift = {2.15625, -1.875}, layers = {"body", "shadow"}},
  ["store"] = {width = 606, height = 464, frames = 1, line_length = 1, shift = {1.5859375, -1.296875}, layers = {"body", "shadow"}},
  ["warehouse"] = {width = 691, height = 681, frames = 1, line_length = 1, shift = {1.296875, -1.8046875}, layers = {"body", "shadow"}},
  ["warehouse_damaged"] = {width = 740, height = 681, frames = 1, line_length = 1, shift = {1.6796875, -1.8046875}, layers = {"body", "shadow"}},
  ["watertower"] = {width = 613, height = 560, frames = 1, line_length = 1, shift = {2.453125, -2.2421875}, layers = {"body", "shadow"}},
}
