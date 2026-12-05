-- Death effects (the author, 2026-11-30: infantry killed by fire burn and stagger, by lightning too): where an infantry
-- unit the player can see dies to fire, to a splash's high explosive SPLASH_SHARE of the time, or to lightning, its
-- double (<name>-burning, prototypes/deaths.lua) is set down, neutral and out of every fight. Burning, it staggers
-- STEPS legs of STEP tiles each a seeded way under flames for BURN_MIN to BURN_MAX ticks; shocked, it stands under arcs
-- for SHOCK ticks. Then it dies: its own corpse and dying explosion. For the eye alone: the man is already dead,
-- counted and paid for. Gibbed (the author, 2026-11-30): an infantryman's killing blow from a heavy weapon (a cannon
-- with a blast, a lobbed shell), from a strike (a shell no unit fired), or of GIB_SHARE times his health or more: a
-- huge blood burst and no body.
--   storage.burning = {{e, kind ("burn" | "shock"), at, ends}}; storage.gib = {[unit number] = tick};
--   storage.gib_clean = {{pos, names, at}}
local shared = require("shared")
local registry = require("scripts.registry")
local rng = require("scripts.rng")
local treefire = require("scripts.treefire")

local deaths = {}

local BURN_MIN, BURN_MAX, STEPS, STEP = 90, 150, 3, 2.5
local SHOCK, ARC_EVERY, ARC_R, JERK = 75, 4, 2.6, 0.14
local GIB_SHARE = 1.5
local SPLASH_SHARE = 1 / 3

-- Units whose burning double wears its own burning sheet: those with a -shocked double, which prototypes/deaths.lua
-- makes only from a unit's own death sheets. Found once from the prototypes.
local OWN_BURNING = setmetatable({}, {__index = function(t, base)
  local d, u = prototypes.entity[base .. "-burning"], prototypes.entity[base]
  local v = (d and u and prototypes.entity[base .. "-shocked"] ~= nil) or false
  rawset(t, base, v)
  return v
end})

local function kind_of(damage, base)
  local st = shared.STATS[base]
  if not (st and st.armour == "infantry") then return nil end
  if damage == "ert-fire" or damage == "ert-napalm" then return "burn" end
  if damage == "ert-electric" then return "shock" end
  if damage == "ert-he" and rng.float("deaths") < SPLASH_SHARE then return "burn" end
  return nil
end

function deaths.is_double(e) return e.valid and (e.name:find("%-burning$") ~= nil or e.name:find("%-shocked$") ~= nil) end

local function infantry_rec(e)
  if not (e and e.valid and e.type == "unit") or deaths.is_double(e) then return nil end
  local id = registry.id(e)
  local rec = id and registry.rec(id)
  local st = rec and shared.STATS[rec.base]
  if not (st and st.armour == "infantry") or rec.hidden then return nil end
  return rec
end

-- A heavy blow: from a cannon with a blast or a lobbed shell, from a strike (a shell no unit fired), or of `share`
-- times its health or more.
local function heavy_blow(ev, e, share)
  local dt = ev.damage_type and ev.damage_type.name
  local c = ev.cause
  local cid = c and c.valid and registry.id(c)
  local crec = cid and registry.rec(cid)
  local cst = crec and shared.STATS[crec.base]
  if cst and (cst.blast or cst.lob) then return true end
  if not (c and c.valid) and (dt == "ert-he" or dt == "ert-bomb") then return true end
  return ev.final_damage_amount >= share * e.max_health
end

