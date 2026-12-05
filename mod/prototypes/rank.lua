-- Veterancy's marks (scripts/veterancy.lua): Landing Party's chevrons, one to three (landing-party-graphics,
-- graphics/icons/ranks; its tools/icons/ranks.py), as its veterancy wears them.
for r = 1, 3 do
  data:extend({{type = "sprite", name = "ert-rank-" .. r, filename = "__landing-party-graphics__/graphics/icons/ranks/rank-" .. r .. ".png",
    width = 64, height = 64, scale = 0.5, flags = {"gui-icon"}}})
end
