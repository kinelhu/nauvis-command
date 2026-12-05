-- Powers on a clock (Phase C; the mechanics consult's item 5): the top weapon (the orbital strike, the silo's missile,
-- the storm), charged by its building. (The radar's scan, its first power, is cut: the author, 2026-12-03)
--   storage.powers[force] = {strike_charge = seconds charged, strike_said = bool}
local shared = require("shared")
local base = require("scripts.base")
local sight = require("scripts.sight")

local powers = {}

function powers.init() storage.powers = storage.powers or {} end

local function of(force)
  local p = storage.powers[force]
  if not p then p = {}; storage.powers[force] = p end
  return p
end

-- Whether the force has a radar standing and power enough (the minimap's own rule).
local function radar_on(force)
  local has = false
  for name in pairs(shared.MINIMAP.radars) do if base.count(force, name) > 0 then has = true end end
  local _, _, low = base.power(force)
  return has and not low
end
powers.radar_on = radar_on

-- The orbital strike: an uplink of its own charges it (a second a second, none under low power); charged, the next
-- click rings a point and the shells fall after the ring's time.
-- (Any kind of shared.UPLINKS; the side's charge its fastest standing uplink's.)
local function uplinks(force)
  local n, need = 0, nil
  for name, charge in pairs(shared.UPLINKS) do
    local c = base.count(force, name)
    if c > 0 then n = n + c; need = math.min(need or charge, charge) end
  end
  return n, need
end
function powers.strike_need(force) local _, need = uplinks(force); return need end
-- Its top weapon's kind, by the building that charges it (shared.WEAPON_OF): "nuke", "storm", or the orbital "strike".
function powers.kind_of(force)
  local kind = "strike"
  for name, k in pairs(shared.WEAPON_OF) do if base.count(force, name) > 0 then kind = k end end
  return kind
end
-- Seconds until the strike is ready (0: ready), or nil with no uplink.
function powers.strike_wait(force)
  local n, need = uplinks(force)
  if n == 0 then return nil end
  local p = of(force)
  return math.max(0, need - (p.strike_charge or 0))
end
function powers.strike(force, pos)
  local w = powers.strike_wait(force)
  if not w then return false, "no-uplink" end
  if w > 0 then return false, "charging" end
  local p = of(force)
  p.strike_charge, p.strike_said = 0, false
  -- (Its side's own weapon, by the building that charged it: the silo's missile, the battery's storm.)
  local kind = powers.kind_of(force)
  local P = shared.POWERS[kind]
  storage.strikes = storage.strikes or {}
  storage.seq_strike = (storage.seq_strike or 0) + 1
  local st = {force = force, x = pos.x, y = pos.y, fall_at = game.tick + P.ring * 60, shells = 0, n = storage.seq_strike, kind = kind,
    shell = kind ~= "strike" and ("ert-" .. kind .. "-shell") or nil}
  table.insert(storage.strikes, st)
  if powers.on_strike then powers.on_strike(st) end
  return true
end
powers.on_strike = nil
-- The strikes ringed now (the AI's military layer reads those its side sees: sight.visible).
function powers.rings() return storage.strikes or {} end

-- A salvo of another kind (the barrage promotion): its ring and shells by shared.POWERS[kind], its shell entity.
function powers.salvo(force, pos, kind, shell)
  local P = shared.POWERS[kind]
  storage.strikes = storage.strikes or {}
  storage.seq_strike = (storage.seq_strike or 0) + 1
  local st = {force = force, x = pos.x, y = pos.y, fall_at = game.tick + P.ring * 60, shells = 0, n = storage.seq_strike, kind = kind, shell = shell}
  table.insert(storage.strikes, st)
  if powers.on_strike then powers.on_strike(st) end
  return st
end

local function strike_tick(tick)
  local s = game.surfaces.nauvis
  local live = {}
  for _, st in ipairs(storage.strikes or {}) do
    local P = shared.POWERS[st.kind or "strike"]
    if tick < st.fall_at then
      -- The ring, for every side that sees its point, shrinking to its fall. (Not a favour's: its smoke marks it.)
      if tick % 30 == 0 and not st.quiet then
        local forces = {}
        for _, f in pairs(game.forces) do if sight.visible(f.name, st.x, st.y) or f.name == st.force then forces[#forces + 1] = f end end
        local left = (st.fall_at - tick) / (P.ring * 60)
        -- (Its reach: the shells' scatter or one blast's radius, the larger. On the scatter alone the nuke, one shell
        -- with no scatter, drew a ring of radius 0, 2026-12-04.)
        local R = math.max(P.spread, P.radius)
        rendering.draw_circle{color = {1, 0.25, 0.15, 0.9}, radius = R * (0.4 + 0.6 * left), width = 4, filled = false,
          target = {x = st.x, y = st.y}, surface = s, forces = forces, time_to_live = 31, draw_on_ground = true}
        rendering.draw_circle{color = {1, 0.25, 0.15, 0.3}, radius = R, width = 1, filled = false, target = {x = st.x, y = st.y},
          surface = s, forces = forces, time_to_live = 31, draw_on_ground = true}
      end
      live[#live + 1] = st
    elseif st.shells < P.shells then
      if (tick - st.fall_at) % P.gap == 0 then
        st.shells = st.shells + 1
        -- (Its shell's spot seeded by the strike's number and the shell's: never math.random.)
        local x, y
        if P.line and st.dir then
          -- (A carpet: evenly along its run, from `spread` before the point to `spread` past it.)
          local t = -P.spread + (st.shells - 1) * (2 * P.spread / math.max(1, P.shells - 1))
          x, y = st.x + st.dir.x * t, st.y + st.dir.y * t
        else
          local a = (st.n * 2.399 + st.shells * 2.399) % (2 * math.pi)
          local r = st.shells == 1 and 0 or P.spread * (0.35 + 0.6 * ((st.n * 7 + st.shells * 13) % 10) / 10)
          x, y = st.x + math.cos(a) * r, st.y + math.sin(a) * r
        end
        s.create_entity{name = st.shell or "ert-orbital-shell", position = {x, y - 30}, target = {x, y}, speed = 2.5, force = st.force}
      end
      live[#live + 1] = st
    end
  end
  storage.strikes = live
end

-- Each second: the strike's charge, EVA's "Orbital strike ready" once a charge. Each tick: strikes.
powers.on_ready = nil
-- The silo's doors (ert-silo-open over each missile silo while its side's missile is ready): each second.
local function silo_doors()
  storage.silo_open = storage.silo_open or {}
  if not helpers.is_valid_sprite_path("ert-silo-open") then return end
  local live = {}
  for _, f in pairs(game.forces) do
    local ready = powers.strike_wait(f.name) == 0
    for _, b in ipairs(base.list(f.name)) do
      if b.name == "ert-uplink" and b.e.valid then
        local un = b.e.unit_number
        live[un] = true
        local o = storage.silo_open[un]
        if ready and not (o and o.valid) then
          storage.silo_open[un] = rendering.draw_sprite{sprite = "ert-silo-open", surface = b.e.surface, target = b.e, render_layer = "object"}
        elseif not ready and o then
          if o.valid then o.destroy() end
          storage.silo_open[un] = nil
        end
      end
    end
  end
  for un, o in pairs(storage.silo_open) do if not live[un] then if o.valid then o.destroy() end; storage.silo_open[un] = nil end end
end

function powers.tick(tick)
  if storage.strikes and #storage.strikes > 0 then strike_tick(tick) end
  if tick % 60 ~= 31 then return end
  silo_doors()
  for _, f in pairs(game.forces) do
    local p = of(f.name)
    local n, need = uplinks(f.name)
    if n > 0 then
      local _, _, low = base.power(f.name)
      if not low then p.strike_charge = math.min(need, (p.strike_charge or 0) + 1) end
    end
    if #f.players > 0 then
      local sw = powers.strike_wait(f.name)
      if sw == 0 and not p.strike_said then p.strike_said = true; if powers.on_ready then powers.on_ready(f.name, "strike") end end
    end
  end
end

return powers
