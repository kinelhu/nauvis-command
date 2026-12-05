-- The player's fog (DESIGN.md, Fog of war): a cell's darkness from a smooth field, and every enemy out of the player's
-- sight swapped for its invisible twin. Darkness is kept headless too (tests read it); sprites are drawn only for
-- connected players.
--   storage.fog = {cells = {[key] = cell}, field = {[key] = d}, bounds = {x0, y0, x1, y1} (cells), drawn = {[player] = true}}
--   cell = {cx, cy, min_d (the closest the edge of sight ever came, tiles past it), level (sprite level, 0 none), obj = {[player] = object}}
local shared = require("shared")
local registry = require("scripts.registry")
local sight = require("scripts.sight")

local fog = {}

local FORCE = "player"
local CELL, SOFT = shared.FOG.cell, shared.FOG.soft
local FOG, SHROUD = shared.FOG.fog, shared.FOG.shroud
local HYST = 2   -- tiles past sight's edge before a seen enemy hides again (no swapping back and forth at the edge)
local SCALE = (CELL + 4) / 2   -- the sprite's 64 px are 2 tiles: drawn over its cell and 2 tiles beyond each side

local function ramp(d)
  local t = (d + 2) / SOFT
  if t <= 0 then return 0 elseif t >= 1 then return 1 end
  return t * t * (3 - 2 * t)
end
-- The sprite level for a darkness: 25 to 975 by 25, 995 for the shroud, 0 for none.
local function level_of(a)
  if a >= (0.975 + SHROUD) / 2 then return 995 end
  return math.floor(a * 40 + 0.5) * 25
end

