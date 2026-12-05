-- Team colour (the author, 2026-12-02). A force's colour is its custom_color: the engine tints every layer of
-- apply_runtime_tint by it on a building (its render's team mask) and a unit (its mask), and a car by its own colour
-- (set here at its making, from its force's). Each side the colour chosen for it on the skirmish's setup screen, else
-- its faction's default (shared.TEAM.default), and a side whose colour another side has already takes the next free one
-- in shared.TEAM.order. (The per-player mod setting ert-team-colour is gone, the author, 2026-12-04. A stored value of
-- it is dropped by the engine with the setting, and nothing reads it.)
--   storage.team = {[force name] = colour name}
local shared = require("shared")

local teamcolour = {}
local T = shared.TEAM

-- Each side's colour now: the player's first, then the others in name order. chosen: {[force name] = colour name}, the
-- setup's, over the faction's default.
function teamcolour.apply(factions, chosen)
  storage.team = {}
  local taken = {}
  local names = {}
  for f in pairs(factions) do names[#names + 1] = f end
  table.sort(names, function(a, b) if a == "player" then return true elseif b == "player" then return false end return a < b end)
  for _, fname in ipairs(names) do
    local force = game.forces[fname]
    if force then
      local want = T.default[factions[fname]] or T.order[1]
      local pick = chosen and chosen[fname]
      if pick and T.colours[pick] then want = pick end
      if taken[want] then
        for _, c in ipairs(T.order) do if not taken[c] then want = c; break end end
      end
      taken[want] = true
      storage.team[fname] = want
      force.custom_color = T.colours[want]
    end
  end
  -- (Cars already made take it too.)
  for _, s in pairs(game.surfaces) do
    for _, e in pairs(s.find_entities_filtered{type = "car"}) do teamcolour.paint(e) end
  end
end

-- A car its force's colour (the engine colours a car by its own or its driver's, never its force's).
function teamcolour.paint(e)
  if e and e.valid and e.type == "car" and e.force then e.color = e.force.color end
end

return teamcolour
