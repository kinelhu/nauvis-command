-- Veterancy (shared.VETERANCY). A unit's kills are counted by the price of what it killed (a unit's or a building's,
-- shared.BUILD's); past a rank's share of its own price it is promoted: it deals more and takes less (an extra hit on
-- its target, a share of a hit on it given back), an elite heals, and its chevrons show over it, drawn again when the
-- fog swaps it into sight (never over a twin). A promotion: a line over it and a sound, for its own side.
--   rec.vet = {value (credits killed), rank (0, 1, 2), mark (a render object)}
local shared = require("shared")
local registry = require("scripts.registry")

local vet = {}

local V = shared.VETERANCY

local function price(base)
  local b = shared.BUILD[base]
  local p = b and shared.PRICE[b.price]
  return p and p.cost or 0
end
vet.price = price

local function mark(rec)
  local v = rec.vet
  if v.mark and v.mark.valid then v.mark.destroy() end
  v.mark = nil
  if v.rank > 0 and not rec.hidden and rec.e.valid then
    -- (Landing Party's place and size: at its outline's upper right, about a tile across; at half a tile it was lost on
    -- a tank's hull and gone at play zoom, its ranks film.)
    local b = rec.e.prototype.collision_box
    v.mark = rendering.draw_sprite{sprite = "ert-rank-" .. v.rank, target = {entity = rec.e, offset = {b.right_bottom.x + 0.35, b.left_top.y - 0.55}},
      surface = rec.e.surface, x_scale = 0.95, y_scale = 0.95, render_layer = "air-entity-info-icon"}
  end
end

local function promote(rec)
  local v = rec.vet
  local own = price(rec.base)
  if own <= 0 then return end
  while v.rank < #V.ranks and v.value >= V.ranks[v.rank + 1].at * own do
    v.rank = v.rank + 1
    mark(rec)
    if not rec.hidden then
      local e = rec.e
      rendering.draw_text{text = {"ert.promoted-" .. v.rank}, surface = e.surface, target = {entity = e, offset = {0, -2.6}},
        color = {1, 0.8, 0.2}, scale = 1.3, alignment = "center", time_to_live = 120, forces = {e.force}}
      for _, path in ipairs({"utility/new_objective"}) do
        if helpers.is_valid_sound_path(path) then e.surface.play_sound{path = path, position = e.position}; break end
      end
    end
    if vet.on_promoted then vet.on_promoted(rec) end
  end
end

-- A kill: its killer's tally, by what it killed.
function vet.on_died(e)
  local c = e.cause
  if not (c and c.valid) then return end
  local id = registry.id(c)
  local rec = id and registry.rec(id)
  if not (rec and rec.kind == "unit") then return end
  local vid = registry.id(e.entity)
  local vrec = vid and registry.rec(vid)
  local worth = vrec and price(vrec.base) or 0
  if worth <= 0 or e.entity.force == c.force then return end
  rec.vet = rec.vet or {value = 0, rank = 0}
  rec.vet.value = rec.vet.value + worth
  promote(rec)
  if vet.on_kill then vet.on_kill(rec) end
end

-- (A hit's damage by rank: scripts/modifiers.lua, with the side's upgrades.)

-- Each second: an elite's heal.
function vet.tick(tick, recs)
  if tick % 60 ~= 0 then return end
  for _, rec in ipairs(recs) do
    local v = rec.vet
    if v and v.rank > 0 and rec.e.valid then
      local heal = V.ranks[v.rank].heal
      if heal and rec.e.health and rec.e.health < rec.e.max_health then rec.e.health = rec.e.health + rec.e.max_health * heal end
    end
  end
end

-- A rank set outright (a test's or a mission's: a veteran squad at the start).
function vet.set(rec, rank)
  rec.vet = rec.vet or {value = 0, rank = 0}
  rec.vet.rank = rank
  rec.vet.value = math.max(rec.vet.value, rank > 0 and V.ranks[rank].at * price(rec.base) or 0)
  mark(rec)
end

-- A swap: its chevrons drawn again on the new entity (or not, while it hides).
function vet.on_swap(rec) if rec.vet then mark(rec) end end

return vet
