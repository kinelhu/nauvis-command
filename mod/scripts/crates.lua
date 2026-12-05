-- The crate (the fun consult's "after the five"): a loaded ore truck killed on its way to its refinery drops a crate of
-- shared.CRATE.share of its trip's pay where it died; the first unit of any side to come within shared.CRATE.reach takes it,
-- its credits to that side's ledger ("crates"). Unclaimed, it goes after shared.CRATE.lasts seconds. A raid on a loaded
-- truck pays the raider who stays for the crate, and the owner who sends a unit to it gets half the trip back.
--   storage.crates = {{e = the crate entity, worth, gone = the tick it goes}}
local shared = require("shared")
local registry = require("scripts.registry")
local ledger = require("scripts.ledger")
local rules = require("scripts.rules")

local crates = {}
local C = shared.CRATE

-- A death: a truck's load. (A vehicle's salvage crate, GLA's, removed 2026-12-01: the author.)
function crates.on_died(e)
  -- (A skirmish's rules may keep the crates out: the setup screen's switch, scripts/rules.lua.)
  if not rules.on("crates") then return end
  local en = e.entity
  if not (en.valid and shared.HARVESTERS[en.name:gsub("%-hid$", "")]) then return end
  local id = registry.id(en)
  local rec = id and registry.rec(id)
  local h = rec and rec.harvest
  -- (Any load it carries, its crate that load's share: since 2026-12-05 a load grows as it stands on ore and is kept when
  -- the harvester is ordered away.)
  if not (h and (h.worth or 0) > 0) then return end
  local s = en.surface
  -- (Beside the wreck, not on it: on it, the shots' crate read as part of the hulk.)
  local p = en.position
  local at = s.find_non_colliding_position("wooden-chest", {p.x + 1.6, p.y + 0.6}, 4, 0.5) or {p.x + 1.6, p.y + 0.6}
  local c = s.create_entity{name = "ert-crate", position = at, force = "neutral"}
  if not c then return end
  storage.crates = storage.crates or {}
  table.insert(storage.crates, {e = c, worth = math.floor(shared.TRUCK.pays * C.share * h.worth + 0.5), gone = game.tick + C.lasts * 60})
end

-- A crate put down at a point (the supply drop, a favour): WORTH credits to the first unit of any side by it, gone
-- after LASTS seconds. Returns it, or nil where nothing fits.
function crates.drop(pos, worth, lasts)
  local s = game.surfaces.nauvis
  local at = s.find_non_colliding_position("wooden-chest", pos, 4, 0.5)
  local c = at and s.create_entity{name = "ert-crate", position = at, force = "neutral"}
  if not c then return nil end
  storage.crates = storage.crates or {}
  table.insert(storage.crates, {e = c, worth = worth, gone = game.tick + lasts * 60})
  return c
end

-- Each 20 ticks: a unit by a crate takes it.
function crates.tick(tick)
  if tick % 20 ~= 11 then return end
  if not storage.crates then return end
  local keep = {}
  for _, k in ipairs(storage.crates) do
    local c = k.e
    if c.valid and tick < k.gone then
      local by
      for _, u in ipairs(c.surface.find_entities_filtered{position = c.position, radius = C.reach, type = {"unit", "car"}}) do
        local f = u.force.name
        if f ~= "neutral" and f ~= "enemy" and registry.id(u) then by = f; break end
      end
      if by then
        ledger.add(by, k.worth, "crates")
        rendering.draw_text{text = "+" .. k.worth, surface = c.surface, target = {c.position.x, c.position.y - 1},
          color = {1, 0.85, 0.3}, scale = 1.4, alignment = "center", time_to_live = 120, forces = {by}}
        storage.crates_taken = (storage.crates_taken or 0) + 1
        c.destroy()
      else
        keep[#keep + 1] = k
      end
    elseif c.valid then
      c.destroy()
    end
  end
  storage.crates = keep
end

return crates
