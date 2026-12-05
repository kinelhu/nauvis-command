-- A man standing (shared.STAND; the author, 2026-12-03, of the infantry's own figures in the sandbox: a stopped soldier
-- froze on a run frame). The engine gives a unit no idle animation, and shows a unit that stops on whatever frame of
-- its run it stopped on. A man with a standing form (<name>-stand, prototypes/roster.lua: his standing picture for his
-- run) who holds, has arrived where he was sent, has no order, or is capturing (his capture counting: rec.capture; the
-- author, 2026-12-04, of the trailer), and has not moved for STILL ticks, is remade in it (not one
-- attacking or attack-moving: still while he fires, swapped each pause, he would churn) (registry.reform: same place, facing,
-- health and order); he is remade back as soon as he moves (a hold's distraction sends him at an enemy) or is given an
-- order that is not a hold (registry.order's hook). A man dug in, digging or getting up is digin.lua's.
-- Each swap re-aims whoever was ordered to attack him (registry.order: the order's target is his id, its entity new).
--   rec.still = {x, y, since}; rec.stood = {x, y} where he was set standing
local shared = require("shared")
local registry = require("scripts.registry")

local stand = {}
local ST = shared.STAND

local has = {}
local function standing_form(base)
  if has[base] == nil then has[base] = prototypes.entity[base .. ST.suffix] ~= nil end
  return has[base]
end

-- Whoever holds an order to attack this man given it again: its target his id, resolved to his new entity.
local function reaim(rec)
  for _, o in ipairs(registry.each()) do
    if o.spec and o.spec.kind == "attack" and o.spec.target == rec.id and o.id ~= rec.id then registry.order(o.id, o.spec) end
  end
end

-- registry.order's hook, chained before another's (digin.lua's): a standing man given anything but a hold walks again.
function stand.chain(next_hook)
  return function(rec, spec)
    if rec.form == ST.suffix and spec.kind ~= "hold" and spec.kind ~= "stop" then
      registry.reform(rec, nil)
      rec.still, rec.stood = nil, nil
      reaim(rec)
    end
    return next_hook and next_hook(rec, spec) or false
  end
end

function stand.tick(tick)
  if tick % ST.every ~= 5 then return end
  for _, rec in ipairs(registry.each()) do
    local e = rec.e
    if rec.kind == "unit" and e.valid and not rec.hidden and standing_form(rec.base) then
      local p = e.position
      local s = rec.still
      local moved = not s or math.abs(p.x - s.x) + math.abs(p.y - s.y) > ST.moved
      if moved then rec.still = {x = p.x, y = p.y, since = tick} end
      if rec.form == ST.suffix then
        local o = rec.stood or p
        if math.abs(p.x - o.x) + math.abs(p.y - o.y) > ST.walked then registry.reform(rec, nil); rec.stood = nil; reaim(rec) end
      -- (Not one fighting, his distraction an attack: swapped mid-fight, his attackers lost him a while, and a defender
      -- drone never got on to the bomb drone beside the shotgun hand it shot, scenario robots.)
      elseif rec.form == nil and not moved and not rec.dig and not rec.rise
        and not (e.commandable and e.commandable.distraction_command)
        and (not rec.spec or rec.spec.kind == "hold" or rec.spec.kind == "move" or (rec.spec.kind == "capture" and rec.capture and not (storage.off and storage.off.capstand)))
        and tick - rec.still.since >= ST.still then
        registry.reform(rec, ST.suffix)
        rec.stood = {x = p.x, y = p.y}
        reaim(rec)
      end
    end
  end
end

return stand
