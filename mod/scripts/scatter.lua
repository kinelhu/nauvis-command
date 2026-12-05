-- Infantry stepping out of a crusher's path (shared.SCATTER; the author, 2026-12-04, of the trailer; then, of a first
-- cut that ran them 4 to 6 tiles for 2.5 s). When a crusher kills a man (crush.lua), the men of his side in its path
-- (ahead of it, within `ahead` tiles along its heading and `lane` tiles either side of its line) step `min` to `max`
-- tiles aside at a run, square to its heading on the side each stands, a seeded distance, once a crusher each `every`
-- seconds. Arrived, or after `back` seconds, each takes up his own order again, whatever it was. Men beside or behind
-- it, and men dug in, are let be. AI and player men alike; while he steps, the AI's orders to him are refused
-- (own.lua), and the player's own word still wins.
--   storage.scatter = {by = {[crusher id] = tick}, men = {[id] = true}, n}; rec.scatter = {till, spec, kept}
local shared = require("shared")
local registry = require("scripts.registry")
local rng = require("scripts.rng")

local scatter = {}
local SC = shared.SCATTER

function scatter.init() storage.scatter = storage.scatter or {by = {}, men = {}, n = 0} end

local function infantry(rec) return rec and shared.STATS[rec.base] and shared.STATS[rec.base].armour == "infantry" end

-- A man of `force` crushed by crusher `by` (a valid entity) at `at`.
function scatter.from(by, force, at)
  if storage.off and storage.off.scatter then return end
  local s = storage.scatter
  local bid = registry.id(by)
  if not bid then return end
  local tick = game.tick
  if s.by[bid] and tick - s.by[bid] < SC.every * 60 then return end
  s.by[bid] = tick
  local c = by.position
  local o = by.orientation * 2 * math.pi
  local hx, hy = math.sin(o), -math.cos(o)
  local men = by.surface.find_entities_filtered{position = c, radius = SC.ahead + SC.lane, force = force, type = "unit"}
  local list = {}
  for _, e in pairs(men) do
    local id = registry.id(e)
    local rec = id and registry.rec(id)
    if rec and rec.kind == "unit" and infantry(rec) and rec.form ~= "-dug" and not rec.dig then
      local dx, dy = e.position.x - c.x, e.position.y - c.y
      local along, across = dx * hx + dy * hy, dx * -hy + dy * hx
      if along > -0.5 and along <= SC.ahead and math.abs(across) <= SC.lane then list[#list + 1] = {rec = rec, across = across} end
    end
  end
  -- (By id: the stream drawn in the same order each run.)
  table.sort(list, function(a, b) return a.rec.id < b.rec.id end)
  for _, m in ipairs(list) do
    local rec = m.rec
    local p = rec.e.position
    local side = m.across > 0.05 and 1 or m.across < -0.05 and -1 or (rng.float("scatter") < 0.5 and -1 or 1)
    local d = SC.min + rng.float("scatter") * (SC.max - SC.min)
    local kept = rec.scatter and rec.scatter.kept or rec.spec
    -- (A dash: the engine walks him to his spot at his own speed in short legs (orders.lua), his run facing the way he
    -- goes. A man close in front of a tank faster than he is goes under it all the same. Only onto a spot a man
    -- may stand on.)
    local to = rec.e.surface.find_non_colliding_position(rec.e.name, {x = p.x - hy * side * d, y = p.y + hx * side * d}, 0.6, 0.1)
    if to then
      local spec = {kind = "move", pos = {x = to.x, y = to.y}, radius = 0.3, dash = true}
      registry.order(rec.id, spec)
      -- (Set after the order: registry.order's hooks may remake the man, his record the same.)
      rec.scatter = {till = tick + math.floor(SC.back * 60), spec = spec, kept = kept, t0 = tick, from = {x = p.x, y = p.y}}
      s.men[rec.id] = true
      s.n = s.n + 1
    end
  end
end

-- Each 10 ticks: those whose step is over given back their order; one given another order meanwhile (the player's) let be.
function scatter.tick(tick)
  local s = storage.scatter
  if tick % 10 ~= 3 then return end
  for id in pairs(s.men) do
    local e, rec = registry.get(id)
    local sc = rec and rec.scatter
    if not (e and sc) then
      s.men[id] = nil
      if rec then rec.scatter = nil end
    elseif rec.spec ~= sc.spec then
      s.men[id], rec.scatter = nil, nil
    elseif tick >= sc.till or (e.position.x - sc.spec.pos.x) ^ 2 + (e.position.y - sc.spec.pos.y) ^ 2 <= 0.36 then
      -- (Stepped aside: his own order again, whatever it was; a hold holds where he now stands.)
      s.men[id], rec.scatter = nil, nil
      registry.order(id, sc.kept or {kind = "hold"})
    end
  end
  -- (A crusher's last scatter forgotten once it may scatter again.)
  for bid, t in pairs(s.by) do if tick - t >= SC.every * 60 then s.by[bid] = nil end end
end

return scatter
