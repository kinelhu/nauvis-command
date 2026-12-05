-- A mission's beats (DESIGN.md, The campaign, redesigned after C&C's; docs/reviews/2026-12-01-campaign-study.md): the
-- primitives C&C's missions were made of, each a call a mission's trigger makes, each with its scenario (beats).
-- - timer: a countdown on the objectives panel, red in its last minute (shown and framed, never hidden: Overseer's
--   hidden timer and Red Alert's 10A to 10B carry are what players held against them).
-- - announce: an objective new or changed, visibly: EVA's line, a ring and a label on the map where it is, and "new"
--   beside it on the panel for NEW_FOR (Liability Elimination's unstated fail condition, Havoc's unstated target).
-- - reinforce: units driving in from the map's edge to a point, as the payout of a trigger (C&C's reinforcements were
--   rewards for actions: the flak killed, the reactor killed, the prisoners freed).
-- - sleep, wake: a side's AI asleep, its units standing, until a deadline, a unit of its enemy within a radius of a
--   point, or a hit on anything of its (Red Alert's Chronosphere base woke when the MCV deployed).
-- - last stand: with its producers gone, a side sells what is left and every unit charges a point (Red Alert 2's sell
--   and charge; Tiberian Dawn's finale rebuilt without end and Tiberian Sun's ended in a hunt for the last tank).
-- - pan: a player's camera to a point and back (the engine's cutscene controller), to show a reveal.
--   storage.beats = {timers = {[id] = {ends, label, started}}, asleep = {[force] = wake}, watch = {[force] = target},
--                    charged = {[force] = tick}, panning = {[player index] = cam}}
local shared = require("shared")
local registry = require("scripts.registry")
local base = require("scripts.base")
local production = require("scripts.production")
local upkeep = require("scripts.upkeep")
local eva = require("scripts.eva")

local beats = {}
local NEW_FOR = 10 * 60
local PING = 15 * 60

function beats.reset() storage.beats = {timers = {}, asleep = {}, watch = {}, charged = {}, panning = {}} end
local function B() if not storage.beats then beats.reset() end return storage.beats end

-- Timers ------------------------------------------------------------------------------------------------------------
function beats.timer(id, seconds, label)
  B().timers[id] = {ends = game.tick + math.floor(seconds * 60), label = label, started = game.tick}
end
-- Seconds left (0 once it has run out), or nil for no such timer.
function beats.left(id)
  local t = B().timers[id]
  if not t then return nil end
  return math.max(0, (t.ends - game.tick) / 60)