-- The area the fog covers, in tiles from the origin (a mission's map; a test sets its own).
function fog.init(half)
  if storage.fog then return end
  local n = math.ceil((half or shared.FOG.half) / CELL)
  storage.fog = {cells = {}, field = {}, bounds = {-n, -n, n - 1, n - 1}, drawn = {}, swaps = 0}
  for cx = -n, n - 1 do
    for cy = -n, n - 1 do
      storage.fog.cells[sight.key(cx, cy)] = {cx = cx, cy = cy, min_d = math.huge, level = 995, obj = {}}
    end
  end
end

-- The eye (prototypes/units.lua), placed once.
function fog.place_eye()
  local f = storage.fog
  if f.eye and f.eye.valid then return end
  f.eye = game.surfaces.nauvis.create_entity{name = "ert-eye", position = shared.VIEW.start, force = FORCE}
  f.eye.destructible = false
  f.eye.commandable.set_command{type = defines.command.stop, distraction = defines.distraction.none}
end

local function paint(c, lv)
  for pi, o in pairs(c.obj) do
    if o.valid then
      if lv == 0 then o.visible = false else o.sprite = "ert-fog-" .. lv; o.visible = true end
    else
      c.obj[pi] = nil
    end
  end
end

-- A player's sprites, one a cell, drawn when they join.
function fog.draw_for(player)
  local f = storage.fog
  if not f or f.drawn[player.index] then return end
  f.drawn[player.index] = true
  local s = game.surfaces.nauvis
  for _, c in pairs(f.cells) do
    c.obj[player.index] = rendering.draw_sprite{sprite = "ert-fog-995", target = {x = (c.cx + 0.5) * CELL, y = (c.cy + 0.5) * CELL},
      surface = s, x_scale = SCALE, y_scale = SCALE, tint = {0, 0, 0, 1}, render_layer = shared.FOG.layer,
      players = {player.index}, visible = c.level ~= 0}
    if c.level ~= 0 and c.level ~= 995 then c.obj[player.index].sprite = "ert-fog-" .. c.level end
  end
end

-- The field: each player seer writes into the cells round it how far their centres stand past its edge of sight,
-- the least kept (storage.fog.field[key] = d). Only within REACH of a seer can d change a cell's darkness: past it the
-- ramp is 1 now and the history's ramp is 1 too (both saturate at SOFT - 2). Built again only when a player seer moved;
-- the cells it held last time and not now are looked at too (d is math.huge there).
-- (Before: every cell round a moved seer asked sight.margin, 49 buckets each; 0.44 ms a tick for 80 moving units,
-- scenario perf.)
local REACH = SOFT - 2 + CELL * 0.75
local sqrt, floor, huge = math.sqrt, math.floor, math.huge

local function apply(c, d)
  if d < c.min_d then c.min_d = d end
  local hist = FOG + (SHROUD - FOG) * ramp(c.min_d)
  local lv = level_of(ramp(d) * hist)
  if lv ~= c.level then c.level = lv; paint(c, lv); return 1 end
  return 0
end

local function build_field()
  local f = storage.fog
  local sf = storage.sight[FORCE]
  local field = {}
  if sf then
    for _, s in pairs(sf.seers) do
      local outer = s.r + REACH
      local outer2 = outer * outer
      local n = math.ceil(outer / CELL)
      local cx0, cy0 = floor(s.x / CELL), floor(s.y / CELL)
      for cx = cx0 - n, cx0 + n do
        local dx = (cx + 0.5) * CELL - s.x
        local dx2 = dx * dx
        local base = (cx + 32768) * 65536 + 32768
        for cy = cy0 - n, cy0 + n do
          local dy = (cy + 0.5) * CELL - s.y
          local q = dx2 + dy * dy
          if q <= outer2 then
            local d = sqrt(q) - s.r
            local k = base + cy
            local o = field[k]
            if not o or d < o then field[k] = d end
          end
        end
      end
    end
  end
  local changed = 0
  local cells = f.cells
  for k, d in pairs(field) do local c = cells[k]; if c then changed = changed + apply(c, d) end end
  for k in pairs(f.field) do if not field[k] then local c = cells[k]; if c then changed = changed + apply(c, huge) end end end
  f.field = field
  return changed
end

-- Is (x, y) past the edge of the player's sight by more than `past` tiles? The field says, but where its cell's centre
-- is too near that edge to tell (a cell's centre is up to 2.83 tiles from a point in it), sight.margin does.
local SLACK = CELL * 0.71
local function beyond(x, y, past)
  local d = storage.fog.field[sight.key(floor(x / CELL), floor(y / CELL))] or huge
  if d > past + SLACK then return true end
  if d < past - SLACK then return false end
  return sight.margin(FORCE, x, y) > past
end

local function enemy(force)
  local P = game.forces[FORCE]
  if type(force) == "string" then force = game.forces[force] end
  return force ~= P and force.name ~= "neutral" and not P.get_friend(force)
end

-- What an entity of `name` comes into the world as at pos: its twin when it is an enemy's out of the player's sight (a
-- building the AI puts down, a unit it trains), so it never shows for a moment in the fog.
function fog.born_as(force, name, pos)
  -- (Not with the fog off, off=fog: born a twin, it would never be swapped back.)
  if storage.fog and not (storage.off and storage.off.fog) and shared.HIDEABLE[name] and enemy(force)
    and beyond(pos.x or pos[1], pos.y or pos[2], 0) then
    return name .. shared.TWIN_SUFFIX
  end
  return name
end

-- A building's memory: drawn when it slips into fog having been seen, under the fog so the fog dims it; gone when its
-- spot is seen again, standing or not (a building destroyed in fog is remembered until looked at).
--   storage.fog.memory[registry id] = {obj, x, y}
local function remember(rec)
  local f = storage.fog
  f.memory = f.memory or {}
  if f.memory[rec.id] or not rec.seen then return end
  local sprite = "ert-memory-" .. rec.base
  if not helpers.is_valid_sprite_path(sprite) then return end
  local p = rec.e.position
  f.memory[rec.id] = {x = p.x, y = p.y, obj = rendering.draw_sprite{sprite = sprite, target = p, surface = rec.e.surface,
    render_layer = "object", forces = {FORCE}, tint = {0.85, 0.85, 0.85, 1}}}
end
local function forget_seen(f)
  for id, m in pairs(f.memory or {}) do
    if not beyond(m.x, m.y, 0) then
      local e, rec = registry.get(id)
      if not (e and rec.hidden) then
        if m.obj.valid then m.obj.destroy() end
        f.memory[id] = nil
      end
    end
  end
end

-- After sight.update (its moves by force): the field again if a player seer moved, then every enemy shown or hidden.
function fog.update(recs, moves)
  local f = storage.fog
  if not f then return end
  local changed = 0
  if (moves[FORCE] or 0) > 0 or f.full then f.full = nil; changed = build_field() end
  for _, rec in ipairs(recs) do
    if rec.e.valid and shared.HIDEABLE[rec.base] and enemy(rec.e.force) then
      local p = rec.e.position
      -- (In an enemy's smoke or dust: hidden however near.)
      local blinded = sight.blind(FORCE, p.x, p.y)
      if rec.hidden then
        if not blinded and not beyond(p.x, p.y, 0) then registry.swap(rec, false); rec.seen = true; f.swaps = f.swaps + 1 end
      elseif blinded or beyond(p.x, p.y, HYST) then
        if rec.kind == "building" then remember(rec) end
        registry.swap(rec, true); f.swaps = f.swaps + 1
      else
        rec.seen = true
      end
    end
  end
  forget_seen(f)
  return changed
end

-- A cell's darkness at (x, y), 0 to 1 (tests).
function fog.darkness(x, y)
  local c = storage.fog and storage.fog.cells[sight.key(sight.cell_of(x, y))]
  if not c then return nil end
  return c.level / 1000
end

return fog
