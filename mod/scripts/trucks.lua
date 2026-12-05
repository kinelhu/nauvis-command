-- The harvester's round, C&C's (both sides': Grubstake's ore truck, the Engineer's harvester; DESIGN.md, "Harvesting as
-- C&C's", 2026-12-05): to ore, where its load grows while it stands on ore tiles (shared.HARVEST.fill seconds for a full
-- load, the field losing shared.HARVEST.load for it), to its refinery's dock, a fixed spot beside the refinery, where it
-- unloads shared.HARVEST.unload seconds and its load is paid into the ledger (shared.TRUCK.pays for a full load of ore),
-- and back to the field it last filled at. One harvester docks at a refinery at a time; the others wait at a queue spot
-- off the dock's lane or go to a free refinery. No ore on a dock (within shared.HARVEST.clear) or its approach lane is
-- harvested, so no harvester fills and unloads where it stands.
-- Its spec stays "harvest" (spec.at: a field the player sent it to; spec.dock: a refinery's id it was sent to unload at);
-- each leg is an order to a point (rec.spec.pos), which a swap gives again. Taken off its round (a move, a stop), it
-- keeps its load and pauses; standing so shared.HARVEST.resume seconds, it goes back to work by itself (C&C's).
--   rec.harvest = {state, since, load (0 to 1 of a full load), worth (the load's worth in full loads of ore), ore (its
--     target tile), at (the field it works), ref (the registry id of the refinery it unloads at), claim, still, ...}
--   storage.trucks_docks = {[refinery id] = {x, y, nx, ny, tx, ty, half, by (the id of the harvester holding it)}}
-- (The world's ore is the harvesters' to read: this is the economy's mechanism, not the AI's knowledge.)
local shared = require("shared")
local registry = require("scripts.registry")
local ledger = require("scripts.ledger")
local base = require("scripts.base")
local ore = require("scripts.ore")
local drive = require("scripts.drive")

local trucks = {}
-- (Its idle alert: EVA's "Harvester idle", the place for SPACE. Set by control.lua: eva is above this module.)
trucks.on_idle = nil

local EVERY = 30
local H = shared.HARVEST

local function d2(p, q) return (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 end
local function near(p, q, r) return d2(p, q) <= r * r end

local function docks() storage.trucks_docks = storage.trucks_docks or {}; return storage.trucks_docks end

-- A spot a harvester can stand at: no building, tree, rock or cliff (the engine's object layer, cars and units aside)
-- within 2 tiles, no water within 1.5.
local function clear_at(s, q)
  for _, e in pairs(s.find_entities_filtered{area = {{q.x - 2, q.y - 2}, {q.x + 2, q.y + 2}}, collision_mask = "object"}) do
    if e.type ~= "car" and e.type ~= "unit" and e.type ~= "character" then return false end
  end
  return s.count_tiles_filtered{area = {{q.x - 1.5, q.y - 1.5}, {q.x + 1.5, q.y + 1.5}}, collision_mask = "water_tile", limit = 1} == 0
end

-- A refinery's dock, fixed at its first use: 3 tiles out from the middle of one of its four sides (a hull's half and a
-- tile: at 2 the driver's goal was moved off it, the hull not fitting there). The side toward its
-- nearest ore, unless ore lies within shared.HARVEST.clear of that spot or the spot is blocked; then the next side by
-- the same measure. (Before 2026-12-05 the dock was the side toward wherever the harvester came from, and a refinery by
-- its field had its dock within reach of ore: a harvester filled and unloaded there without moving, the play test.)
local function dock_of(id, ref)
  local D = docks()
  local d = D[id]
  if d then return d end
  local cb = ref.prototype.collision_box
  local p, s = ref.position, ref.surface
  local sides = {
    {x = p.x, y = p.y + cb.right_bottom.y + 3, nx = 0, ny = 1, half = cb.right_bottom.x},
    {x = p.x, y = p.y + cb.left_top.y - 3, nx = 0, ny = -1, half = cb.right_bottom.x},
    {x = p.x + cb.right_bottom.x + 3, y = p.y, nx = 1, ny = 0, half = cb.right_bottom.y},
    {x = p.x + cb.left_top.x - 3, y = p.y, nx = -1, ny = 0, half = cb.right_bottom.y}}
  -- (Toward its nearest ore within the search, else the nearest field's middle.)
  local toward
  local list = s.find_entities_filtered{type = "resource", position = p, radius = 40}
  local bd
  for _, o in pairs(list) do
    if o.prototype.resource_category == "basic-solid" then
      local dd = d2(o.position, p)
      if not bd or dd < bd then toward, bd = o.position, dd end
    end
  end
  if not toward then
    for _, f in ipairs(ore.fields()) do
      local dd = d2(f, p)
      if not bd or dd < bd then toward, bd = {x = f.x, y = f.y}, dd end
    end
  end
  local best, bs
  for i, q in ipairs(sides) do
    local score = toward and math.sqrt(d2(q, toward)) or i
    -- (Each ore tile within shared.HARVEST.clear of it, ore lost to the harvest, 2 tiles more: a refinery against its
    -- field docks on a side away from it, scenario harvestpark.)
    score = score + 2 * s.count_entities_filtered{type = "resource", position = q, radius = H.clear}
    if not clear_at(s, q) then score = score + 1000 end
    if not bs or score < bs then best, bs = q, score end
  end
  -- (Its sideways direction, for the queue spots: toward its ore first. The first spot on the far hand had a harvester
  -- drive round the refinery and across the dock's lane to wait, scenario outposts.)
  best.tx, best.ty = -best.ny, best.nx
  if toward and (toward.x - best.x) * best.tx + (toward.y - best.y) * best.ty < 0 then best.tx, best.ty = -best.tx, -best.ty end
  D[id] = best
  return best
end

-- Where the k-th harvester waits for a dock: off the dock's lane, out past the refinery's corner on the dock's side, on
-- either hand in turn (its ore's hand first), each a hull's length further. (Beside the corner, 6 tiles from the dock,
-- four harvesters jammed the way in, scenario harvestshare n=4.)
local function queue_spot(d, k)
  local side = (k % 2 == 1) and 1 or -1
  local off = d.half + 5 + 5 * math.floor((k - 1) / 2)
  return {x = d.x + d.tx * off * side + d.nx * 3, y = d.y + d.ty * off * side + d.ny * 3}
end

-- A dock's lane: 6 tiles out from it, square to its side. A harvester not yet in front of its dock drives there first,
-- then in along the lane. (Bound for a dock on its refinery's far side, a harvester drove the wall round the corner and
-- pressed on it 4 minutes, scenario outposts.)
local function lane(d) return {x = d.x + d.nx * 6, y = d.y + d.ny * 6} end
local function in_front(q, d) return (q.x - d.x) * d.nx + (q.y - d.y) * d.ny > -1 end

-- The refineries of a force with their docks: {id, e, dock}.
local function refineries(force)
  local out = {}
  for _, b in ipairs(base.list(force)) do
    if shared.REFINERIES[b.name] and b.e.valid then out[#out + 1] = {id = b.id, e = b.e, dock = dock_of(b.id, b.e)} end
  end
  return out
end

-- Ore a harvester may take: basic ore, not under a refinery (a truck went for the tile under one built on its field's
-- edge and stood at its wall for good, scenario ai), not within shared.HARVEST.clear of a dock nor within
-- shared.HARVEST.lane of the dock's approach lane (shared.HARVEST.approach tiles straight out from it). A refinery
-- against its field loses only that: its harvesters fill a tile or two from the dock, C&C's.
local function harvestable(o, refs)
  if o.prototype.resource_category ~= "basic-solid" then return false end
  local p = o.position
  for _, r in ipairs(refs) do
    local b = r.e.bounding_box
    if p.x > b.left_top.x - 0.5 and p.x < b.right_bottom.x + 0.5 and p.y > b.left_top.y - 0.5 and p.y < b.right_bottom.y + 0.5 then return false end
    local d = r.dock
    if near(p, d, H.clear) then return false end
    -- (The lane: the point's distance from the segment straight out from the dock.)
    local along = (p.x - d.x) * d.nx + (p.y - d.y) * d.ny
    if along >= 0 and along <= H.approach and math.abs((p.x - d.x) * d.ny - (p.y - d.y) * d.nx) <= H.lane then return false end
  end
  return true
end

-- The ore under a harvester (within shared.HARVEST.under of its middle), the richest; nil if none.
local function ore_under(e, refs)
  local best
  for _, o in pairs(e.surface.find_entities_filtered{type = "resource", position = e.position, radius = H.under}) do
    if harvestable(o, refs) and (not best or o.amount > best.amount) then best = o end
  end
  return best
end

-- The tiles other harvesters of its side are going to or working (each a penalty, so two spread over a field).
local function taken(recs, me, force)
  local out = {}
  for _, r in ipairs(recs) do
    local h = r.harvest
    if r ~= me and h and h.ore and h.ore.valid and r.e.valid and r.e.force.name == force then out[#out + 1] = h.ore.position end
  end
  return out
end

-- The ore to go to. With a field to work (h.at), the tile nearest it within shared.HARVEST.field; else the round's
-- shortest: the drive to it and from it to the nearest dock. (By the drive to it alone, a harvester whose home field ran
-- out took the enemy's home field when it was nearer than its own far one: the ore fields, 2026-11-30.)
local function pick(e, h, refs, others)
  local s, from = e.surface, e.position
  local function penalty(p)
    local n = 0
    for _, q in ipairs(others) do if near(p, q, 3) then n = n + 8 end end
    if h.bad and h.bad[p.x .. "," .. p.y] then n = n + 1000 end
    return n
  end
  if h.at then
    local best, bd
    for _, o in pairs(s.find_entities_filtered{type = "resource", position = h.at, radius = H.field}) do
      if harvestable(o, refs) then
        local d = math.sqrt(d2(o.position, from)) + 0.5 * math.sqrt(d2(o.position, h.at)) + penalty(o.position)
        if not bd or d < bd then best, bd = o, d end
      end
    end
    if best then return best end
    h.at = nil
  end
  if #refs == 0 then return nil end
  local centre = refs[1].e.position
  local bd0
  for _, r in ipairs(refs) do local dd = d2(r.e.position, from); if not bd0 or dd < bd0 then centre, bd0 = r.e.position, dd end end
  local best, bd
  for _, o in pairs(s.find_entities_filtered{type = "resource", position = centre, radius = H.search}) do
    if harvestable(o, refs) then
      local p = o.position
      local back
      for _, r in ipairs(refs) do local dd = d2(p, r.dock); if not back or dd < back then back = dd end end
      local d = math.sqrt(d2(p, from)) + math.sqrt(back) + penalty(p)
      if not bd or d < bd then best, bd = o, d end
    end
  end
  return best
end

local function leg(rec, pos, radius)
  local sp = rec.spec
  if sp.pos and sp.pos.x == pos.x and sp.pos.y == pos.y then
    -- (The same leg given again only to a car whose drive ended short of it, standing 2 s: given once, a harvester
    -- whose way was blocked stood 4 tiles from its dock for good, scenario harvestshare n=4.)
    local h, v = rec.harvest, rec.dv
    if not (rec.mover == "car" and v and v.state == "idle" and h and (h.still or 0) >= 4
      and not near(rec.e.position, pos, (sp.radius or 1) + 2)) then return end
  end
  rec.spec = {kind = "harvest", pos = {x = pos.x, y = pos.y}, radius = radius or 1}
  -- (Its stillness counted afresh from a new leg: a harvester that had stood filling took its next tile for one it
  -- could not reach.)
  if rec.harvest then rec.harvest.still = 0 end
  registry.order(rec.id, rec.spec)
end

local function has(refs, id) for _, r in ipairs(refs) do if r.id == id then return true end end return false end

-- Whether a dock's holder still holds it: alive, on its round, bound for or unloading at that refinery.
local function holds(rid, ref_id)
  local rec = rid and registry.rec(rid)
  local h = rec and rec.harvest
  return h ~= nil and rec.e and rec.e.valid and rec.spec ~= nil and rec.spec.kind == "harvest" and h.ref == ref_id and h.claim == true
    and (h.state == "to_refinery" or h.state == "unloading")
end

-- The refinery to unload at: this trip's (h.ref) or its home (h.home, the player's) while it stands; else the nearest by
-- its dock, each harvester already bound for one counting as shared.HARVEST.busy tiles more (a free refinery first).
local function choose(rec, refs, recs)
  local h = rec.harvest
  -- (This trip's, else the one the player sent it to: C&C's harvester keeps the refinery it was sent to.)
  for _, r in ipairs(refs) do if r.id == h.ref then return r end end
  for _, r in ipairs(refs) do if r.id == h.home then return r end end
  local load = {}
  for _, o in ipairs(recs) do
    local oh = o.harvest
    if o ~= rec and oh and oh.ref and o.spec and o.spec.kind == "harvest" and (oh.state == "to_refinery" or oh.state == "queued" or oh.state == "unloading") then
      load[oh.ref] = (load[oh.ref] or 0) + 1
    end
  end
  local best, bd
  for _, r in ipairs(refs) do
    local d = math.sqrt(d2(r.dock, rec.e.position)) + (load[r.id] or 0) * H.busy
    if not bd or d < bd then best, bd = r, d end
  end
  return best
end

-- An engine unit's way cleared of its side's parked cars (Grubstake's ore truck is a unit; the driver's make-way is
-- between cars): each car standing within 4 tiles of it and not behind it drives 5 tiles aside, square to the way.
-- (A Wheels buggy parked by the field held a truck in the engine's stale state with the dock its own, and the other
-- truck queued for it for good: 500 earned by 4:00 where the round before earned 3,250, scenario plans.)
local function clear_way(rec, goal)
  local e = rec.e
  local p = e.position
  local dx, dy = goal.x - p.x, goal.y - p.y
  local n = math.sqrt(dx * dx + dy * dy)
  if n < 0.1 then return end
  dx, dy = dx / n, dy / n
  for _, c in pairs(e.surface.find_entities_filtered{position = p, radius = 4, type = "car", force = e.force}) do
    local cid = registry.id(c)
    local cr = cid and registry.rec(cid)
    local busy = cr and cr.harvest and (cr.harvest.state == "filling" or cr.harvest.state == "unloading")
    if cr and cr.mover == "car" and cr.dv and cr.dv.state == "idle" and not busy then
      local qx, qy = c.position.x - p.x, c.position.y - p.y
      if qx * dx + qy * dy > -1 then
        local side = (qy * dx - qx * dy) >= 0 and 1 or -1
        drive.go(cr, {x = c.position.x - dy * side * 5, y = c.position.y + dx * side * 5}, 2)
        cr.dv.aside = true
        storage.trucks_cleared = (storage.trucks_cleared or 0) + 1
      end
    end
  end
end

-- A harvester's load in credits (its card's counter).
function trucks.carried(rec)
  local h = rec and rec.harvest
  return h and math.floor(shared.TRUCK.pays * (h.worth or 0) + 0.5) or 0
end

-- Orders a harvester may take back up from by itself (C&C's: a harvester left standing goes back to work).
local RESUMES = {hold = true, move = true, attackmove = true, guard = true}

function trucks.tick(tick, recs)
  if tick % EVERY ~= 0 then return end
  local refs_of, waiting = {}, {}
  -- (Who waits at each refinery's queue, earliest first: the dock goes to them before a newcomer.)
  for _, rec in ipairs(recs) do
    local h = rec.harvest
    if h and h.state == "queued" and h.ref and rec.spec and rec.spec.kind == "harvest" and rec.e.valid then
      local w = waiting[h.ref]
      if not w or h.since < w.since or (h.since == w.since and rec.id < w.id) then waiting[h.ref] = {id = rec.id, since = h.since} end
    end
  end
  for _, rec in ipairs(recs) do
    if shared.HARVESTERS[rec.base] and rec.kind == "unit" and rec.e.valid then
      local e, force = rec.e, rec.e.force.name
      local h = rec.harvest
      if not h then h = {state = "to_ore", load = 0, worth = 0}; rec.harvest = h end
      -- (A save from before 2026-12-05: a harvester bound for its refinery carried a full load, its worth h.value.)
      if h.load == nil then
        h.load = (h.state == "to_refinery" or h.state == "unloading") and 1 or 0
        h.worth, h.value = h.load * (h.value or 1), nil
      end
      local q = e.position
      if h.last and math.abs(h.last.x - q.x) < 0.3 and math.abs(h.last.y - q.y) < 0.3 then h.still = (h.still or 0) + 1 else h.still = 0 end
      h.last = {x = q.x, y = q.y}
      local spec = rec.spec
      if not (spec and spec.kind == "harvest") then
        -- (Its stillness counted from the order: stopped at its dock after 6 s unloading there, it went back to work
        -- at once, scenario harvestorders.)
        local key = spec or false
        if h.off ~= key then h.off, h.still = key, 0 end
        -- Off its round: paused, its load kept. (Its fill went on while it was moved away, the card's counter climbing,
        -- credits piling up passively in the play test.)
        if h.state == "filling" or h.state == "queued" then h.state = "to_ore" end
        if h.state == "unloading" then h.state = "to_refinery" end
        h.claim, h.idle_since = nil, nil
        -- (Standing shared.HARVEST.resume s with no order or at its goal: back to work. Not a truck the AI sent home from
        -- a raid, spec.stay: its AI sends it back.)
        if (not spec or (RESUMES[spec.kind] and not spec.stay)) and h.still * EVERY >= H.resume * 60 then
          registry.order(rec.id, {kind = "harvest"})
          storage.trucks_resumed = (storage.trucks_resumed or 0) + 1
        end
      else
        h.off = nil
        if not refs_of[force] then refs_of[force] = refineries(force) end
        local refs = refs_of[force]
        -- Sent by the player: to a field (spec.at), to a refinery to unload (spec.dock).
        if spec.at then
          h.at, h.ore, h.bad = {x = spec.at.x, y = spec.at.y}, nil, nil
          h.state = (h.load or 0) >= 1 and "to_refinery" or "to_ore"
          spec.at = nil
        end
        if spec.dock then
          h.home, h.ref, h.claim = spec.dock, spec.dock, nil
          h.state = (h.worth or 0) > 0 and "to_refinery" or "to_ore"
          spec.dock = nil
        end
        local idle = false
        if h.state == "to_ore" then
          if (h.load or 0) >= 1 then h.state = "to_refinery"
          else
            if not (h.ore and h.ore.valid and harvestable(h.ore, refs)) then h.ore = pick(e, h, refs, taken(recs, rec, force)) end
            local under = ore_under(e, refs)
            -- (On ore of the field it is bound for: it stops there and fills. On the way over other ore, it drives on.)
            if under and h.ore and near(under.position, h.ore.position, H.field) then
              h.state, h.since, h.ore = "filling", tick, under
              h.at = h.at or {x = under.position.x, y = under.position.y}
              leg(rec, under.position, 1)
            else
              -- (Standing 3 s short of it: that tile is marked and another taken. A truck stood 3.5 tiles from its ore
              -- by water, its walk never done, scenario grubstake.)
              if h.ore and h.still >= 6 and rec.spec.pos then
                h.bad = h.bad or {}
                h.bad[h.ore.position.x .. "," .. h.ore.position.y] = true
                h.ore, h.still = pick(e, h, refs, taken(recs, rec, force)), 0
              end
              idle = not h.ore
              if h.ore then leg(rec, h.ore.position, 1)
              elseif (h.load or 0) > 0 and #refs > 0 then h.state = "to_refinery" end
            end
          end
        elseif h.state == "filling" then
          local under = ore_under(e, refs)
          if not under then h.state = "to_ore"
          else
            -- Its load grows: a full one in shared.HARVEST.fill s, the tile under it giving what it has.
            local want = math.min(EVERY / (H.fill * 60), 1 - h.load)
            -- (Rounded by the load so far, so a full load takes shared.HARVEST.load exactly: rounded a step at a time it
            -- took 720, scenario grubstake.)
            local amount = math.max(1, math.floor(H.load * (h.load + want) + 0.5) - math.floor(H.load * h.load + 0.5))
            local got = want
            if under.amount <= amount then got = want * under.amount / amount; amount = under.amount end
            -- (Its worth by what it took: gems pay double, shared.ORE_VALUE.)
            h.worth = (h.worth or 0) + got * (shared.ORE_VALUE[under.name] or 1)
            h.load = h.load + got
            if under.amount > amount then under.amount = under.amount - amount else under.deplete() end
            h.ore = under.valid and under or nil
            if h.load >= 1 - 1e-6 then
              h.load = 1
              h.at = {x = q.x, y = q.y}
              h.bad = nil
              h.state = "to_refinery"
              storage.trucks_filled = (storage.trucks_filled or 0) + 1
            end
          end
        end
        if h.state == "to_refinery" or h.state == "queued" then
          local r = #refs > 0 and choose(rec, refs, recs)
          if not r then
            idle = true
          else
            h.ref = r.id
            local d = r.dock
            local D = docks()
            if not holds(D[r.id].by, r.id) then D[r.id].by = nil end
            if h.claim and D[r.id].by ~= rec.id then h.claim = nil end
            local w = waiting[r.id]
            -- (The dock taken within shared.HARVEST.approach tiles of it, if free and nobody waited longer.)
            if not h.claim and near(q, d, H.approach) and not D[r.id].by and (not w or w.id == rec.id) then
              D[r.id].by, h.claim, h.claim_at = rec.id, true, tick
              if h.state == "queued" then h.state = "to_refinery" end
            end
            if h.claim then
              -- (At its dock, or stood still beside it: a truck may stall a little short of a spot by a building.)
              -- (Only once on its way there: a harvester that had stood filling within that of its dock unloaded where it
              -- stood, scenario harvestpark.)
              local sp = rec.spec.pos
              local going = sp ~= nil and sp.x == d.x and sp.y == d.y
              if near(q, d, H.dock_r) or (going and h.still >= 4 and near(q, d, H.dock_r + 1.5)) then
                h.state, h.since = "unloading", tick
              else leg(rec, in_front(q, d) and d or lane(d), 1) end
            elseif near(q, d, H.approach) then
              -- (Taken: it waits at a queue spot off the lane, its own among the others'.)
              if h.state ~= "queued" or not h.qk then
                local used = {}
                for _, o in ipairs(recs) do
                  local oh = o.harvest
                  if o ~= rec and oh and oh.state == "queued" and oh.ref == r.id and oh.qk then used[oh.qk] = true end
                end
                local k = 1
                while used[k] do k = k + 1 end
                if h.state ~= "queued" then h.since = tick end
                h.state, h.qk = "queued", k
              end
              leg(rec, queue_spot(d, h.qk or 1), 1)
            else
              leg(rec, d, 1)
            end
          end
        elseif h.state == "unloading" and not has(refs, h.ref) then
          -- (Its refinery lost while it unloaded: no pay, to another with its load.)
          h.state, h.ref, h.claim = "to_refinery", nil, nil
        elseif h.state == "unloading" and tick - h.since >= H.unload * 60 then
          ledger.add(force, math.floor(shared.TRUCK.pays * (h.worth or 0) + 0.5), "trucks")
          storage.trucks_unloaded = (storage.trucks_unloaded or 0) + 1
          h.load, h.worth, h.claim, h.ore = 0, 0, nil, nil
          local D = docks()
          local d = D[h.ref]
          if d and d.by == rec.id then d.by = nil end
          h.state, h.ref = "to_ore", nil
          -- (Off the dock at once: its next leg, to its field; with no ore anywhere, aside to a queue spot.)
          h.ore = pick(e, h, refs, taken(recs, rec, force))
          if h.ore then leg(rec, h.ore.position, 1)
          elseif d then leg(rec, queue_spot(d, 1), 1) end
        end
        -- (An engine unit standing 3 s short of its leg: its side's parked cars asked aside and its leg given again. A
        -- dock not reached shared.HARVEST.hold s after it was taken is let go: one that cannot reach it holds up nobody.)
        local sp = rec.spec.pos
        if rec.mover ~= "car" and sp and (h.state == "to_ore" or h.state == "to_refinery" or h.state == "queued")
          and h.still >= 6 and h.still % 6 == 0 and not near(q, sp, (rec.spec.radius or 1) + 2) then
          clear_way(rec, sp)
          registry.order(rec.id, rec.spec)
        end
        if h.claim and h.state == "to_refinery" and tick - (h.claim_at or tick) >= H.hold * 60 then
          -- (To the back of the queue: a harvester pressed on its refinery's corner 50 s held the dock and another
          -- waited the while, scenario outposts.)
          local D = docks()
          if D[h.ref] and D[h.ref].by == rec.id then D[h.ref].by = nil end
          h.claim, h.state, h.since, h.qk = nil, "queued", tick, nil
          storage.trucks_let_go = (storage.trucks_let_go or 0) + 1
        end
        -- (Idle 10 s on end, no refinery or no ore in reach: said once until it works again.)
        h.idle_since = idle and (h.idle_since or tick) or nil
        if not idle then h.idle_said = nil end
        if h.idle_since and tick - h.idle_since >= 600 and not h.idle_said then
          h.idle_said = true
          storage.trucks_idle_said = (storage.trucks_idle_said or 0) + 1
          if trucks.on_idle then trucks.on_idle(force, e.position) end
        end
      end
    end
  end
end

return trucks
