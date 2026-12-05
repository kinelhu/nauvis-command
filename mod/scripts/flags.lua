-- Ownership flags (the author, 2026-11-30): a side's pole and flag on each capturable site it holds (derricks, the oil
-- works, outposts, repair yards) and on each town building its men hold. During a capture the capturer's flag climbs
-- its pole with the capture. Each viewing side sees what it last saw there (the fog keeps a capture behind it), as its
-- hidden units are. The cloth's field wears its holder's team colour (the author, 2026-12-04): a mask drawn over the
-- cloth, tinted by the holder's force's colour; each faction's emblem keeps its own.
--   storage.flags[key] = {seen = {[viewer] = {faction, height, owner}}, drawn = {[viewer] = {key, pole, cloth, team}}}
local shared = require("shared")
local sight = require("scripts.sight")
local production = require("scripts.production")

local flags = {}
local EVERY, CLIMB = 30, 1.7    -- ticks; tiles the cloth stands below its top at a capture's start
local SIDE = {engineer = "eng", grubstake = "gs"}

-- The sides that look: every force with a player, and the player's always (headless runs have none).
local function viewers()
  local out, seen = {"player"}, {player = true}
  for _, p in pairs(game.connected_players) do
    local f = p.force.name
    if not seen[f] then seen[f] = true; out[#out + 1] = f end
  end
  return out
end

-- A holder's colour for the tint (its team colour, teamcolour.lua's custom_color; a holder unknown: its faction's own).
local function colour_of(owner, faction)
  local f = owner and game.forces[owner]
  -- (Not force.color: a force no mission has coloured answers a dull grey, and its flag flew grey, the flags scenario.)
  local c = f and f.custom_color
  if not c then c = shared.TEAM.colours[shared.TEAM.default[faction] or "blue"] end
  return {r = c.r or c[1], g = c.g or c[2], b = c.b or c[3], a = 1}
end
local function tone(c) return string.format("%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5)) end

local function draw(key, at, faction, height, viewer, surface, owner)
  local side = SIDE[faction] or "eng"
  local pole = rendering.draw_sprite{sprite = "ert-flag-" .. side .. "-pole", target = at, surface = surface, forces = {viewer},
    render_layer = "higher-object-under"}
  local cloth = rendering.draw_animation{animation = "ert-flag-" .. side .. "-cloth", target = {x = at.x, y = at.y + (1 - height) * CLIMB},
    surface = surface, forces = {viewer}, render_layer = "higher-object-under", animation_speed = 0.3,
    animation_offset = (math.floor(at.x * 7 + at.y * 3)) % 16}
  -- (The same offset and speed as the cloth: the two flutter as one. Drawn after it, so over it.)
  local team = rendering.draw_animation{animation = "ert-flag-" .. side .. "-team", target = {x = at.x, y = at.y + (1 - height) * CLIMB},
    surface = surface, forces = {viewer}, render_layer = "higher-object-under", animation_speed = 0.3,
    animation_offset = (math.floor(at.x * 7 + at.y * 3)) % 16, tint = colour_of(owner, faction)}
  return {key = key, pole = pole, cloth = cloth, team = team}
end

local function clear(d)
  if not d then return end
  for _, o in pairs({d.pole, d.cloth, d.team}) do if o and o.valid then o.destroy() end end
end

-- One site's truth now: the faction flying there and its height (nil: none).
local function state_of_derrick(d)
  if not d.id then return nil end
  local cap = d.cap
  if cap and game.tick - cap.tick <= 60 then return production.faction(cap.by), cap.share, cap.by end
  if d.owner then return production.faction(d.owner), 1, d.owner end
end

-- (own_known: its own flag it always knows, flying or come down: a garrison's men are its own, and it knows when they
-- die or leave; a derrick lost out of its sight it does not.)
local function update(key, pos, faction, height, owner, surface, own_known)
  storage.flags = storage.flags or {}
  local f = storage.flags[key]
  if not f then f = {seen = {}, drawn = {}}; storage.flags[key] = f end
  for _, v in ipairs(viewers()) do
    -- (Its men left a building out of its sight and it remembered its own flag there, the author spectating.)
    local was = f.seen[v]
    if owner == v or (own_known and was and was.owner == v) or sight.visible(v, pos.x, pos.y) then
      f.seen[v] = faction and {faction = faction, height = math.floor(height * 10 + 0.5) / 10, owner = owner} or false
    end
    local s = f.seen[v]
    -- (Its colour in the key: a holder changed, or a side's colour chosen anew, redraws it.)
    local want = s and (s.faction .. ":" .. s.height .. ":" .. tone(colour_of(s.owner, s.faction))) or nil
    local d = f.drawn[v]
    if (d and d.key) ~= want then
      clear(d)
      f.drawn[v] = want and draw(want, pos, s.faction, s.height, v, surface, s.owner) or nil
    end
  end
end

function flags.tick(tick)
  if tick % EVERY ~= 11 then return end
  local s = game.surfaces.nauvis
  for _, d in ipairs((storage.derricks and storage.derricks.list) or {}) do
    -- (At its north-west corner, clear of the derrick's own picture.)
    local fac, h, owner = state_of_derrick(d)
    update("d" .. d.n, {x = d.pos.x - 1.7, y = d.pos.y - 1.2}, fac, h or 0, owner, s)
  end
  -- (Every town building, held or not: over the garrisons alone, a building emptied left its record and its flag flew
  -- on, the author saw Grubstake attack an empty building under its flag.) (And any building a garrison has held, kept:
  -- one set down by a mission or a test, its flag still taken down when it empties.)
  storage.flag_towns = storage.flag_towns or {}
  local towns = storage.flag_towns
  for un, e in pairs(storage.town_buildings or {}) do towns[un] = e end
  for un, g in pairs(storage.garrisons or {}) do if g.e then towns[un] = g.e end end
  for un, e in pairs(towns) do
    if not e.valid then
      towns[un] = nil
    else
      local g = (storage.garrisons or {})[un]
      local held = g and g.men and #g.men > 0
      local b = e.prototype.collision_box
      local p = {x = e.position.x + b.left_top.x + 0.6, y = e.position.y + b.left_top.y + 0.4}
      update("g" .. un, p, held and production.faction(g.force) or nil, 1, held and g.force or nil, s, true)
    end
  end
end

-- What a viewer sees flying at a site (a test's reading): its faction and height, or nil.
function flags.seen(key, viewer)
  local f = storage.flags and storage.flags[key]
  local s = f and f.seen[viewer]
  return s or nil
end

-- The tint a viewer's drawn flag wears there (a test's reading): {r, g, b} or nil.
function flags.tint(key, viewer)
  local f = storage.flags and storage.flags[key]
  local d = f and f.drawn[viewer]
  local c = d and d.team and d.team.valid and d.team.color
  return c and {r = c.r, g = c.g, b = c.b} or nil
end

return flags
