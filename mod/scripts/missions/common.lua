-- What every mission's start does: its map laid by its tile_at on Nauvis (everything in the box cleared but the eye),
-- its starts placed, its triggers fired once each. A mission module (slice.lua, claim.lua) uses these.
local registry = require("scripts.registry")
local base = require("scripts.base")

local common = {}

function common.lay(tile_at, half)
  local s = game.surfaces.nauvis
  s.request_to_generate_chunks({0, 0}, math.ceil(half / 32) + 2)
  s.force_generate_chunk_requests()
  local area = {{-half - 32, -half - 32}, {half + 32, half + 32}}
  for _, e in pairs(s.find_entities_filtered{area = area}) do
    if e.valid and e.type ~= "character" and e.name ~= "ert-eye" then e.destroy() end
  end
  for x = -half - 32, half + 31, 64 do
    local tiles = {}
    for dx = 0, 63 do for y = -half - 32, half + 31 do
      tiles[#tiles + 1] = {name = tile_at(x + dx + 0.5, y + 0.5), position = {x + dx, y}}
    end end
    s.set_tiles(tiles, true, false)
  end
  s.destroy_decoratives{area = area}
end

function common.unit(name, pos, force, spec)
  local s = game.surfaces.nauvis
  local at = s.find_non_colliding_position(name, pos, 6, 0.5) or pos
  local e = s.create_entity{name = name, position = at, force = force}
  if not e then return nil end
  local id = registry.add(e)
  registry.order(id, spec or {kind = "hold"})
  return id
end

function common.building(name, pos, force) return (base.place(force, name, {x = pos[1] or pos.x, y = pos[2] or pos.y})) end

-- Triggers: {id, when (a function of the mission's state), act}, each fired once (storage.mission.fired[id]).
function common.triggers(list, m)
  m.fired = m.fired or {}
  for _, t in ipairs(list) do
    if not m.fired[t.id] and t.when(m) then
      m.fired[t.id] = game.tick
      t.act(m)
    end
  end
end

return common
