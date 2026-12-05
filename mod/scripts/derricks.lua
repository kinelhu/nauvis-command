-- Derricks (DESIGN.md, Economy): neutral structures an engineer captures by standing within shared.CAPTURE.reach of one
-- for shared.CAPTURE.time seconds. A held derrick pays its force shared.DERRICK.income a second into the ledger; a
-- destroyed one comes back neutral after shared.DERRICK.respawn seconds. What the player sees of an owner is what it
-- last saw: its ring under the derrick is redrawn only while the derrick stands in the player's sight.
--   storage.derricks = {list = {[n] = d}, of = {[registry id] = n}, hands = changes of owner}
--   d = {n, pos, id (registry id or nil while dead), owner (force name or nil), dead_at, ring (render object), seen}
--   a capturer's progress: rec.capture = {n, since}
--   its pay shown (shared.PAY_TEXT): d.paid, credits since the last shown; storage.derricks.texts = {{obj, born, pos}},
--   storage.derricks.shown = {n, last = {n, text, force, tick}}
local shared = require("shared")
local registry = require("scripts.registry")
local blockers = require("scripts.blockers")
local ledger = require("scripts.ledger")
local sight = require("scripts.sight")

local derricks = {}
local progress

local PLAYER = "player"
local COLOUR = {mine = {0.3, 0.9, 0.35, 0.8}, theirs = {1, 0.3, 0.25, 0.8}, none = {0.7, 0.7, 0.7, 0.6}}

function derricks.init() storage.derricks = storage.derricks or {list = {}, of = {}, hands = 0} end

