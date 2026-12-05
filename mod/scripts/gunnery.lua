-- A car's guns (shared.MOVER: vehicles driven by script fire by script; a driverless car's own guns never do). Its
-- turret turned toward its target at its mover's `turret` a tick, apart from its hull; on target and its cooldown over,
-- its round fired from the muzzle: the unit's own projectile (`<name>-shot`, roster.lua), the same damage as the unit's
-- (scenario gunnery: 968 to 968 in 30 s), with a flash and its warhead's sound.
--   Its target, chosen each PICK ticks: an attack order's target while in range; else the enemy in range its warhead
--   does most against, units before buildings, nearer first, the one it had kept while it stays in range.
--   rec.gun = {target (an entity), next (tick it may fire)}
local shared = require("shared")
local registry = require("scripts.registry")
local relief = require("scripts.missions.relief")
local sight = require("scripts.sight")

local upgrades = require("scripts.upgrades")

local gunnery = {}

local PICK, ON = 15, 0.012

local function stats(rec) return shared.STATS[rec.base] end

local function enemies_of(force)
  local out = {}
  -- (Never the neutral force: its derricks and sites read as enemies and were shot down, 2026-11-30.)
  for _, f in pairs(game.forces) do if f ~= force and f.name ~= "neutral" and force.is_enemy(f) then out[#out + 1] = f end end
  return out
end

local function armour_of(e)
  local id = registry.id(e)
  local rec = id and registry.rec(id)
  local st = rec and shared.STATS[rec.base]
  return st and st.armour, rec
end

-- Half a box's longest side: ranges run edge to edge, as the engine's units' do (bounding-box-to-bounding-box; a
-- dozer's 1.5 could not be met from centre to centre by two bodies).
local function half(e)
  local b = e.prototype.collision_box
  return math.max(b.right_bottom.x - b.left_top.x, b.right_bottom.y - b.left_top.y) / 2
end
local function in_range(e, t, range)
  local d = math.sqrt((t.position.x - e.position.x) ^ 2 + (t.position.y - e.position.y) ^ 2)
  return d - half(e) - half(t) <= range, d
end

-- Its reach at a target: its range, and shared.HIGH_GROUND.range more from high ground at a target below that its side
-- sees (the author's pick: high ground a range bonus).
local function high(p) return relief.height_at(p.x, p.y) == 1 end
local function reach(e, st, t)
  if high(e.position) and not high(t.position) and sight.visible(e.force.name, t.position.x, t.position.y) then
    return st.range + shared.HIGH_GROUND.range
  end
  return st.range
end
gunnery.reach = reach

local function pick(rec, st)
  local e = rec.e
  local spec = rec.spec
  if spec and spec.kind == "attack" and (spec.target or spec.entity) then
    local t = registry.target(spec)
    if t and in_range(e, t, reach(e, st, t)) then return t end
  end
  local g = rec.gun
  local keep = g and g.target and g.target.valid and g.target.health and g.target.health > 0
    and in_range(e, g.target, reach(e, st, g.target)) and g.target
  if keep then return keep end
  local by = shared.WARHEAD[st.warhead] or {}
  local best, score
  for _, t in pairs(e.surface.find_entities_filtered{position = e.position, radius = st.range + shared.HIGH_GROUND.range + half(e) + 3, force = enemies_of(e.force)}) do
    if t.valid and t.health and t.is_entity_with_health then
      local armour, trec = armour_of(t)
      local ok, d = in_range(e, t, reach(e, st, t))
      -- (Never within a lobber's minimum range.)
      if ok and st.min_range and in_range(e, t, st.min_range) then ok = false end
      -- (A ground-only gun does not take a flier: the air rule.)
      if trec and shared.GROUND_ONLY[rec.base] and shared.AIR[trec.base] then ok = false end
      if trec and ok then
        local sc = (by[armour] or 0.5) * (trec.kind == "unit" and 2 or 1) - d * 0.01
        -- (An anti-air gun takes a flier first.)
        if st.ground_share and shared.AIR[trec.base] then sc = sc + 10 end
        if not score or sc > score then best, score = t, sc end
      end
    end
  end
  return best
end

-- Lightning (the tesla tank's and the tesla coil's): a bolt from `from` to its target, then `chain.jumps` jumps to the
-- nearest enemy within `chain.reach` of the last one hit, each `chain.share` of the one before; fliers skipped.
-- (The jumps first, the target's hit last: the hit can kill it, as Space Age's tesla turret orders it.)
function gunnery.chain(e, st, t, from_pos, hidden)
  local s = e.surface
  if not hidden then s.create_entity{name = "ert-tesla-bolt", position = from_pos, source_position = from_pos, target = t, duration = 30} end
  local hit, from, dmg = {[t.unit_number or 0] = true}, t, st.damage
  local cap = upgrades.unique(e.force.name, "capacitors")
  for _ = 1, st.chain.jumps + (cap and cap.chain_jumps or 0) do
    dmg = dmg * st.chain.share
    local fp, near, nd = from.position, nil, nil
    for _, x in pairs(s.find_entities_filtered{position = fp, radius = st.chain.reach, force = enemies_of(e.force)}) do
      if x.valid and x.is_entity_with_health and x.health and not hit[x.unit_number or 0] then
        local _, xrec = armour_of(x)
        if xrec and not shared.AIR[xrec.base] then
          local d = (x.position.x - fp.x) ^ 2 + (x.position.y - fp.y) ^ 2
          if not nd or d < nd then near, nd = x, d end
        end
      end
    end
    if not near then break end
    hit[near.unit_number or 0] = true
    if not hidden then s.create_entity{name = "ert-tesla-bolt", position = fp, source_position = fp, target = near, duration = 30} end
    local np = near.position
    near.damage(dmg, e.force, "ert-" .. st.warhead, e)
    from = near.valid and near or {position = np}
  end
  if t.valid then t.damage(st.damage, e.force, "ert-" .. st.warhead, e) end
end

local function fire(rec, st, t)
  local e = rec.e
  local s = e.surface
  local p = e.position
  -- (A lobber's shell at where its target stands now, in the air st.flight s: a target that moves is missed.)
  if st.lob then
    local q = t.position
    local d = math.sqrt((q.x - p.x) ^ 2 + (q.y - p.y) ^ 2)
    if not rec.hidden and helpers.is_valid_sound_path("ert-fire-he") then s.play_sound{path = "ert-fire-he", position = p} end
    -- (Lobbed, its stream, <name>-lob, where there is one: the shell in an arc. Else the old flat shell.)
    local lobbed = rec.base .. "-lob"
    if prototypes.entity[lobbed] then
      s.create_entity{name = lobbed, position = p, source_position = p, target_position = {x = q.x, y = q.y}, source = e, force = e.force}
      return
    end
    local shell = prototypes.entity[rec.base .. "-shell"] and (rec.base .. "-shell") or "ert-mortar-shell"
    s.create_entity{name = shell, position = p, target = {x = q.x, y = q.y}, source = e, force = e.force,
      speed = math.max(0.05, d / (st.flight * 60))}
    return
  end
  -- (A car's muzzle at its turret's end; a man's half a tile toward his target.)
  local muzzle
  if rec.mover == "car" then
    local o = (e.orientation + e.relative_turret_orientation) * 2 * math.pi
    muzzle = {x = p.x + math.sin(o) * 2, y = p.y - math.cos(o) * 2}
  else
    local q = t.position
    local dl = math.max(0.1, math.sqrt((q.x - p.x) ^ 2 + (q.y - p.y) ^ 2))
    muzzle = {x = p.x + (q.x - p.x) / dl * 0.5, y = p.y + (q.y - p.y) / dl * 0.5}
  end
  -- (The flash and the sound first: an instant shot can kill its target, and the flash, aimed at it, then failed on
  -- a dead entity, scenario pact.)
  if not rec.hidden then
    s.create_entity{name = "explosion-gunshot", position = muzzle, target = t}
    -- (A cannon with a blast fires as a cannon, not a rocket: the battle tank, the author watching 8080)
    local snd = "ert-fire-" .. ((st.blast and st.warhead == "ap") and "he" or st.warhead)
    if helpers.is_valid_sound_path(snd) then s.play_sound{path = snd, position = muzzle} end
  end
  local shot = rec.base .. "-shot"
  -- (An anti-air gun on the ground: an instant round at ground_share, a spark where it lands.)
  local _, trec = armour_of(t)
  if st.ground_share and not (trec and shared.AIR[trec.base]) then
    if not rec.hidden then s.create_entity{name = "explosion-hit", position = t.position} end
    t.damage(st.damage * st.ground_share, e.force, "ert-" .. st.warhead, e)
    return
  end
  if prototypes.entity[shot] then
    -- (A shell at 0.6 a tick; a tracer, a bullet's, at 1.6, as the unit's own attack fires it.)
    s.create_entity{name = shot, position = muzzle, target = t, source = e, force = e.force, speed = st.warhead == "bullet" and 1.6 or 0.6,
      max_range = st.range + shared.HIGH_GROUND.range + 8}
  else
    -- (An instant shot: its hit drawn where it lands, its damage, and a splash's to the enemies round it.)
    local tp = t.position
    -- (A flame, its stream drawn from the muzzle to the target, for the eye alone: the scorcher's shot was instant and
    -- showed no flame, the author watching 8080.)
    if st.warhead == "fire" and not rec.hidden then
      s.create_entity{name = "ert-flame-fx", position = muzzle, source_position = muzzle, target_position = tp, force = e.force}
    elseif not rec.hidden and shared.HIT[st.warhead] then s.create_entity{name = shared.HIT[st.warhead], position = tp} end
    -- (Lightning: gunnery.chain, the tesla coil's too.)
    if st.chain then gunnery.chain(e, st, t, muzzle, rec.hidden); return end
    t.damage(st.damage, e.force, "ert-" .. st.warhead, e)
    if st.splash then
      for _, x in pairs(s.find_entities_filtered{position = tp, radius = st.splash, force = enemies_of(e.force)}) do
        if x.valid and x ~= t and x.is_entity_with_health and x.health then x.damage(st.damage, e.force, "ert-" .. st.warhead, e) end
      end
    end
  end
end

-- A man on high ground (the engine fires his rifle to its range): past it, into the high ground's band, the script fires
-- for him at a target below that his side sees, on his weapon's cooldown, while nothing is in his own range. And the
-- mark of high ground, a small arrow over a unit there, for its own side, in alt mode (always shown, every unit on a
-- base's plateau carried one, the screenshots showed).
local function marks(rec, tick)
  if tick < (rec.mark_at or 0) then return end
  rec.mark_at = tick + 30
  local up = high(rec.e.position)
  if up and not (rec.hg_mark and rec.hg_mark.valid) and not rec.hidden then
    rec.hg_mark = rendering.draw_text{text = "▲", surface = rec.e.surface, target = {entity = rec.e, offset = {0.55, -1.1}},
      color = {0.95, 0.85, 0.4, 0.9}, scale = 0.8, forces = {rec.e.force}, alignment = "center", only_in_alt_mode = true}
  elseif (not up or rec.hidden) and rec.hg_mark then
    if rec.hg_mark.valid then rec.hg_mark.destroy() end
    rec.hg_mark = nil
  end
end
local function infantry_band(rec, st, tick)
  local e = rec.e
  if not high(e.position) then rec.band = nil; return end
  rec.band = rec.band or {next = 0, pick = 0}
  local b = rec.band
  if tick >= b.pick then
    b.pick = tick + PICK
    b.target = nil
    local p = e.position
    local near, best, bd = false, nil, nil
    for _, t in pairs(e.surface.find_entities_filtered{position = p, radius = st.range + shared.HIGH_GROUND.range + half(e) + 2, force = enemies_of(e.force)}) do
      if t.valid and t.health and t.is_entity_with_health then
        local _, trec = armour_of(t)
        if trec then
          local ok, d = in_range(e, t, st.range)
          if ok then near = true; break end
          if in_range(e, t, reach(e, st, t)) and (not bd or d < bd) then best, bd = t, d end
        end
      end
    end
    if not near then b.target = best end
  end
  local t = b.target
  if t and t.valid and t.health and t.health > 0 and tick >= b.next then
    fire(rec, st, t)
    b.next = tick + math.max(1, math.floor(st.cooldown * 60 + 0.5))
  end
end

-- Each 5 ticks (control.lua): every unit's mark, and the infantry's band (each on its own clock).
function gunnery.units(tick, recs)
  for _, rec in ipairs(recs) do
    if rec.kind == "unit" and rec.e.valid then
      marks(rec, tick)
      local st = stats(rec)
      if rec.mover ~= "car" and st and st.warhead and st.range and st.armour == "infantry" and rec.stance ~= "hold_fire" then infantry_band(rec, st, tick) end
    end
  end
end

function gunnery.tick(tick, recs)
  for _, rec in ipairs(recs) do
    if rec.mover == "car" and rec.e.valid then
      local st = stats(rec)
      -- (Hold fire, a stance: its gun silent.)
      if st and st.warhead and st.range and rec.stance ~= "hold_fire" then
        rec.gun = rec.gun or {next = 0}
        local g = rec.gun
        if (tick + rec.id) % PICK == 0 then g.target = pick(rec, st) end
        local t = g.target
        if t and t.valid then
          local e = rec.e
          local p, q = e.position, t.position
          local world = (math.atan2(q.x - p.x, -(q.y - p.y)) / (2 * math.pi)) % 1
          local rel = (world - e.orientation) % 1
          local cur = e.relative_turret_orientation
          local d = ((rel - cur + 0.5) % 1) - 0.5
          local m = shared.MOVER[rec.base]
          e.relative_turret_orientation = (cur + math.max(-m.turret, math.min(m.turret, d))) % 1
          -- (A lobber fires only after standing still its setup: g.still the tick it stopped.)
          local set = true
          if st.setup then
            if math.abs(e.speed) > 0.001 then g.still = nil else g.still = g.still or tick end
            set = g.still ~= nil and tick - g.still >= st.setup * 60
          end
          if set and math.abs(d) < ON and tick >= g.next then
            fire(rec, st, t)
            g.next = tick + math.max(1, math.floor(st.cooldown * 60 + 0.5))
          end
        else
          g.target = nil
        end
      end
    end
  end
end

return gunnery