-- A killing blow (control.lua's on_entity_damaged, after the modifiers): noted when a man is gibbed, or a vehicle's is
-- heavy (its turret thrown).
function deaths.on_damaged(ev)
  local e = ev.entity
  if not (e.valid and e.health and e.health <= 0) then return end
  if infantry_rec(e) then
    if heavy_blow(ev, e, GIB_SHARE) then
      storage.gib = storage.gib or {}
      storage.gib[e.unit_number] = game.tick
    end
  elseif e.unit_number and heavy_blow(ev, e, 0.5) then
    storage.heavy_kill = storage.heavy_kill or {}
    storage.heavy_kill[e.unit_number] = game.tick
  end
end

-- Kills that are not infantry (the author, 2026-12-01): a vehicle's wreck burns WRECK_FIRE if fire killed it, throws
-- sparks SPARKS ticks if lightning did, its turret thrown TOSS tiles if a heavy blow did (a battle tank's); an armed
-- vehicle's ammunition cooks off once or twice COOK ticks after; a building goes in two or three blasts over BLASTS
-- ticks across its footprint, a large one (LARGE tiles or more) burning after; a drone falls FALL tiles on in smoke to
-- its crash. For the eye alone, as the men's.
--   storage.fx = {{at, kind, pos, ...}}
local COOK, SPARKS, TOSS, BLASTS, LARGE, FALL, FLY_H = {30, 75}, 90, {3, 5}, 90, 25, 6, 2.2
local TURRET = {["ert-battle-tank"] = true}
local WALLS = {["ert-wall"] = true, ["ert-fence"] = true, ["ert-gate"] = true}
local function job(t) storage.fx = storage.fx or {}; storage.fx[#storage.fx + 1] = t end
local function other(ev, e, rec)
  local st = shared.STATS[rec.base]
  if not st then return end
  local s, p = e.surface, e.position
  local dt = ev.damage_type and ev.damage_type.name
  local now = game.tick
  if shared.AIR[rec.base] then
    -- (On along its heading, FALL tiles, in smoke, from its flying height, FLY_H tiles up the screen: from the ground it
    -- was a short flat streak.)
    local o = e.orientation * 2 * math.pi
    s.create_entity{name = "ert-drone-fall", position = p, source_position = {p.x, p.y - FLY_H},
      target_position = {p.x + math.sin(o) * FALL, p.y - math.cos(o) * FALL}, force = "neutral"}
    -- (Its wreck not where it was shot: taken up the next tick, the fall's own laid where it lands.)
    local names = {}
    for n in pairs(e.prototype.corpses or {}) do names[#names + 1] = n end
    storage.gib_clean = storage.gib_clean or {}
    storage.gib_clean[#storage.gib_clean + 1] = {pos = {x = p.x, y = p.y}, names = names, at = game.tick}
    return
  end
  if st.armour == "light" or st.armour == "heavy" then
    if dt == "ert-fire" or dt == "ert-napalm" then s.create_entity{name = "ert-wreck-fire", position = p} end
    if dt == "ert-electric" then job({at = now, kind = "sparks", pos = {x = p.x, y = p.y}, ends = now + SPARKS}) end
    local heavy = storage.heavy_kill and storage.heavy_kill[e.unit_number]
    if heavy then storage.heavy_kill[e.unit_number] = nil end
    if heavy and now - heavy <= 1 and TURRET[rec.base] then
      local a = rng.float("deaths") * 2 * math.pi
      local d = TOSS[1] + rng.float("deaths") * (TOSS[2] - TOSS[1])
      s.create_entity{name = "ert-turret-toss", position = p, source_position = {p.x, p.y - 0.8},
        target_position = {p.x + math.cos(a) * d, p.y + math.sin(a) * d}, force = "neutral"}
    end
    if st.warhead then
      for i = 1, rng.int("deaths", 1, 2) do
        job({at = now + rng.int("deaths", COOK[1], COOK[2]), kind = "blast", pos = {x = p.x + (rng.float("deaths") - 0.5) * 1.6,
          y = p.y + (rng.float("deaths") - 0.5) * 1.6}, name = st.armour == "heavy" and "medium-explosion" or "explosion"})
      end
    end
    return
  end
  if st.armour == "structure" and not WALLS[rec.base] then
    local b = e.prototype.collision_box
    local w, h = b.right_bottom.x - b.left_top.x, b.right_bottom.y - b.left_top.y
    local large = w * h >= LARGE
    local n = large and 3 or 2
    for i = 1, n do
      job({at = now + math.floor((i - 1) * BLASTS / n) + rng.int("deaths", 0, 10), kind = "blast",
        pos = {x = p.x + (rng.float("deaths") - 0.5) * w * 0.8, y = p.y + (rng.float("deaths") - 0.5) * h * 0.8},
        name = (large and i == n) and "big-explosion" or "medium-explosion"})
    end
    if large then job({at = now + BLASTS, kind = "fire", pos = {x = p.x, y = p.y}, w = w, h = h}) end
  end
end

function deaths.on_died(ev)
  local e = ev.entity
  -- (Not an unseen enemy's: its twin, out of the player's sight, dies unseen.)
  local rec = infantry_rec(e)
  if not rec then
    local id = e and e.valid and registry.id(e)
    local orec = id and registry.rec(id)
    if orec and not orec.hidden and not deaths.is_double(e) then other(ev, e, orec) end
    return
  end
  local g = storage.gib and storage.gib[e.unit_number]
  if g then
    storage.gib[e.unit_number] = nil
    if game.tick - g <= 1 then
      local s, p = e.surface, e.position
      s.create_entity{name = "ert-gib", position = p}
      -- (Its body taken away the next tick: the corpse is laid after this event.)
      local names = {}
      for n in pairs(e.prototype.corpses or {}) do names[#names + 1] = n end
      storage.gib_clean = storage.gib_clean or {}
      storage.gib_clean[#storage.gib_clean + 1] = {pos = {x = p.x, y = p.y}, names = names, at = game.tick}
      return
    end
  end
  local kind = kind_of(ev.damage_type and ev.damage_type.name, rec.base)
  local name = rec.base .. "-burning"
  -- (Shocked, its own double where it has one: its shocked sheet.)
  if kind == "shock" and prototypes.entity[rec.base .. "-shocked"] then name = rec.base .. "-shocked" end
  if not (kind and prototypes.entity[name]) then return end
  local s, p = e.surface, e.position
  local b = s.create_entity{name = name, position = p, force = "neutral", direction = e.direction}
  if not b then return end
  -- (The man's own body taken up the next tick, as a gibbed man's: laid after this event where he fell, it lay beside his
  -- double running or jerking, the man twice, Fable's death shots. The double falls later, its own body then.)
  local names = {}
  for cn in pairs(e.prototype.corpses or {}) do names[#names + 1] = cn end
  storage.gib_clean = storage.gib_clean or {}
  storage.gib_clean[#storage.gib_clean + 1] = {pos = {x = p.x, y = p.y}, names = names, at = game.tick}
  -- (Its body the man's side's colour, not neutral's: control.lua's body_colour.)
  storage.died_colour = storage.died_colour or {}
  storage.died_colour[b.unit_number] = e.force.color
  local life
  if kind == "burn" then
    -- (The engine's fire sticker only on a man with no burning picture of his own: over his own flames it hid the
    -- charred figure, Fable's death shots.)
    if not OWN_BURNING[rec.base] then s.create_entity{name = "ert-burn-fx", position = p, target = b} end
    local cmds, x, y = {}, p.x, p.y
    for i = 1, STEPS do
      local a = rng.float("deaths") * 2 * math.pi
      x, y = x + math.cos(a) * STEP, y + math.sin(a) * STEP
      cmds[i] = {type = defines.command.go_to_location, destination = {x = x, y = y}, radius = 0.5, distraction = defines.distraction.none}
    end
    b.commandable.set_command({type = defines.command.compound, structure_type = defines.compound_command.return_last, commands = cmds})
    life = rng.int("deaths", BURN_MIN, BURN_MAX)
  else
    b.commandable.set_command({type = defines.command.stop, distraction = defines.distraction.none})
    life = SHOCK
  end
  storage.burning = storage.burning or {}
  storage.burning[#storage.burning + 1] = {e = b, kind = kind, at = game.tick, ends = game.tick + life}
end

function deaths.tick(tick)
  local fx = storage.fx
  if fx and #fx > 0 then
    local s = game.surfaces.nauvis
    for i = #fx, 1, -1 do
      local x = fx[i]
      if x.kind == "sparks" then
        if tick >= x.ends then table.remove(fx, i)
        elseif tick - (x.last or 0) >= 6 then
          x.last = tick
          local a = rng.float("deaths") * 2 * math.pi
          s.create_entity{name = "ert-tesla-bolt", position = x.pos, source_position = {x.pos.x, x.pos.y - 0.6},
            target = {x.pos.x + math.cos(a) * 2, x.pos.y + math.sin(a) * 2}, duration = 8}
        end
      elseif tick >= x.at then
        if x.kind == "blast" then s.create_entity{name = x.name, position = x.pos}
        elseif x.kind == "fire" then
          for k = 1, 3 do
            s.create_entity{name = "ert-wreck-fire", position = {x.pos.x + (rng.float("deaths") - 0.5) * x.w * 0.6,
              x.pos.y + (rng.float("deaths") - 0.5) * x.h * 0.6}}
          end
        end
        table.remove(fx, i)
      end
    end
  end
  local gc = storage.gib_clean
  if gc and #gc > 0 then
    for i = #gc, 1, -1 do
      local x = gc[i]
      if #x.names > 0 then
        for _, c in pairs(game.surfaces.nauvis.find_entities_filtered{type = "corpse", name = x.names, position = x.pos, radius = 1}) do c.destroy() end
      end
      if tick - x.at >= 2 then table.remove(gc, i) end
    end
  end
  local l = storage.burning
  if not l or #l == 0 then return end
  for i = #l, 1, -1 do
    local x = l[i]
    if not x.e.valid then
      table.remove(l, i)
    else
      -- (Shocked: an arc each ARC_EVERY ticks from a point round him, his body jerking where he stands and lit blue; at
      -- the end a flash and a scorch. At 45 ticks and an arc each 8 he stood and seemed to do nothing, the author.)
      if x.kind == "shock" and tick - (x.arc or 0) >= ARC_EVERY then
        x.arc = tick
        local p = x.e.position
        x.home = x.home or {x = p.x, y = p.y}
        local a = rng.float("deaths") * 2 * math.pi
        x.e.surface.create_entity{name = "ert-tesla-bolt", position = p,
          source_position = {p.x + math.cos(a) * ARC_R, p.y + math.sin(a) * ARC_R - 1.2}, target = x.e, duration = ARC_EVERY + 2}
        local j = (rng.float("deaths") - 0.5) * 2 * JERK
        x.e.teleport({x.home.x + j, x.home.y + (rng.float("deaths") - 0.5) * JERK})
        x.e.orientation = (x.e.orientation + (rng.float("deaths") - 0.5) * 0.1) % 1
        rendering.draw_light{sprite = "utility/light_medium", target = x.e, surface = x.e.surface, color = {0.45, 0.75, 1},
          scale = 1.6, intensity = 0.6 + rng.float("deaths") * 0.4, time_to_live = ARC_EVERY + 1}
      end
      -- (Burning, he sets alight the trees he passes and drops an ember on the ground as he goes, scripts/treefire.lua;
      -- the author, 2026-12-04)
      if x.kind == "burn" and tick % 6 == 0 then
        local p, E = x.e.position, shared.TREEFIRE.ember
        for _, t in pairs(x.e.surface.find_entities_filtered{position = p, radius = shared.TREEFIRE.touch, type = "tree"}) do treefire.light(t, 0) end
        if tick - (x.ember or x.at) >= E.every and not (storage.off and storage.off.treefire) then
          x.ember = tick
          x.e.surface.create_entity{name = "ert-ember-fire", position = p}
        end
      end
      if tick >= x.ends then
        if x.kind == "shock" then
          local p = x.e.position
          rendering.draw_light{sprite = "utility/light_medium", target = p, surface = x.e.surface, color = {0.6, 0.85, 1}, scale = 4,
            intensity = 1, time_to_live = 10}
          x.e.surface.create_entity{name = "small-scorchmark-tintable", position = p}
        end
        x.e.die()
        table.remove(l, i)
      end
    end
  end
end

return deaths
