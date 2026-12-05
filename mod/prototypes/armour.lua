-- Last: every building's health and its structure armour (shared.STATS), whichever file made it.
local shared = require("shared")
-- Every building's health and its structure armour from shared.STATS.
for name, s in pairs(shared.STATS) do
  local e = data.raw["simple-entity-with-force"][name] or data.raw["ammo-turret"][name] or data.raw.wall[name]
  if e and s.armour == "structure" then
    e.max_health = s.health
    e.resistances = (function() local out = {}; for w, by in pairs(shared.WARHEAD) do if by.structure < 1 then out[#out + 1] = {type = "ert-" .. w, percent = math.floor((1 - by.structure) * 100 + 0.5)} end end
      -- (No impact: a car's bump is no attack.)
      out[#out + 1] = {type = "impact", percent = 100}; return out end)()
  end
end
