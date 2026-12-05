-- Holes (Generals' GLA; the roster consult): a Grubstake building destroyed leaves a hole of its side's where it stood;
-- the hole rebuilds it, whole and free, after shared.HOLES.rebuild seconds, unless the enemy destroys the hole first
-- (a military target, shared.HOLES.health). Its fences and power shacks leave none (`skip`). The hole's rebuild comes
-- before its AI's own (shared.AI.rebuild_wait, at full price): the AI's slot then finds its building back.
--   storage.holes = {{e = the hole, force, name, pos, at = the tick it rebuilds}}
local shared = require("shared")
local registry = require("scripts.registry")
local base = require("scripts.base")

local holes = {}
local H = shared.HOLES

local function grubstake(force) return storage.faction and storage.faction[force] == "grubstake" end

function holes.on_died(ev)
  local en = ev.entity
  if not (en.valid and grubstake(en.force.name)) then return end
  local id = registry.id(en)
  local rec = id and registry.rec(id)
  if not (rec and rec.kind == "building") then return end
  local name = rec.base
  local spec = shared.BUILD[name]
  if not spec or H.skip[name] then return end
  local p = en.position
  -- (Its own rubble where rendered: ert-hole-<name>.)
  local hn = prototypes.entity["ert-hole-" .. name] and ("ert-hole-" .. name) or "ert-hole"
  local h = en.surface.create_entity{name = hn, position = p, force = en.force}
  if not h then return end
  storage.holes = storage.holes or {}
  local k = {e = h, force = en.force.name, name = name, pos = {x = p.x, y = p.y}, at = game.tick + H.rebuild * 60, from = game.tick}
  holes.draw(k)
  table.insert(storage.holes, k)
  if holes.on_hole then holes.on_hole(en.force.name, name, p) end
end
holes.on_hole = nil

-- Its countdown, seen by every side (Generals' holes show theirs: the author read one as a building that spawned a
-- second when it died, 2026-12-01): a bar across its foot filling in Grubstake's ochre as the rebuild comes, and the
-- seconds left under it, each second (holes.tick).
local BAR_H = 0.22
function holes.draw(k)
  local h = k.e
  if not h.valid then return end
  local b = h.prototype.selection_box
  local w = (b.right_bottom.x - b.left_top.x) * 0.7
  local y = b.right_bottom.y - 0.7
  k.w, k.y = w, y
  k.bg = rendering.draw_rectangle{color = {0, 0, 0, 0.75}, filled = true, surface = h.surface,
    left_top = {entity = h, offset = {-w / 2 - 0.05, y - 0.05}}, right_bottom = {entity = h, offset = {w / 2 + 0.05, y + BAR_H + 0.05}}}
  k.fg = rendering.draw_rectangle{color = {0.85, 0.6, 0.15, 0.95}, filled = true, surface = h.surface,
    left_top = {entity = h, offset = {-w / 2, y}}, right_bottom = {entity = h, offset = {-w / 2, y + BAR_H}}}
  k.label = rendering.draw_text{text = "", surface = h.surface, target = {entity = h, offset = {0, y + BAR_H + 0.1}},
    color = {0.95, 0.85, 0.6}, scale = 1.1, alignment = "center", scale_with_zoom = false}
  holes.update(k, game.tick)
end
function holes.update(k, tick)
  if not (k.fg and k.fg.valid and k.label and k.label.valid) then return end
  local share = math.max(0, math.min(1, (tick - (k.from or tick)) / math.max(1, k.at - (k.from or tick))))
  k.fg.right_bottom = {entity = k.e, offset = {-k.w / 2 + k.w * share, k.y + BAR_H}}
  k.label.text = {"ert.hole-rebuilds", math.max(0, math.ceil((k.at - tick) / 60))}
end

-- Each second: a hole whose time has come rebuilds its building (where it still fits); a destroyed one is dropped.
function holes.tick(tick)
  if tick % 60 ~= 41 or not storage.holes then return end
  local keep = {}
  for _, k in ipairs(storage.holes) do
    if not k.e.valid then
      -- (Destroyed: no rebuild.)
    elseif tick >= k.at then
      k.e.destroy()
      -- (Where it still fits: the ground's own check, not the build reach's; GLA's holes rebuild alone.)
      if game.surfaces.nauvis.can_place_entity{name = k.name, position = k.pos, force = k.force} then base.place(k.force, k.name, k.pos) end
      storage.holes_rebuilt = (storage.holes_rebuilt or 0) + 1
    else
      holes.update(k, tick)
      keep[#keep + 1] = k
    end
  end
  storage.holes = keep
end

return holes
