-- Dig in (the fun consult's item 5: RA2's GI deploy; shared.DIG). A trooper or rocket trooper told to dig in holds, and
-- after DIG.setup s becomes its dug-in form ("-dug": more range, less damage taken, no moving; registry.reform),
-- sandbags round it (built up in stages while it digs, whole while it is dug in, gone when it gets up; the author,
-- 2026-12-04, of the beige ring drawn before). Any order but hold gets it up: its own form again at once, the order
-- held back DIG.rise s, then given. A crusher still kills it where it kneels (crush.lua takes infantry by armour).
--   rec.dig = {at (the tick it is dug in)} while digging; rec.form == "-dug" dug in; rec.rise = {at, spec} getting up;
--   rec.dig_ring = {stage, back, front}: the sandbags' two render objects (the back under the man, the front over his feet);
--   rec.dig_face: the way he faced as he began to dig, of 8 (north 0, clockwise): the horseshoe opens behind it, and stays
--   so while he turns to fire (an emplacement does not turn with its man).
local shared = require("shared")
local registry = require("scripts.registry")

local digin = {}
local D = shared.DIG

local STAGES = 4          -- a facing's frames in the sheet (eng_sandbags.py: 8 facings of 4 stages)
local function clear(rec)
  local r = rec.dig_ring
  if r then for _, o in pairs({r.back, r.front}) do if o and o.valid then o.destroy() end end end
  rec.dig_ring = nil
end
-- The sandbags a man should show now: none standing, a stage of three while he digs (by how far through the dig he
-- is), the whole ring dug in. Drawn again only when the stage changes or his entity did (a form's swap).
local function ring(rec)
  local stage
  if not rec.hidden and rec.e.valid then
    if rec.form == "-dug" then stage = STAGES
    elseif rec.dig then stage = math.min(STAGES - 1, 1 + math.floor((1 - (rec.dig.at - game.tick) / (D.setup * 60)) * (STAGES - 1))) end
  end
  local r = rec.dig_ring
  if r and r.stage == stage and r.back and r.back.valid then return end
  clear(rec)
  if not stage then return end
  local function part(name, layer)
    return rendering.draw_animation{animation = "ert-sandbags-" .. name, target = rec.e, surface = rec.e.surface, render_layer = layer,
      animation_speed = 0, animation_offset = (rec.dig_face or 4) * STAGES + stage - 1}
  end
  -- (The back under everything standing, the front over a man's feet and under a building's roof.)
  rec.dig_ring = {stage = stage, back = part("back", "lower-object"), front = part("front", "higher-object-under")}
end
digin.on_swap = ring

function digin.can(rec) return rec and rec.kind == "unit" and D.kinds[rec.base] and rec.e.valid end
function digin.dug(rec) return rec.form == "-dug" end

-- Begin digging in (it holds where it stands).
function digin.start(id)
  local _, rec = registry.get(id)
  if not digin.can(rec) or rec.form == "-dug" or rec.dig then return false end
  registry.order(id, {kind = "hold"})
  rec.dig = {at = game.tick + D.setup * 60}
  rec.dig_face = math.floor(rec.e.orientation * 8 + 0.5) % 8
  ring(rec)
  return true
end

-- Get up now (its own form), and give it spec after its rise (hold if none).
local function rise(rec, spec)
  rec.dig = nil
  registry.reform(rec, nil)
  ring(rec)
  rec.rise = {at = game.tick + D.rise * 60, spec = spec or {kind = "hold"}}
end
function digin.rise(id)
  local _, rec = registry.get(id)
  if rec and (rec.form == "-dug" or rec.dig) then rise(rec, nil); return true end
  return false
end

-- registry.order's hook: an order to a dug-in man (or one digging) but hold gets it up first.
function digin.before_order(rec, spec)
  if rec.rise and spec.kind ~= "hold" then rec.rise.spec = spec; return true end
  if rec.dig and spec.kind ~= "hold" then rec.dig = nil; ring(rec); return false end
  if rec.form == "-dug" and spec.kind ~= "hold" then rise(rec, spec); return true end
  return false
end

-- Each 10 ticks: those dug in by now; those up by now, their order given.
function digin.tick(tick)
  if tick % 10 ~= 3 then return end
  for _, rec in ipairs(registry.each()) do
    if rec.dig and tick >= rec.dig.at then
      rec.dig = nil
      if rec.spec and rec.spec.kind == "hold" then registry.reform(rec, "-dug") end
      ring(rec)
    elseif rec.dig then
      ring(rec)                    -- (its next stage)
    elseif rec.rise and tick >= rec.rise.at then
      local spec = rec.rise.spec
      rec.rise = nil
      registry.order(rec.id, spec)
    end
  end
end

-- A man's sandbags' stage now (a test's reading): 1 to 3 digging, 4 dug in, nil none.
function digin.bags(id)
  local _, rec = registry.get(id)
  local r = rec and rec.dig_ring
  return r and r.back and r.back.valid and r.front and r.front.valid and r.stage or nil
end

return digin
