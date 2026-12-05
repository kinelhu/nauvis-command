-- Order lines (the UI pass, 2026-11-29; Generals' waypoint lines): from each unit the player has selected to where its
-- order sends it, while it is on its way: green a move, orange an attack-move, red an attack, blue a capture's target,
-- yellow a harvester's leg (to ore or its dock), a small ring at the end; then on along its waypoints (rec.queue,
-- ALT + right-click), leg by leg, each its own colour.
-- Drawn for the selecting player only, redrawn each half second (a line follows its unit).
--   storage.lines = {[player] = {render objects}}
local registry = require("scripts.registry")

local lines = {}
local COLOUR = {move = {0.4, 1, 0.4, 0.55}, attackmove = {1, 0.7, 0.25, 0.6}, attack = {1, 0.3, 0.25, 0.65},
  capture = {0.4, 0.8, 1, 0.6}, harvest = {1, 0.85, 0.2, 0.6}}
local MOST = 40       -- lines a player at most (a big selection: the first MOST)
local NEAR = 3        -- a unit this close to its goal draws no line

function lines.init() storage.lines = storage.lines or {} end

-- Where a unit's order sends it, and the order's kind; nil when it has arrived or has no goal.
function lines.goal(rec)
  local s = rec.spec
  if not (s and COLOUR[s.kind]) then return nil end
  local to = s.pos
  if s.target then
    local t = registry.get(s.target)
    if t then to = t.position end
  end
  if not to then return nil end
  local p = rec.e.position
  local tx, ty = to.x or to[1], to.y or to[2]
  if (p.x - tx) ^ 2 + (p.y - ty) ^ 2 <= (NEAR + (s.radius or 0)) ^ 2 then return nil end
  return {x = tx, y = ty}, s.kind
end

local function clear(pi)
  for _, o in ipairs(storage.lines[pi] or {}) do if o.valid then o.destroy() end end
  storage.lines[pi] = nil
end

function lines.tick(tick)
  if tick % 30 ~= 17 then return end
  for _, p in pairs(game.connected_players) do
    local pi = p.index
    clear(pi)
    local sel = storage.cmd and storage.cmd.selected[pi]
    if sel then
      local objs, n = {}, 0
      for id in pairs(sel) do
        if n >= MOST then break end
        local e, rec = registry.get(id)
        if e and rec then
          local to, kind = lines.goal(rec)
          local q = rec.queue or {}
          -- (Arrived at its goal with waypoints still queued: the legs from the goal on.)
          if not to and #q > 0 and rec.spec and rec.spec.pos then to, kind = rec.spec.pos, rec.spec.kind end
          local function leg(from, at, k)
            local c = COLOUR[k] or COLOUR.move
            objs[#objs + 1] = rendering.draw_line{color = c, width = 1.5, from = from, to = at, surface = e.surface, players = {pi},
              dash_length = 0.6, gap_length = 0.4}
            objs[#objs + 1] = rendering.draw_circle{color = c, radius = 0.35, width = 1.5, filled = false, target = at,
              surface = e.surface, players = {pi}}
          end
          if to then
            n = n + 1
            leg(e, to, kind)
            local last = to
            for _, w in ipairs(q) do
              if w.pos then leg({x = last.x, y = last.y}, w.pos, w.kind); last = w.pos end
            end
          end
        end
      end
      storage.lines[pi] = objs
    end
  end
end

-- (The uitest's: how many lines the player sees.)
function lines.count(pi)
  local n = 0
  for _, o in ipairs(storage.lines[pi] or {}) do if o.valid and o.type == "line" then n = n + 1 end end
  return n
end

return lines