end
function beats.over(id) local l = beats.left(id); return l ~= nil and l <= 0 end
function beats.stop(id) B().timers[id] = nil end
function beats.add(id, seconds) local t = B().timers[id]; if t then t.ends = t.ends + math.floor(seconds * 60) end end
-- The objectives panel's lines for the timers (campaign.lua): {caption}, red in the last minute.
function beats.timer_lines()
  local out = {}
  for _, t in pairs(B().timers) do
    local s = math.max(0, math.ceil((t.ends - game.tick) / 60))
    local clock = string.format("%d:%02d", math.floor(s / 60), s % 60)
    out[#out + 1] = {started = t.started, caption = {"", t.label, "  ", s <= 60 and ("[color=255,90,70]" .. clock .. "[/color]") or clock}}
  end
  table.sort(out, function(a, b) return a.started < b.started end)
  return out
end

-- Objectives announced ------------------------------------------------------------------------------------------------
-- opts: line (an eva- key: EVA says it), pos (a ring and the label there, PING ticks), label (the map's text).
-- Returns the tick, for the objective's `since` (the panel marks it new for NEW_FOR).
function beats.announce(force, opts)
  if opts.line then eva.line(force, opts.line) end
  if opts.pos then
    local s = game.surfaces.nauvis
    rendering.draw_circle{color = {1, 0.85, 0.3}, radius = opts.radius or 12, width = 6, filled = false, target = opts.pos, surface = s,
      forces = {force}, time_to_live = PING, render_layer = "210"}
    if opts.label then
      rendering.draw_text{text = opts.label, target = {opts.pos.x, opts.pos.y - (opts.radius or 12) - 4}, surface = s, forces = {force},
        color = {1, 0.9, 0.5}, scale = 2, alignment = "center", time_to_live = PING, render_layer = "210"}
    end
  end
  return game.tick
end
function beats.is_new(since) return since ~= nil and game.tick - since < NEW_FOR end

-- Reinforcements -------------------------------------------------------------------------------------------------------
-- spec: from (a point by the map's edge), to (where they go), units = {{name, n}, ...}, line (an eva- key), radius.
-- Each set down where it fits in rows of three across its way at `from`, never behind it (a column laid back from the
-- map's edge set an engineer off the map, Squatter's Rights), and ordered to `to`. Returns their ids.
function beats.reinforce(force, spec)
  local s = game.surfaces.nauvis
  local ids = {}
  local dx, dy = spec.to.x - spec.from.x, spec.to.y - spec.from.y
  local dl = math.max(0.1, math.sqrt(dx * dx + dy * dy))
  local ux, uy = dx / dl, dy / dl
  local k = 0
  for _, u in ipairs(spec.units) do
    for _ = 1, (u[2] or 1) do
      local row, col = math.floor(k / 3), k % 3 - 1
      local p = {x = spec.from.x + ux * 3 * row + uy * col * 2.5, y = spec.from.y + uy * 3 * row - ux * col * 2.5}
      local at = s.find_non_colliding_position(u[1], p, 8, 0.5) or p
      local e = s.create_entity{name = u[1], position = at, force = force}
      if e then
        if e.type == "car" then e.orientation = (math.atan2(ux, -uy) / (2 * math.pi)) % 1 end
        local id = registry.add(e)
        registry.order(id, {kind = "move", pos = {x = spec.to.x + uy * (k % 3 - 1) * 2.5, y = spec.to.y - ux * (k % 3 - 1) * 2.5},
          radius = spec.radius or 3})
        ids[#ids + 1] = id
      end
      k = k + 1
    end
  end
  if spec.line then eva.line(force, spec.line) end
  return ids
end

-- Sleeping sides ------------------------------------------------------------------------------------------------------
-- wake: at (seconds from now), near = {pos, r} (any unit of `by` within r of pos), hit (true: any harm from `by`), by
-- (the enemy's force name).
function beats.sleep(force, wake)
  wake = wake or {}
  B().asleep[force] = {at = wake.at and (game.tick + math.floor(wake.at * 60)), near = wake.near, hit = wake.hit, by = wake.by, since = game.tick}
end
function beats.asleep(force) return storage.beats ~= nil and storage.beats.asleep[force] ~= nil end
beats.on_wake = nil   -- a mission's hook: function(force, why)
function beats.wake(force, why)
  local w = B().asleep[force]
  if not w then return end
  B().asleep[force] = nil
  B().woke = B().woke or {}
  B().woke[force] = {tick = game.tick, why = why}
  if beats.on_wake then beats.on_wake(force, why) end
end
function beats.woke(force) return storage.beats and storage.beats.woke and storage.beats.woke[force] end
-- (control.lua's on_entity_damaged: a hit by the side it watches for wakes it.)
function beats.on_damaged(ev)
  local en, c = ev.entity, ev.cause
  if not (storage.beats and en and en.valid) then return end
  local w = storage.beats.asleep[en.force.name]
  if w and w.hit and c and c.valid and (not w.by or c.force.name == w.by) then beats.wake(en.force.name, "hit") end
end

-- The last stand -------------------------------------------------------------------------------------------------------
-- Now: every building of the force sold (its headquarters and defences stand), every unit on an attack-move at target.
function beats.last_stand(force, target)
  if B().charged[force] then return end
  B().charged[force] = game.tick
  for _, b in ipairs(base.list(force)) do
    local spec = shared.BUILD[b.name]
    if spec and spec.tab ~= "defenses" then upkeep.sell(force, b.id) end
  end
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "unit" and rec.e.valid and rec.e.force.name == force then
      registry.order(rec.id, {kind = "attackmove", pos = {x = target.x, y = target.y}, radius = 4})
    end
  end
end
-- Watched: the last stand when the force can make no more units (none of its unit tabs open).
function beats.watch_last_stand(force, target) B().watch[force] = {x = target.x, y = target.y} end
local UNIT_TABS = {"infantry", "vehicles", "air"}
local function can_make(force)
  for _, tab in ipairs(UNIT_TABS) do if production.open(force, tab) then return true end end
  return false
end

-- Camera pans ----------------------------------------------------------------------------------------------------------
-- A player's view to pos (go seconds), held (hold), and back to where it was (back), by the engine's cutscene
-- controller; the commander's remote view given back when it ends (beats.on_cutscene_end). At pos the view is at
-- opts.zoom, else shared.PAN_ZOOM; the player's own zoom comes back with the view.
beats.give_back = nil   -- set by control.lua: function(player, cam) puts the player back in the remote view at cam
function beats.pan(p, pos, opts)
  opts = opts or {}
  -- (Its zoom kept and given back too: the view came back at the default zoom, the author, 2026-12-01.)
  local cam = {x = p.position.x, y = p.position.y, zoom = p.zoom}
  B().panning[p.index] = cam
  local ok = pcall(function()
    -- (Not from the remote view: there the cutscene never started, the controller stayed remote, uitest. From the god
    -- controller at the same place it runs; the remote view is given back at its end.)
    local zoom = p.zoom
    if p.controller_type == defines.controllers.remote then
      p.set_controller{type = defines.controllers.god}
      p.teleport(cam, game.surfaces.nauvis)
    end
    p.set_controller{type = defines.controllers.cutscene, start_position = cam, start_zoom = zoom,
      waypoints = {{position = {pos.x, pos.y}, transition_time = math.floor((opts.go or 1.5) * 60),
        time_to_wait = math.floor((opts.hold or 3) * 60), zoom = opts.zoom or shared.PAN_ZOOM}},
      final_transition_time = math.floor((opts.back or 1.5) * 60)}
  end)
  if not ok then B().panning[p.index] = nil end
  -- (Not started all the same: the view given back now, not left in the god controller.)
  if ok and p.controller_type ~= defines.controllers.cutscene then
    B().panning[p.index] = nil
    if beats.give_back then beats.give_back(p, cam) end
    return false
  end
  return ok
end
function beats.on_cutscene_end(ev)
  local cam = storage.beats and storage.beats.panning[ev.player_index]
  if not cam then return end
  storage.beats.panning[ev.player_index] = nil
  local p = game.get_player(ev.player_index)
  if p and beats.give_back then beats.give_back(p, cam) end
end

-- Each second: the sleeping sides' wake conditions, the watched last stands.
function beats.tick(tick)
  if tick % 60 ~= 29 or not storage.beats then return end
  local b = storage.beats
  for force, w in pairs(b.asleep) do
    if w.at and tick >= w.at then beats.wake(force, "time")
    elseif w.near and w.by then
      local p, r = w.near[1] or w.near.pos, w.near[2] or w.near.r
      for _, rec in ipairs(registry.each()) do
        if rec.e.valid and rec.e.force.name == w.by and rec.kind == "unit" then
          local q = rec.e.position
          if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 <= r * r then beats.wake(force, "near"); break end
        end
      end
    end
  end
  for force, target in pairs(b.watch) do
    if not b.charged[force] and not can_make(force) then beats.last_stand(force, target) end
  end
end

return beats
