-- A log for the window (script-output/nauvis-command/dev.log): what the headless runs cannot see, written as it
-- happens. Every order input (its key, where, what was selected, what it became, what stood under the cursor) and every
-- hit on a derrick (by what, of which side, on what order, how much of what). The author plays; the log tells what
-- happened.
local registry = require("scripts.registry")

local devlog = {}

local FILE = "nauvis-command/dev.log"
local function write(s) helpers.write_file(FILE, string.format("[%d] %s\n", game.tick, s), true) end
devlog.write = write

function devlog.order(e, key, n, kind)
  local p = e.cursor_position
  local s = game.surfaces.nauvis
  local under = {}
  for _, en in pairs(s.find_entities_filtered{position = p, radius = 1}) do under[#under + 1] = en.name .. "(" .. en.force.name .. ")" end
  local tile = s.get_tile(p.x, p.y)
  write(string.format("ORDER %s at %.1f,%.1f: %s units, became %s; tile %s; under %s", key, p.x, p.y, tostring(n), tostring(kind),
    tile and tile.name or "?", #under > 0 and table.concat(under, " ") or "nothing"))
end

function devlog.on_damaged(e)
  local d = e.entity
  if not (d and d.valid and d.name == "ert-derrick") then return end
  local c = e.cause
  local what = "nothing (no cause)"
  if c and c.valid then
    local id = registry.id(c)
    local rec = id and registry.rec(id)
    local cmd = c.commandable and c.commandable.command
    local dis = c.commandable and c.commandable.distraction_command
    what = string.format("%s of %s, order %s, command %s, distraction %s", c.name, c.force.name,
      rec and rec.spec and rec.spec.kind or "-", cmd and serpent.line(cmd):sub(1, 160) or "-", dis and serpent.line(dis):sub(1, 160) or "-")
  end
  write(string.format("DERRICK HIT at %.0f,%.0f: %.1f %s by %s", d.position.x, d.position.y, e.final_damage_amount,
    e.damage_type and e.damage_type.name or "?", what))
end

return devlog
