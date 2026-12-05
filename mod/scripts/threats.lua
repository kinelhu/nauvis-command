-- Threat calls (Phase A, A2; the mechanics consult's item 7, the UI consult's item 4): what EVA tells a side of the
-- danger it cannot see on screen, each with its place (eva.at: SPACE goes there, a ring is drawn).
--   derrick under attack (a derrick of the side's hit by another side), engineer under attack, our units under attack
--   (units more than FAR tiles from any building of the side: near the base, "our base is under attack" says it),
--   structure lost; each 2 s: enemy base located (the enemy's headquarters first in the side's sight), and with a
--   radar on, an enemy force approaching (APPROACH or more enemy units in the side's sight within RADAR of a radar of
--   its), named by the way it comes from (its middle's bearing from the side's headquarters).
-- What the side sees, never what it does not: the sight module's cells and the side's own buildings alone.
local shared = require("shared")
local registry = require("scripts.registry")
local base = require("scripts.base")
local derricks = require("scripts.derricks")
local sight = require("scripts.sight")
local eva = require("scripts.eva")

local threats = {}

local FAR, APPROACH, RADAR = 40, 4, 80
threats.radar_on = nil   -- set by control.lua: sidebar.radar_on

local function enemy_cause(e, force)
  local c = e.cause
  return c and c.valid and c.force.name ~= force and c.force.name ~= "neutral"
end

function threats.derrick_hit(e)
  local id = registry.id(e.entity)
  local d = id and derricks.of_id(id)
  if not (d and d.owner) or not enemy_cause(e, d.owner) then return end
  if eva.say(d.owner, "derrick-attack") then eva.at(d.owner, d.pos) end
end

function threats.unit_hit(e)
  local en = e.entity
  local force = en.force.name
  if not enemy_cause(e, force) then return end
  local id = registry.id(en)
  local rec = id and registry.rec(id)
  if not rec then return end
  -- (Any side's capturer: the engineer, Grubstake's claim jumper.)
  if shared.CAPTURERS[rec.base] then
    if eva.say(force, "engineer-attack") then eva.at(force, en.position) end
    return
  end
  if not eva.ready(force, "units-attack") then return end
  local p = en.position
  for _, b in ipairs(base.list(force)) do
    local q = b.e.position
    if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 < FAR * FAR then return end
  end
  if eva.say(force, "units-attack") then eva.at(force, p) end
end

function threats.died(e)
  local en = e.entity
  if not (en.valid and e.force and e.force ~= en.force) then return end
  local id = registry.id(en)
  local rec = id and registry.rec(id)
  if rec and rec.kind == "building" and rec.base ~= "ert-wall" and shared.BUILD[rec.base] then
    if eva.say(en.force.name, "structure-lost") then eva.at(en.force.name, en.position) end
  end
end

-- Another side, not a friend, not the neutral: hostile (is_enemy is false under a cease fire, which hides no enemy).
local function hostile(f, g) return f ~= g and not f.get_friend(g) and g.name ~= "neutral" and g.name ~= "enemy" end

local function home_of(force)
  for _, b in ipairs(base.list(force)) do if shared.HEADQUARTERS[b.name] then return b.e.position end end
end

local function bearing(from, to)
  local dx, dy = to.x - from.x, to.y - from.y
  if math.abs(dx) > math.abs(dy) then return dx > 0 and "east" or "west" end
  return dy > 0 and "south" or "north"
end

-- What its scouts saw (the fun consult: "scouting pays, but the player is not told what it saw"; Grubstake's opening
-- was named in the debrief alone): EVA once a game on the first sight of an enemy's drone shed, its second bunkhouse,
-- its second motor pool, its first mortar buggy. storage.scouted[force] = {seen = {[id] = name}, said = {[line] = true}}.
-- (And the Engineer's for a Grubstake player, 2026-12-04: its roboport's drones, its artillery truck, its second
-- barracks and second vehicle bay.)
local SCOUT_ONE = {["ert-drone-shed"] = "scout-air", ["ert-mortar-buggy"] = "scout-artillery", ["ert-roboport"] = "scout-air",
  ["ert-artillery-truck"] = "scout-artillery"}
local SCOUT_TWO = {["ert-bunkhouse"] = "scout-infantry", ["ert-motor-pool"] = "scout-vehicles", ["ert-barracks"] = "scout-infantry",
  ["ert-vehicle-bay"] = "scout-vehicles"}
local function scout(force, g)
  storage.scouted = storage.scouted or {}
  local s = storage.scouted[force] or {seen = {}, said = {}}
  storage.scouted[force] = s
  local function seen(id, name, q)
    if s.seen[id] or not sight.visible(force, q.x, q.y) then return end
    s.seen[id] = name
    local line = SCOUT_ONE[name]
    if not line and SCOUT_TWO[name] then
      local n = 0
      for _, k in pairs(s.seen) do if k == name then n = n + 1 end end
      if n >= 2 then line = SCOUT_TWO[name] end
    end
    if line and not s.said[line] and eva.say(force, line) then s.said[line] = true; eva.at(force, q) end
  end
  for _, b in ipairs(base.list(g.name)) do if SCOUT_ONE[b.name] or SCOUT_TWO[b.name] then seen(b.id, b.name, b.e.position) end end
  for _, rec in ipairs(registry.each()) do
    if rec.base and SCOUT_ONE[rec.base] and rec.kind == "unit" and rec.e.valid and rec.e.force == g then seen(rec.id, rec.base, rec.e.position) end
  end
end

function threats.tick(tick)
  if tick % 120 ~= 31 then return end
  -- (Every side with a headquarters: the AI's lines are said to nobody and read by nothing.)
  for _, f in pairs(game.forces) do
    local force = f.name
    local home = home_of(force)
    if home then
      -- The enemy's headquarters, first seen.
      if eva.ready(force, "enemy-base") then
        for _, g in pairs(game.forces) do
          if hostile(f, g) then
            for _, b in ipairs(base.list(g.name)) do
              local q = b.e.position
              if shared.HEADQUARTERS[b.name] and sight.visible(force, q.x, q.y) then
                if eva.say(force, "enemy-base") then eva.at(force, q) end
              end
            end
          end
        end
      end
      for _, g in pairs(game.forces) do if hostile(f, g) then scout(force, g) end end
      -- An enemy force near a radar of its, seen.
      if threats.radar_on and threats.radar_on(force) then
        local radars = {}
        for _, b in ipairs(base.list(force)) do if shared.MINIMAP.radars[b.name] then radars[#radars + 1] = b.e.position end end
        local n, sx, sy = 0, 0, 0
        for _, rec in ipairs(registry.each()) do
          if rec.kind == "unit" and rec.e.valid and hostile(f, rec.e.force) and not rec.hidden then
            local q = rec.e.position
            if sight.visible(force, q.x, q.y) then
              for _, r in ipairs(radars) do
                if (q.x - r.x) ^ 2 + (q.y - r.y) ^ 2 < RADAR * RADAR then n, sx, sy = n + 1, sx + q.x, sy + q.y; break end
              end
            end
          end
        end
        if n >= APPROACH then
          local mid = {x = sx / n, y = sy / n}
          local kind = "approach-" .. bearing(home, mid)
          if eva.ready(force, kind) and eva.say(force, kind) then eva.at(force, mid) end
        end
      end
    end
  end
end

return threats