local function create(d)
  local kind = shared.CAPTURABLE[d.kind or "derrick"]
  local e = game.surfaces.nauvis.create_entity{name = kind.entity, position = d.pos, force = "neutral",
    create_build_effect_smoke = false}
  if not e then return false end
  blockers.add(e)
  d.id = registry.add(e)
  d.owner, d.dead_at = nil, nil
  -- Its horsehead, still until someone holds it (a derrick's alone).
  if (d.kind or "derrick") == "derrick" then
    d.head = rendering.draw_animation{animation = "ert-derrick-horsehead", target = e, surface = e.surface,
      render_layer = "higher-object-under", animation_speed = 0}
  end
  storage.derricks.of[d.id] = d.n
  return true
end

function derricks.add(pos, kind)
  local s = storage.derricks
  local d = {n = #s.list + 1, pos = {x = pos.x or pos[1], y = pos.y or pos[2]}, kind = kind or "derrick"}
  s.list[d.n] = d
  create(d)
  return d.n
end

-- The derrick at a registry id, or the one standing within r tiles of pos.
function derricks.of_id(id) local n = storage.derricks.of[id]; return n and storage.derricks.list[n] end
function derricks.near(pos, r)
  for _, d in ipairs(storage.derricks.list) do
    if d.id and (d.pos.x - pos.x) ^ 2 + (d.pos.y - pos.y) ^ 2 <= r * r then return d end
  end
end

-- d.seen: what the player last saw of it, "none" (neutral), "dead" or the owner's force name.
local function ring(d)
  if d.ring and d.ring.valid then d.ring.destroy() end
  d.ring = nil
  if d.seen == "dead" then return end
  local c = d.seen == "none" and COLOUR.none or (d.seen == PLAYER and COLOUR.mine or COLOUR.theirs)
  d.ring = rendering.draw_circle{color = c, radius = 2.2, width = 3, filled = false, target = d.pos, surface = game.surfaces.nauvis,
    forces = {PLAYER}, draw_on_ground = true}
end

-- A capture's progress, a ring filling round it for the two sides (nil: gone).
progress = function(d, share, by)
  if d.arc and d.arc.valid then d.arc.destroy() end
  d.arc = nil
  -- (Its capture as flags.lua reads it: who, how far, when last.)
  d.cap = share and {by = by, share = math.min(1, share), tick = game.tick} or nil
  if not share then return end
  local forces = {by}
  if d.owner then forces[#forces + 1] = d.owner end
  d.arc = rendering.draw_arc{color = {1, 0.8, 0.2, 0.9}, min_radius = 2.4, max_radius = 2.8, start_angle = -math.pi / 2,
    angle = 2 * math.pi * math.min(1, share), target = d.pos, surface = game.surfaces.nauvis, forces = forces, draw_on_ground = true,
    time_to_live = 20}
end

-- (A derrick's pump, 600 for 10 a second, went 2026-12-05: the author.)

-- Its pay over the last PAY_TEXT.every seconds, "+N" in gold over it, for its holder's side alone (the author,
-- 2026-12-04). It rises and fades (derricks.pay_tick).
local PT = shared.PAY_TEXT
local function show_pay(d, amount)
  if storage.off and storage.off.paytext then return end
  local s = storage.derricks
  local text = "+" .. math.floor(amount + 0.5)
  local pos = {x = d.pos.x, y = d.pos.y - PT.height}
  local c = PT.colour
  local obj = rendering.draw_text{text = text, surface = game.surfaces.nauvis, target = pos, color = {c[1], c[2], c[3], 1},
    scale = PT.scale, font = "default-bold", alignment = "center", vertical_alignment = "middle", forces = {d.owner},
    -- (Sized to the world, as the derrick is: at a fixed screen size it was a speck zoomed in, the trailer's capture.)
    time_to_live = PT.life, scale_with_zoom = true}
  s.texts = s.texts or {}
  s.texts[#s.texts + 1] = {obj = obj, born = game.tick, pos = pos}
  s.shown = s.shown or {n = 0}
  s.shown.n = s.shown.n + 1
  s.shown.last = {n = d.n, text = text, force = d.owner, tick = game.tick}
end

-- Each 2 ticks: the pay shown rising and fading out.
function derricks.pay_tick(tick)
  local l = storage.derricks.texts
  if not (l and #l > 0) or tick % 2 ~= 0 then return end
  local c = PT.colour
  for i = #l, 1, -1 do
    local x = l[i]
    local age = tick - x.born
    if not x.obj.valid or age >= PT.life then
      if x.obj.valid then x.obj.destroy() end
      table.remove(l, i)
    else
      local f = age / PT.life
      x.obj.target = {x = x.pos.x, y = x.pos.y - PT.rise * f}
      -- (Full for its first half, then out.)
      local a = f < 0.5 and 1 or 1 - (f - 0.5) * 2
      x.obj.color = {c[1] * a, c[2] * a, c[3] * a, a}
    end
  end
end

-- Who holds it is the script's alone: the entity stays on the neutral force, so no unit of any side takes it for an
-- enemy. (Held, it was on its holder's force, and units with nothing left to fight turned on it: the author,
-- 2026-11-27, twice.) It is shot only when ordered (command.lua: a right-click on an enemy's derrick with no engineer
-- selected).
local function set_owner(d, force)
  local e = registry.get(d.id)
  if not e then return end
  local was = d.owner
  d.owner = force
  if was ~= force then d.paid = nil end
  if was ~= force and derricks.on_owner then derricks.on_owner(d, was, force) end
  if d.head and d.head.valid then d.head.animation_speed = force and 1 or 0 end
  -- (An observation post sees for its holder: its entity's force is the holder's, so the sight module stamps for it.)
  local kind = shared.CAPTURABLE[d.kind or "derrick"]
  if kind.sight then
    e.force = force or "neutral"
    local _, rec = registry.get(d.id)
    if rec then rec.sight = force and shared.SIGHT[kind.sight] or nil end
  end
  if was ~= force and force then storage.derricks.hands = storage.derricks.hands + 1 end
  for _, p in pairs(game.connected_players) do
    if force == PLAYER then p.create_local_flying_text{text = {"ert.captured"}, position = d.pos}
    elseif was == PLAYER then p.create_local_flying_text{text = {"ert.capture-lost"}, position = d.pos} end
  end
end
derricks.set_owner = set_owner

-- Each 10 ticks: captures in progress; each second: income and respawns.
function derricks.tick(tick, recs)
  local s = storage.derricks
  if tick % 10 == 0 then
    for _, rec in ipairs(recs) do
      local spec = rec.spec
      if spec and spec.kind == "capture" and shared.CAPTURERS[rec.base] and rec.e.valid and not derricks.of_id(spec.target) then
        derricks.take_building(rec, tick)
      elseif spec and spec.kind == "capture" and shared.CAPTURERS[rec.base] and rec.e.valid then
        local d = derricks.of_id(spec.target)
        local name = rec.e.force.name
        if not (d and d.id == spec.target and registry.get(d.id)) or d.owner == name then
          rec.capture = nil
          if d and d.owner == name then registry.order(rec.id, {kind = "hold"}) end
        else
          -- (From its edge, as the walk to it: orders.lua stops a capturer at its edge and the reach.)
          local p = rec.e.position
          local e = registry.get(d.id)
          local cb = e.prototype.collision_box
          local reach = math.max(cb.right_bottom.x, cb.right_bottom.y) + shared.CAPTURE.reach
          local near = (p.x - d.pos.x) ^ 2 + (p.y - d.pos.y) ^ 2 <= reach * reach
          if not near then
            rec.capture = nil
          elseif not (rec.capture and rec.capture.n == d.n) then
            rec.capture = {n = d.n, since = tick}
            -- (A held derrick: its holder warned, once a capture; C&C's alarm.)
            if d.owner and derricks.on_alarm then derricks.on_alarm(d, name) end
          else
            local need = (d.owner and shared.CAPTURE.held_time or shared.CAPTURE.time) * 60
            progress(d, (tick - rec.capture.since) / need, name)
            if tick - rec.capture.since >= need then
              set_owner(d, name)
              rec.capture = nil
              progress(d, nil)
              -- (Used up, C&C's rule: the author, 2026-11-30. A capture is a unit spent; one walked the map taking
              -- every derrick.)
              if shared.CAPTURE.consumed then
                local e = rec.e
                registry.forget_id(rec.id)
                if e and e.valid then e.destroy() end
              else
                registry.order(rec.id, {kind = "hold"})
              end
            end
          end
        end
      else
        rec.capture = nil
      end
    end
  end
  if tick % 60 ~= 0 then return end
  for _, d in ipairs(s.list) do
    if d.id and not registry.get(d.id) then
      s.of[d.id] = nil
      d.id, d.owner, d.dead_at = nil, nil, tick
    end
    if not d.id and d.dead_at and tick - d.dead_at >= shared.DERRICK.respawn * 60 then create(d) end
    local kind = shared.CAPTURABLE[d.kind or "derrick"]
    if d.owner and kind.income > 0 then
      local pay = kind.income
      ledger.add(d.owner, pay, "derricks")
      d.paid = (d.paid or 0) + pay
      -- (Each site on its own second of the interval, by its number, so the map's sites do not all show at once.)
      if (math.floor(tick / 60) + d.n) % PT.every == 0 then show_pay(d, d.paid); d.paid = 0 end
    end
    -- A repair yard: its holder's vehicles near it mend.
    if d.owner and kind.repair and d.id then
      for _, v in ipairs(game.surfaces.nauvis.find_entities_filtered{position = d.pos, radius = kind.repair.radius, force = d.owner, type = "car"}) do
        if v.health and v.health < v.max_health then v.health = math.min(v.max_health, v.health + kind.repair.hp) end
      end
    end
    -- What the player knows of it: its state while in sight, the last seen otherwise.
    if sight.visible(PLAYER, d.pos.x, d.pos.y) then
      local now = d.id and (d.owner or "none") or "dead"
      if now ~= d.seen then d.seen = now; ring(d) end
    elseif not d.seen then
      d.seen = "none"; ring(d)
    end
  end
end

-- An engineer taking an enemy building (shared.TAKES_BUILDINGS): within reach of its edge for
-- shared.CAPTURE.building_time seconds, the building is its side's and the engineer is used up (C&C's). Not a turret,
-- not a headquarters.
function derricks.take_building(rec, tick)
  local b, brec = registry.get(rec.spec.target)
  local ok = b and shared.TAKES_BUILDINGS[rec.base] and brec.kind == "building" and b.force ~= rec.e.force
    and b.type ~= "ammo-turret" and not shared.HEADQUARTERS[brec.base]
  if not ok then rec.capture = nil; registry.order(rec.id, {kind = "hold"}); return end
  local cb = b.prototype.collision_box
  local edge = math.max(cb.right_bottom.x, cb.right_bottom.y) + shared.CAPTURE.reach
  local p, q = rec.e.position, b.position
  if math.abs(p.x - q.x) > edge or math.abs(p.y - q.y) > edge then rec.capture = nil; return end
  if not (rec.capture and rec.capture.building == brec.id) then rec.capture = {building = brec.id, since = tick}; return end
  if tick - rec.capture.since < shared.CAPTURE.building_time * 60 then return end
  local old, new = b.force.name, rec.e.force.name
  b.force = new
  storage.base[old][brec.id] = nil
  storage.base[new] = storage.base[new] or {}
  storage.base[new][brec.id] = brec.base
  storage.derricks.taken = (storage.derricks.taken or 0) + 1
  for _, pl in pairs(game.connected_players) do
    if pl.force.name == new then pl.create_local_flying_text{text = {"ert.taken"}, position = q} end
  end
  local id = rec.id
  rec.e.destroy()
  registry.forget_id(id)
end

-- What the HUD shows: how many the force holds, and their pay a minute.
function derricks.held(force)
  local n = 0
  local pay = 0
  for _, d in ipairs(storage.derricks.list) do
    if d.id and d.owner == force then
      if (d.kind or "derrick") == "derrick" then n = n + 1 end
      pay = pay + shared.CAPTURABLE[d.kind or "derrick"].income
    end
  end
  return n, pay * 60
end

return derricks
