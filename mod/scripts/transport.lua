-- The half-track (the fun consult's item 3; the mechanics consult's item 10): a carrier of shared.TRANSPORT.seats
-- infantry. A right-click on one's own carrier with infantry selected sends them to it ("board"); within REACH they
-- go aboard: their records kept in the carrier's (rec.cargo), their entities gone. ALT + D with the carrier selected
-- sets them down round it, holding, with their health and rank. Killed, the carrier's passengers get out at
-- shared.TRANSPORT.survive of their health. Passengers count against the cap (production.headcount).
--   rec.cargo = {{base, health (a share), rank}} on the carrier.
local shared = require("shared")
local registry = require("scripts.registry")
local fog = require("scripts.fog")
local vet = require("scripts.veterancy")
local garrison = require("scripts.garrison")

local transport = {}
local T = shared.TRANSPORT
local REACH = 4.5   -- (from its middle: the men stop 2 from its edge, 3.7 off it, scenario transport)

function transport.is_carrier(rec) return rec and T.carriers[rec.base] ~= nil end
function transport.seats(rec) return T.carriers[rec.base] end
function transport.cargo(rec) return rec.cargo or {} end
function transport.can_ride(rec)
  local st = rec and shared.STATS[rec.base]
  return rec and rec.kind == "unit" and rec.mover ~= "car" and st and st.armour == "infantry" and not shared.AIR[rec.base]
end

-- Infantry sent to a carrier.
function transport.board(ids, carrier_id)
  local n = 0
  for _, id in ipairs(ids) do
    local _, rec = registry.get(id)
    if transport.can_ride(rec) then registry.order(id, {kind = "board", target = carrier_id}); n = n + 1 end
  end
  return n
end

-- Its passengers set down round it, holding; returns how many.
local function set_down(crec, share)
  local e = crec.e
  local s, p = e.surface, e.position
  local n = 0
  for i, c in ipairs(crec.cargo or {}) do
    local a = i * 2.399
    local at = s.find_non_colliding_position(c.base, {p.x + math.cos(a) * 2.5, p.y + math.sin(a) * 2.5}, 8, 0.5)
    if at then
      local u = s.create_entity{name = fog.born_as(e.force.name, c.base, at), position = at, force = e.force}
      if u then
        local id = registry.add(u)
        u.health = math.max(1, u.max_health * c.health * (share or 1))
        local _, rec = registry.get(id)
        if rec and c.rank and c.rank > 0 then vet.set(rec, c.rank) end
        registry.order(id, {kind = "hold"})
        n = n + 1
      end
    end
  end
  crec.cargo = {}
  return n
end
function transport.unload(carrier_id)
  local _, crec = registry.get(carrier_id)
  if not (crec and transport.is_carrier(crec) and crec.e.valid) then return 0 end
  return set_down(crec)
end

-- A carrier dying: its passengers out first, hurt.
function transport.on_died(e)
  local en = e.entity
  local id = en.valid and registry.id(en)
  local rec = id and registry.rec(id)
  if rec and rec.cargo and #rec.cargo > 0 then set_down(rec, T.survive) end
end

-- Each 15 ticks: those boarding and near enough go aboard; a carrier gone or full, they hold.
function transport.tick(tick)
  if tick % 15 ~= 7 then return end
  -- (Fire-out carriers: their passengers shoot from them, each his weapon, garrison.fire_from's.)
  for _, rec in ipairs(registry.each_car()) do
    if rec.cargo and #rec.cargo > 0 and T.fire_out[rec.base] and rec.e.valid then garrison.fire_from(rec.e, rec.cargo, tick, 0) end
  end
  for _, rec in ipairs(registry.each()) do
    local spec = rec.spec
    if spec and spec.kind == "board" then
      local ce, crec = registry.get(spec.target)
      if not (ce and crec and transport.is_carrier(crec)) or #(crec.cargo or {}) >= transport.seats(crec) then
        registry.order(rec.id, {kind = "hold"})
      else
        local p, q = rec.e.position, ce.position
        if (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 <= REACH * REACH then
          crec.cargo = crec.cargo or {}
          table.insert(crec.cargo, {base = rec.base, health = rec.e.health / rec.e.max_health, rank = rec.vet and rec.vet.rank or 0})
          local e = rec.e
          registry.forget_id(rec.id)
          e.destroy()
          if transport.on_boarded then transport.on_boarded(crec) end
        end
      end
    end
  end
end
transport.on_boarded = nil

-- Passengers aboard a side's carriers (the cap counts them).
function transport.riders(force)
  local n = 0
  for _, rec in ipairs(registry.each()) do
    if rec.cargo and rec.e.force.name == force then n = n + #rec.cargo end
  end
  return n
end

return transport
