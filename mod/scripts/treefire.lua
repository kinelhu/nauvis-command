-- Trees set alight (shared.TREEFIRE; the author, 2026-12-04, of the trailer's napalm shot). A napalm drum's burst
-- lights every tree within the napalm's `reach` of it, each after a seeded `delay` (the stream "treefire"), so the wood
-- catches over a few seconds; a burning man (deaths.lua) lights the trees within `touch` of him. A tree alight carries
-- an ert-tree-fire (prototypes/favours.lua: vanilla's fire on a tree, no spread) and takes `dps` of the napalm's damage
-- till it falls (the engine's fire on a tree hurt it not at all: scenario treefire, 12 trees standing under their fires
-- after 15 s), its fire put out with it or after `last` seconds. Nothing spreads of itself: the fire stays where it was
-- set, never a forest fire.
--   storage.treefire = {due = {{tree, at}}, burning = {{tree, fire, ends}}, lit = {[x .. "," .. y] = tick its fire is
--   out}, n}
local shared = require("shared")
local rng = require("scripts.rng")

local treefire = {}
local T = shared.TREEFIRE

local function S()
  storage.treefire = storage.treefire or {due = {}, burning = {}, lit = {}, n = 0}
  return storage.treefire
end

local function key(p) return string.format("%.2f,%.2f", p.x, p.y) end

-- A tree set to catch `after` ticks from now (once: a tree lit or due is let be).
function treefire.light(tree, after)
  if storage.off and storage.off.treefire then return end
  if not (tree and tree.valid and tree.type == "tree") then return end
  local s, k = S(), key(tree.position)
  if s.lit[k] then return end
  local at = game.tick + (after or 0)
  s.lit[k] = at + T.last * 60
  s.due[#s.due + 1] = {tree = tree, at = at}
end

-- Every tree within `r` of `pos` set to catch, each after a seeded 0 to `delay` seconds.
function treefire.around(surface, pos, r, delay)
  if storage.off and storage.off.treefire then return end
  local trees = surface.find_entities_filtered{position = pos, radius = r, type = "tree"}
  -- (By position: the stream drawn in the same order each run.)
  table.sort(trees, function(a, b)
    if a.position.x ~= b.position.x then return a.position.x < b.position.x end
    return a.position.y < b.position.y
  end)
  for _, t in ipairs(trees) do treefire.light(t, math.floor(rng.float("treefire") * delay * 60)) end
end

-- Each 10 ticks: the trees whose time has come catch; those alight burn, and fall or go out.
function treefire.tick(tick)
  local s = storage.treefire
  if not s then return end
  if tick % 600 == 0 then for k, t in pairs(s.lit) do if t < tick then s.lit[k] = nil end end end
  for i = #s.due, 1, -1 do
    local d = s.due[i]
    if not d.tree.valid then
      table.remove(s.due, i)
    elseif tick >= d.at then
      local f = d.tree.surface.create_entity{name = "ert-tree-fire", position = d.tree.position}
      s.burning[#s.burning + 1] = {tree = d.tree, fire = f, ends = tick + T.last * 60}
      s.n = s.n + 1
      table.remove(s.due, i)
    end
  end
  for i = #s.burning, 1, -1 do
    local b = s.burning[i]
    if b.tree.valid and tick < b.ends then b.tree.damage(T.dps / 6, "neutral", "ert-napalm") end
    if not b.tree.valid or tick >= b.ends then
      if b.fire and b.fire.valid then b.fire.destroy() end
      table.remove(s.burning, i)
    end
  end
end

function treefire.count() return storage.treefire and storage.treefire.n or 0 end

return treefire
