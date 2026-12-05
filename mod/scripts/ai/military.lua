-- Layer 4, military (DESIGN.md): squads with roles, ordered at squad level only (never a unit's micro).
--   scout: one fast unit, sent round the map's derricks and the enemy's start every personality.scout_every seconds,
--     replaced when lost (economy.lua buys it first);
--   hunters: up to two fast units sent at an unarmed enemy it believes in (seen lately) near its derricks or its home;
--   home guard: a quarter of the army, holding by the headquarters;
--   the pool: the rest, gathered at a rally point toward the enemy, in sight of its lane;
--   a wave: the pool sent when its value reaches about shared.AI.wave_share of the income since the last wave (capped at
--     shared.AI.wave_cap units), not before shared.AI.first_attack, at most shared.AI.wave_every apart, at the weakest
--     target it believes in, and never at one it believes stronger than itself (turret suicide); it turns back once it
--     has lost personality.retreat_at of its value.
--   a.roles[id] = "scout" | "hunter" | "guard" | "pool" | "wave"
local shared = require("shared")
local rules = require("scripts.rules")
local own = require("scripts.own")
local belief = require("scripts.ai.belief")
local rng = require("scripts.rng")
local sight = require("scripts.sight")
local powers = require("scripts.powers")
local favours = require("scripts.favours")
local deploy = require("scripts.deploy")
local production = require("scripts.production")
local ledger = require("scripts.ledger")

-- Floating (the author, 2026-11-30): at shared.AI.float.supply of the cap with its.bank in hand, its losses come back
-- as soon as they fall, so it spends men: its waves go whole, and its pushes go whatever defence it believes in, every
-- FLOAT_EVERY minutes. (Grubstake's AI stood at the cap with 18,200 in the field and 28,000 in hand from minute 10, its
-- push going at 16:49; 18 of its units died in the game, a mirror game's after-action record.)
local function floating(ctx) return ctx.a.float == true end

local military = {}
local FIRST_MIN = 4   -- a first wave at its window's close goes with this many (the match check's "4 armed")

local function value(name) return belief.value_of(name) end
local function fast(rec, ctx) return rec.base == ctx.plan.scout end
local function armed(rec) return not shared.UNARMED[rec.base] end

function military.born(ctx, id)
  local rec = own.unit(ctx.force, id)
  if not rec or not armed(rec) then return end
  ctx.a.roles[id] = "pool"
  -- (Floating, with its push going: the new man joins it at once. A push never grew, and the next waited minutes; the
  -- consult's first lever for turning income into fighting.)
  local p = ctx.a.push
  if ctx.a.float and p and p.state == "go" and p.target then
    ctx.a.roles[id] = "wave"
    own.order(ctx.force, id, {kind = "attackmove", pos = {x = p.target.x, y = p.target.y}})
  end
end

local function point(ctx, ahead, side)
  local a = ctx.a
  local h, f = a.home, a.facing
  return {x = h.x + f.x * ahead - f.y * (side or 0), y = h.y + f.y * ahead + f.x * (side or 0)}
end

-- (A wave's muster: MUSTER tiles out toward its target; it goes when MUSTER_SHARE of it stands within MUSTER_R, or
-- after MUSTER_WAIT seconds.)
local MUSTER, MUSTER_R, MUSTER_SHARE, MUSTER_WAIT = 45, 18, 0.8, 45
-- (A derrick's pay as a wave's target, in believed defence it is worth facing.)
local SITE_WORTH = 400
-- (Its pool's share kept home when it reinforces a wave out.)
local REINFORCE_KEEP = 0.25
local REINFORCE_N, REINFORCE_WORTH, REINFORCE_STOP = 5, 1500, 0.3
-- (cap: the group's pace, tiles a second, registry.order's and drive.lua's: a wave of foot and wheels set off at each
-- one's own speed and strung out over 120 to 240 tiles, three dissected games of 2026-11-30.)
local function send(ctx, ids, kind, pos, cap)
  local a = ctx.a
  local n = #ids
  local side = math.ceil(math.sqrt(n))
  for i, id in ipairs(ids) do
    local dx, dy = ((i - 1) % side - (side - 1) / 2) * 2.5, (math.floor((i - 1) / side) - (side - 1) / 2) * 2.5
    own.order(ctx.force, id, {kind = kind, pos = {x = pos.x + dx, y = pos.y + dy}, radius = 1.5, cap = cap})
  end
end
-- Its slowest member's speed (shared.STATS, already scaled), tiles a second.
local function slowest(ctx, ids)
  local v
  for _, id in ipairs(ids) do
    local rec = own.unit(ctx.force, id)
    local st = rec and shared.STATS[rec.base]
    if st and st.speed and (not v or st.speed < v) then v = st.speed end
  end
  return v
end

-- Its army by role, the dead dropped.
local function roster(ctx)
  local by = {scout = {}, hunter = {}, guard = {}, pool = {}, wave = {}, escort = {}, garrison = {}, clearer = {}}
  local live = {}
  for _, rec in ipairs(own.units(ctx.force)) do
    local r = ctx.a.roles[rec.id]
    if not r and armed(rec) then r = "pool"; ctx.a.roles[rec.id] = r end
    -- (A role of no list, "fixed": a unit a mission or a test pins in place, given no task; its own reflexes still act.)
    if r and by[r] then by[r][#by[r] + 1] = rec end
    if r then live[rec.id] = true end
  end
  for id in pairs(ctx.a.roles) do if not live[id] then ctx.a.roles[id] = nil end end
  return by
end

local function scout(ctx, by, tick)
  local a = ctx.a
  if #by.scout == 0 then
    for i, rec in ipairs(by.pool) do
      if fast(rec, ctx) then a.roles[rec.id] = "scout"; table.remove(by.pool, i); by.scout[1] = rec; a.scout_at = nil; break end
    end
  end
  local s = by.scout[1]
  if not s then return end
  if a.scout_at and tick - a.scout_at < a.personality.scout_every * 60 then
    -- On its round: the next stop once it is at this one.
    local stop = a.scout_route and a.scout_route[a.scout_leg]
    if stop and (s.e.position.x - stop.x) ^ 2 + (s.e.position.y - stop.y) ^ 2 < 36 then
      a.scout_leg = a.scout_leg + 1
      local nxt = a.scout_route[a.scout_leg]
      if nxt then own.order(ctx.force, s.id, {kind = "move", pos = nxt, radius = 2}) end
    end
    return
  end
  -- A round: the map's derricks nearest first, but those it believes defended (it lost its scouts to two turrets by a
  -- derrick, round after round, and never saw past them: scenario ai), then the enemy's start from the side.
  local spots = own.derrick_spots(ctx.force)
  local here = s.e.position
  table.sort(spots, function(p, q) return (p.x - here.x) ^ 2 + (p.y - here.y) ^ 2 < (q.x - here.x) ^ 2 + (q.y - here.y) ^ 2 end)
  local route = {}
  for _, d in ipairs(spots) do
    if not d.mine and belief.strength(ctx.force, d.x, d.y, 25) == 0 then route[#route + 1] = {x = d.x + 4, y = d.y + 4} end
  end
  local eh, f = a.enemy_home, a.facing
  local off = (a.stats.scouts % 2 == 0) and 1 or -1
  route[#route + 1] = {x = eh.x - f.x * 40 - f.y * 50 * off, y = eh.y - f.y * 40 + f.x * 50 * off}
  route[#route + 1] = {x = eh.x - f.y * 30 * off, y = eh.y + f.x * 30 * off}
  route[#route + 1] = point(ctx, a.personality.rally)
  a.scout_route, a.scout_leg, a.scout_at = route, 1, tick
  a.stats.scouts = a.stats.scouts + 1
  own.order(ctx.force, s.id, {kind = "move", pos = route[1], radius = 2})
  ctx.log("scout sent round " .. (#route - 1) .. " stops")
end

-- An unarmed enemy it believes in near its derricks or home, seen within its reaction.
local function hunt(ctx, by, tick)
  local a = ctx.a
  if tick % (a.personality.reaction * 60) >= 60 then return end
  local b = belief.of(ctx.force)
  local guard = {a.home}
  for _, d in ipairs(own.derrick_spots(ctx.force)) do if d.mine then guard[#guard + 1] = d end end
  local prey
  for _, u in pairs(b.units) do
    if shared.UNARMED[u.kind] and tick - u.seen <= a.personality.reaction * 60 then
      for _, g in ipairs(guard) do
        if (u.x - g.x) ^ 2 + (u.y - g.y) ^ 2 <= a.personality.hunt_reach ^ 2 then prey = u; break end
      end
    end
    if prey then break end
  end
  if not prey then
    -- (Hunters with nothing to hunt go back to the pool.)
    for _, rec in ipairs(by.hunter) do a.roles[rec.id] = "pool" end
    return
  end
  local hunters = {}
  for _, rec in ipairs(by.hunter) do hunters[#hunters + 1] = rec.id end
  -- (From the pool, then the home guard: with its buggies all guarding, none hunted an engineer at its door, scenario ai.)
  for _, list in ipairs({by.pool, by.guard}) do
    for _, rec in ipairs(list) do
      if #hunters >= (ctx.plan.hunters or 2) then break end
      if rec.base == ctx.plan.hunter then a.roles[rec.id] = "hunter"; hunters[#hunters + 1] = rec.id end
    end
  end
  if #hunters > 0 then
    send(ctx, hunters, "attackmove", {x = prey.x, y = prey.y})
    if not a.hunting or a.hunting.x ~= prey.x or a.hunting.y ~= prey.y then
      a.stats.hunts = a.stats.hunts + 1
      ctx.log("hunters (" .. #hunters .. ") at a " .. prey.kind:gsub("^ert%-", "") .. " seen at " .. math.floor(prey.x) .. "," .. math.floor(prey.y))
    end
    a.hunting = {x = prey.x, y = prey.y}
  end
end

-- The weakest target it believes in: an enemy's derrick or building, scored by what it believes defends it; none it
-- believes stronger than the wave (turret suicide). Nothing believed: the enemy's start.
-- Scars (the author, 2026-11-30, of valley 33: Grubstake's waves went nine times at one held derrick believed
-- undefended, the defenders out of its sight by then, and lost 17 to 4, 7 to 1, 8 to 4): where its waves and pushes
-- lost worth, that worth times shared.AI.scars.weight is believed there too, halving each.half_life seconds. Its own
-- loss is its own knowledge: no read of the enemy.
local function scar(ctx, pos, lost)
  if not pos or lost <= 0 then return end
  local a = ctx.a
  a.scars = a.scars or {}
  table.insert(a.scars, {x = pos.x, y = pos.y, v = lost, tick = game.tick})
  if #a.scars > 40 then table.remove(a.scars, 1) end
  ctx.log(string.format("scarred at %d,%d: %d lost there", math.floor(pos.x), math.floor(pos.y), math.floor(lost)))
end
local function scarred(ctx, x, y)
  local S = shared.AI.scars
  local n = 0
  for _, s in ipairs(ctx.a.scars or {}) do
    if (s.x - x) ^ 2 + (s.y - y) ^ 2 <= S.reach * S.reach then
      n = n + s.v * S.weight * 0.5 ^ ((game.tick - s.tick) / 60 / S.half_life)
    end
  end
  return n
end
military.scarred = scarred

local function target(ctx, worth, ids)
  local a, b = ctx.a, belief.of(ctx.force)
  -- How well the wave breaks buildings: its worth-weighted warhead against structures over a middling 0.5 (0.6 to 2).
  -- A believed defence's structures weigh that much less to it: sappers and dozers go at a turret line a wave of
  -- buggies leaves alone.
  local breaks = 1
  if ids then
    local sw, w = 0, 0
    for _, id in ipairs(ids) do
      local rec = own.unit(ctx.force, id)
      local st = rec and shared.STATS[rec.base]
      local wh = st and st.warhead and shared.WARHEAD[st.warhead]
      if wh then local v = value(rec.base); sw = sw + v * wh.structure; w = w + v end
    end
    if w > 0 then breaks = math.max(0.6, math.min(2, sw / w / 0.5)) end
  end
  local best, bs
  -- (Past its first waves, its generators and production are worth going for: every one of the 21 waves in five
  -- seeds went at a derrick, match.sh.) Never its headquarters: that is the final push's.
  local harass = a.stats.waves + 1 >= a.personality.harass_from
  local function consider(x, y, what, n, kind)
    local du, ds = belief.strength_split(ctx.force, x, y, 20)
    local def = du + ds / breaks + scarred(ctx, x, y)
    -- (What a site pays is worth going for: SITE_WORTH a derrick's pay, by its kind's ai_worth. By defence and distance
    -- alone, a wave of 15 went for an outpost that pays nothing past a middle derrick that pays every second, valley 99
    -- watched.)
    -- (Less the farther from its home, none past the map's middle and on: a site by the enemy's base is no prize for a
    -- wave, its first of 7 went to Grubstake's home derrick and died there.)
    local gain = 0
    if kind then
      local mine = math.sqrt((x - a.home.x) ^ 2 + (y - a.home.y) ^ 2)
      local theirs = math.sqrt((x - a.enemy_home.x) ^ 2 + (y - a.enemy_home.y) ^ 2)
      local near = math.max(0, math.min(1, (theirs - mine) / (theirs + mine) * 2))
      gain = ((shared.CAPTURABLE[kind] or {}).ai_worth or 1) * SITE_WORTH * near
    end
    -- (Its grudge: the derrick it last lost looks weaker to it than it is, its next two waves.)
    if n and a.grudge and a.grudge.n == n and a.grudge.waves > 0 then def = math.max(0, def - shared.AI.grudge.bonus) end
    if def <= worth then
      local dist = math.sqrt((x - a.home.x) ^ 2 + (y - a.home.y) ^ 2)
      local score = def + dist - (harass and (shared.AI_PREFER[what] or 0) or 0) - gain
      if not bs or score < bs then best, bs = {x = x, y = y, what = what, defence = def}, score end
    end
  end
  for n, d in pairs(b.derricks) do if d.owner == a.enemy and not d.dead then consider(d.x, d.y, "derrick", n, d.kind or "derrick") end end
  for _, s in pairs(b.structures) do
    if s.force == a.enemy and not shared.HEADQUARTERS[s.kind] then consider(s.x, s.y, s.kind) end
  end
  if best then return best end
  if belief.strength(ctx.force, a.enemy_home.x, a.enemy_home.y, 30) <= worth then
    return {x = a.enemy_home.x, y = a.enemy_home.y, what = "its start", defence = 0}
  end
end

-- (For a test: what a wave of these would choose, its worth theirs.)
function military.target_for(ctx, ids)
  local worth = 0
  for _, id in ipairs(ids) do local rec = own.unit(ctx.force, id); if rec then worth = worth + value(rec.base) end end
  return target(ctx, worth, ids), worth
end

-- (A test's: these units its wave, sent at pos on an attack-move, as a wave of its own choosing is.)
function military.wave_for(ctx, ids, pos)
  local a = ctx.a
  for _, id in ipairs(ids) do a.roles[id] = "wave" end
  send(ctx, ids, "attackmove", pos)
  a.wave = {sent = 1, at = ctx.tick or game.tick, target = {x = pos.x, y = pos.y, what = "test", defence = 0}}
end

local function sum(list)
  local v = 0
  for _, rec in ipairs(list) do v = v + value(rec.base) end
  return v
end

local function waves(ctx, by, tick)
  local a = ctx.a
  local w = a.wave
  if w then
    local alive, worth = {}, 0
    for _, rec in ipairs(by.wave) do alive[#alive + 1] = rec.id; worth = worth + value(rec.base) end
    if #alive == 0 then
      ctx.log("wave lost whole")
      scar(ctx, w.target, w.sent)
      a.wave = nil
      return
    end
    if not w.back and worth <= w.sent * (1 - a.personality.retreat_at) then
      w.back = true
      a.stats.retreats = a.stats.retreats + 1
      -- (Home to mend, each by its kind's building: a motor pool's or a bunkhouse's side; the rally with none. The
      -- mechanics consult's item 4.)
      local menders = {}
      for _, b in ipairs(own.buildings(ctx.force)) do
        local spec = shared.BUILD[b.name]
        if spec and (spec.opens == "vehicles" or spec.opens == "infantry") and b.e.valid then
          menders[spec.opens] = menders[spec.opens] or b.e.position
        end
      end
      local r = point(ctx, a.personality.rally)
      for _, rec in ipairs(by.wave) do
        local kind = rec.mover == "car" and "vehicles" or "infantry"
        local q = menders[kind]
        own.order(ctx.force, rec.id, {kind = "move", pos = q and {x = q.x + (r.x - q.x) * 0.15, y = q.y + (r.y - q.y) * 0.15} or r, radius = 3})
      end
      ctx.log(string.format("wave turns back: %d of %d left, home to mend", math.floor(worth), math.floor(w.sent)))
      scar(ctx, w.target, w.sent - worth)
      -- (Its foreman calls the retreat when the enemy sees the wave: what the player is watching break.)
      local seen = false
      for _, rec in ipairs(by.wave) do local p = rec.e.position; if sight.visible(a.enemy, p.x, p.y) then seen = true; break end end
      if seen then ctx.bark("radio-fall-back") end
    end
    if w.state == "muster" and not w.back then
      local inn = 0
      for _, rec in ipairs(by.wave) do
        local p = rec.e.position
        if (p.x - w.muster.x) ^ 2 + (p.y - w.muster.y) ^ 2 <= MUSTER_R * MUSTER_R then inn = inn + 1 end
      end
      if inn >= #by.wave * MUSTER_SHARE or tick - w.at > MUSTER_WAIT * 60 then
        w.state, w.at = "go", tick
        local cap = slowest(ctx, alive)
        send(ctx, alive, "attackmove", w.target, cap)
        ctx.log(string.format("wave goes: %d of %d mustered, at %.1f a second", inn, #by.wave, cap or 0))
      end
      return
    end
    -- Reinforcing: while it goes, each 10 s, its pool past a quarter of itself joins it at its pace. (Its pool stood at
    -- home 41 and 49 strong beside a guard of 16 and 23 while waves of 5 and 19 were out, valley 99 dissected.) (In a
    -- batch of REINFORCE_N or REINFORCE_WORTH, and none to a wave that has lost REINFORCE_STOP of what it was sent: one
    -- and two at a time, they walked alone into the defence that held the wave, the author watching 8080.)
    if w.state == "go" and not w.back and tick % 600 < 60 and #by.pool > 0 and sum(by.wave) >= w.sent * (1 - REINFORCE_STOP) then
      table.sort(by.pool, function(p, q) return value(p.base) > value(q.base) end)
      local keep = math.floor(#by.pool * REINFORCE_KEEP)
      local batch, bw = {}, 0
      for i = keep + 1, #by.pool do batch[#batch + 1] = by.pool[i]; bw = bw + value(by.pool[i].base) end
      local ids = {}
      if #batch >= REINFORCE_N or bw >= REINFORCE_WORTH then
        for _, rec in ipairs(batch) do a.roles[rec.id] = "wave"; ids[#ids + 1] = rec.id; w.sent = w.sent + value(rec.base) end
      end
      if #ids > 0 then
        send(ctx, ids, "attackmove", w.target, slowest(ctx, ids))
        ctx.log(string.format("reinforcing its wave: %d more", #ids))
      end
    end
    local back_home = w.back
    if back_home then
      local r = point(ctx, a.personality.rally)
      local all_in = true
      for _, rec in ipairs(by.wave) do
        -- (In at the rally, or mending: a mender's side 15 tiles off its middle.)
        local p = rec.e.position
        local near = (p.x - r.x) ^ 2 + (p.y - r.y) ^ 2 <= 400
        if not near then
          for _, b in ipairs(own.buildings(ctx.force)) do
            local spec = shared.BUILD[b.name]
            if spec and (spec.opens == "vehicles" or spec.opens == "infantry") and b.e.valid and
              (b.e.position.x - p.x) ^ 2 + (b.e.position.y - p.y) ^ 2 <= 225 then near = true end
          end
        end
        if not near then all_in = false end
      end
      -- (Or 2 minutes after it turned: a unit that cannot reach the rally kept the wave out for good.)
      w.back_at = w.back_at or tick
      if all_in or tick - w.back_at > 2 * 3600 then
        for _, rec in ipairs(by.wave) do a.roles[rec.id] = "pool" end; a.wave = nil; ctx.log("wave back in the pool")
      end
    elseif tick - w.at > shared.AI.wave_every.min * 3600 then
      -- (A wave is done after a wave's interval out: its survivors rejoin the pool. Left out at the enemy's start, one
      -- wave kept every later one home, scenario ai.)
      for _, rec in ipairs(by.wave) do a.roles[rec.id] = "pool" end
      a.wave = nil
      ctx.log("wave done: " .. #by.wave .. " back to the pool")
    end
    return
  end
  -- The pool at its rally.
  local rally = point(ctx, a.personality.rally)
  local idle = {}
  for _, rec in ipairs(by.pool) do
    local p = rec.e.position
    if (p.x - rally.x) ^ 2 + (p.y - rally.y) ^ 2 > 100 and not (rec.spec and rec.spec.kind == "move" and rec.spec.pos and
        (rec.spec.pos.x - rally.x) ^ 2 + (rec.spec.pos.y - rally.y) ^ 2 < 100) then
      idle[#idle + 1] = rec.id
    end
  end
  if #idle > 0 then send(ctx, idle, "move", rally) end
  local since = a.last_wave or a.started
  local minutes = (tick - since) / 3600
  local first = not a.last_wave
  local fa = ctx.plan.first_attack or shared.AI.first_attack
  local earliest = first and fa.min or shared.AI.wave_every.min
  local latest = first and fa.max or shared.AI.wave_every.max
  if minutes < earliest then return end
  local worth = sum(by.pool)
  local income = own.earned(ctx.force) - a.earned_at_wave
  -- The first wave goes as soon as it may with a squad: a base building takes most of a first income, so its share
  -- came only at the latest (5.0 min, scenario ai). Later waves wait for their share of what came in since.
  local due = (first and #by.pool >= a.personality.wave_min) or worth >= income * shared.AI.wave_share or minutes >= latest
  -- (A first wave at its window's close goes with FIRST_MIN: the rush's hunters, scouts and escorts kept its pool under
  -- six to 4.2 minutes on seed 101, past its 3.5.)
  local need = (first and minutes >= latest) and math.min(FIRST_MIN, a.personality.wave_min) or a.personality.wave_min
  -- (Its later waves larger with the game: 4 and 5 at a time were fodder against a held point, valley 33; one more a
  -- 4 minutes from its start, 12 at most.)
  if not first then
    local game_min = (tick - a.started) / 3600
    need = math.max(need, math.min(shared.AI.wave_grow.most, a.personality.wave_min + math.floor(game_min / shared.AI.wave_grow.every)))
  end
  -- (And short of that, its hunters and then a claim jumper's escort come back to the pool for it, never its home
  -- guard: raided by the Engineer's AI, escorts 2 and guards 2 held all but three of its eight to 5.26 minutes, the
  -- mirror match's seed 31337.)
  if due and first and minutes >= latest and #by.pool < need then
    for _, list in ipairs({by.hunter, by.escort}) do
      for _, rec in ipairs(list) do
        if #by.pool >= need then break end
        a.roles[rec.id] = "pool"; by.pool[#by.pool + 1] = rec
      end
    end
  end
  if not due or #by.pool < need then return end
  -- The wave: its share of the income since the last (wave_share), strongest first, at least wave_min units, at most the
  -- cap; the rest stay home. (The whole pool went at first: 22 units at 3 minutes to a derrick by the player's base, and
  -- its base fell behind them, match.sh.)
  table.sort(by.pool, function(p, q) return value(p.base) > value(q.base) end)
  -- (Half size in the siege, between its pushes.)
  local share = income * shared.AI.wave_share * (a.siege and 0.5 or 1)
  if floating(ctx) then share = math.huge end
  local ids, sent = {}, 0
  for i = 1, math.min(#by.pool, shared.AI.wave_cap) do
    if #ids >= need and sent >= share then break end
    ids[#ids + 1] = by.pool[i].id; sent = sent + value(by.pool[i].base)
  end
  local t = target(ctx, sent, ids)
  -- Held (the author, from play: one derrick fortified, and it massed at home for ten minutes and sent nothing): first
  -- the whole pool, to the cap; held twice running, at what the pool is worth past 0.6 of the defence (the push's own
  -- rule), the weakest it believes in.
  if not t then
    local all, worth_all = {}, 0
    for i = 1, math.min(#by.pool, shared.AI.wave_cap) do all[#all + 1] = by.pool[i].id; worth_all = worth_all + value(by.pool[i].base) end
    t = target(ctx, worth_all, all)
    if not t and (a.wave_holds or 0) >= 2 then t = target(ctx, worth_all / 0.6, all) end
    if t then ids, sent = all, worth_all end
  end
  if not t then
    if not a.wave_held or tick - a.wave_held >= 30 * 60 then
      a.wave_held, a.wave_holds = tick, (a.wave_holds or 0) + 1
      ctx.log(string.format("wave of %d held (%d running): nothing it believes weaker than %d", #ids, a.wave_holds, math.floor(sent)))
    end
    return
  end
  a.wave_held, a.wave_holds = nil, 0
  for _, id in ipairs(ids) do a.roles[id] = "wave" end
  -- (Mustered first, MUSTER tiles out from home toward its target, then sent as one at its slowest's pace.)
  local hx, hy = a.home.x, a.home.y
  local dx, dy = t.x - hx, t.y - hy
  local len = math.max(1, math.sqrt(dx * dx + dy * dy))
  local m = {x = hx + dx / len * math.min(MUSTER, len / 2), y = hy + dy / len * math.min(MUSTER, len / 2)}
  send(ctx, ids, "attackmove", m)
  a.wave = {sent = sent, at = tick, target = t, state = "muster", muster = m}
  a.last_wave, a.earned_at_wave = tick, own.earned(ctx.force)
  a.stats.waves = a.stats.waves + 1
  if a.grudge then a.grudge.waves = a.grudge.waves - 1; if a.grudge.waves <= 0 then a.grudge = nil end end
  a.wave_log = a.wave_log or {}
  a.wave_log[#a.wave_log + 1] = {tick = tick, units = #ids, sent = sent, income = income, what = t.what, plan = a.plan}
  ctx.log(string.format("wave of %d (worth %d, income since %d) at a %s at %d,%d believed defended by %d", #ids, math.floor(sent),
    math.floor(income), tostring(t.what):gsub("^ert%-", ""), math.floor(t.x), math.floor(t.y), math.floor(t.defence)))
end

-- Defence: enemies it believes in near its headquarters (seen lately, within DEFEND tiles) bring out its guard and its
-- pool at them, and call a wave home when they outweigh what is at home. (Without it the scripted Engineer's 16 walked a
-- lane and razed the claim office while the pool stood at its rally: the AI lost five seeds of five, match.sh.)
local DEFEND = 45
-- (What answers a threat: DEFEND_BY times its worth and DEFEND_LEAST more, nearest first.)
local DEFEND_BY, DEFEND_LEAST = 1.5, 300
local APPROACH, APPROACH_WORTH = 100, 3000
local DERRICK_GUARD = 22
local FRESH = 20 * 60   -- ticks: a sighting older than this is no threat to answer
-- What it defends: its headquarters, and what it lives on, its trucks (a C&C AI turns out for its harvesters: the
-- scripted Engineer's buggies killed both trucks in every seed and it had no income again, match.sh).
local TRUCK_GUARD = 30
local CATCH, CATCH_R, FLEE_FOR = 0.7, 20, 20
local function defend(ctx, by, tick)
  local a, b = ctx.a, belief.of(ctx.force)
  local h = a.home
  local guarded = {{x = h.x, y = h.y, r = DEFEND}}
  -- (Its derricks too, DERRICK_GUARD tiles round each: with its army out on a wave, Grubstake took two of the
  -- Engineer's at 6:16 and 7:26 and walled them with cannons, and its map was lost, valley 33 dissected.)
  for _, d in ipairs(own.derrick_spots(ctx.force)) do if d.mine then guarded[#guarded + 1] = {x = d.x, y = d.y, r = DERRICK_GUARD, site = true} end end
  for _, rec in ipairs(own.units(ctx.force)) do
    if shared.HARVESTERS[rec.base] then guarded[#guarded + 1] = {x = rec.e.position.x, y = rec.e.position.y, r = TRUCK_GUARD, truck = rec} end
  end
  -- (Its trucks home from a raid, C&C's harvesters: with only what can catch a raider sent, the scripted Engineer's
  -- buggies took 22 to 62 of its trucks a game, match.sh; back to work FLEE_FOR s after the raid is gone.)
  a.fleeing = a.fleeing or {}
  -- (Only a truck shot at since the last look runs: one running whenever a raider came within TRUCK_GUARD sat out
  -- Rush's first minutes and its first attack came at 3.9 and 5.1 min, seeds 101 and 777, window 2 to 3.5.)
  local was, hurt = a.truck_hp or {}, {}
  a.truck_hp = {}
  for i = 2, #guarded do
    -- (Its trucks alone: its derricks are guarded places too since 2026-11-30.)
    local rec = guarded[i].truck
    if rec then
      local hp = rec.e.health
      if was[rec.id] and hp < was[rec.id] then hurt[rec.id] = true end
      a.truck_hp[rec.id] = hp
    end
  end
  -- Each threat by the place it threatens, and the greatest answered alone. (Every threat in one weighted middle until
  -- 2026-11-30: a raider by a far derrick and a push at its base sent its defenders between them.) An army on the
  -- march, APPROACH_WORTH or more within APPROACH tiles, is a threat to its home before it arrives: at DEFEND alone,
  -- the Engineer's push of 40 (11,700) was answered only inside Grubstake's base, its wave out and its guards spread,
  -- and 50 of its units fought it in three pieces, valley 33.
  local near_home, near_list = 0, {}
  for _, u in pairs(b.units) do
    if tick - u.seen <= FRESH and (u.x - h.x) ^ 2 + (u.y - h.y) ^ 2 <= APPROACH * APPROACH then
      near_home = near_home + value(u.kind); near_list[#near_list + 1] = u
    end
  end
  local place = {}
  local function add(i, u)
    local v = value(u.kind)
    local p = place[i] or {cx = 0, cy = 0, worth = 0, fastest = 0}
    place[i] = p
    p.cx, p.cy, p.worth = p.cx + u.x * v, p.cy + u.y * v, p.worth + v
    local st = shared.STATS[u.kind]
    if st and st.speed then p.fastest = math.max(p.fastest, st.speed) end
  end
  local counted = {}
  if near_home >= APPROACH_WORTH then
    for _, u in ipairs(near_list) do add(1, u); counted[u] = true end
  end
  for _, u in pairs(b.units) do
    if tick - u.seen <= FRESH then
      for i, g in ipairs(guarded) do
        if (u.x - g.x) ^ 2 + (u.y - g.y) ^ 2 <= g.r * g.r then
          if not counted[u] then add(i, u) end
          if g.truck and not a.fleeing[g.truck.id] and hurt[g.truck.id] then
            a.fleeing[g.truck.id] = tick
            -- (stay: it waits there for its AI's word, not back to work by itself after shared.HARVEST.resume s.)
            own.order(ctx.force, g.truck.id, {kind = "move", pos = {x = h.x, y = h.y}, radius = 8, stay = true})
            ctx.log("truck home from a raid")
          elseif g.truck and a.fleeing[g.truck.id] then
            a.fleeing[g.truck.id] = tick
          end
          break
        end
      end
    end
  end
  local best
  for i, p in pairs(place) do if not best or p.worth > place[best].worth then best = i end end
  local cx, cy, worth, at_home, fastest = 0, 0, 0, false, 0
  if best then
    local p = place[best]
    cx, cy, worth, fastest = p.cx, p.cy, p.worth, p.fastest
    at_home = best == 1 or guarded[best].site == true
  end
  -- (Trucks no raid has touched for FLEE_FOR: back to work.)
  for id, t in pairs(a.fleeing) do
    if tick - t > FLEE_FOR * 60 then
      a.fleeing[id] = nil
      own.order(ctx.force, id, {kind = "harvest"})
    end
  end
  if worth == 0 then
    if a.defending then a.defending = nil; ctx.log("threat at home gone") end
    return false
  end
  local at = {x = cx / worth, y = cy / worth}
  local ids, home_worth = {}, 0
  -- (Sent again only when the threat moved 8 tiles or the unit is not on an attack-move: sent each second, a new order
  -- broke off a fight in progress. The morning consult.)
  local d = a.defending
  local moved = not d or (d.x - at.x) ^ 2 + (d.y - at.y) ^ 2 > 64
  -- (A raid at a truck alone, not at home: only what can catch it goes, at least CATCH of its fastest's speed, or
  -- what is within CATCH_R of it already. Its home guard of sappers and shotgun hands went out at one gun buggy by
  -- its trucks and all five died in 16 s: Rush had nothing left to rush with, the diary of match.sh's seed 777.)
  local function can_go(rec)
    if at_home then return true end
    local st = shared.STATS[rec.base]
    if st and st.speed and st.speed >= fastest * CATCH then return true end
    local p = rec.e.position
    return (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2 <= CATCH_R * CATCH_R
  end
  -- (Enough, not all: the nearest of its guard and pool that can go, until they outweigh the threat by DEFEND_BY and
  -- DEFEND_LEAST more; the rest stay free for its waves. The whole pool went out at each lone raider worth 250 and the
  -- Engineer's Rush sent no wave in 16 minutes, valley 12345; the consult had said so.)
  local cands = {}
  for _, list in ipairs({by.guard, by.pool}) do
    for _, rec in ipairs(list) do
      home_worth = home_worth + value(rec.base)
      if can_go(rec) then cands[#cands + 1] = rec end
    end
  end
  local function d2(rec) local p = rec.e.position; return (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2 end
  table.sort(cands, function(x, y) return d2(x) < d2(y) end)
  local sent, chosen = 0, {}
  for _, rec in ipairs(cands) do
    if sent >= worth * DEFEND_BY + DEFEND_LEAST then break end
    sent = sent + value(rec.base)
    chosen[rec.id] = true
    if moved or not (rec.spec and rec.spec.kind == "attackmove") then ids[#ids + 1] = rec.id end
  end
  -- (Those sent are not the waves' this second.)
  for _, list in ipairs({by.guard, by.pool}) do
    for i = #list, 1, -1 do if chosen[list[i].id] then table.remove(list, i) end end
  end
  if #ids > 0 then send(ctx, ids, "attackmove", moved and at or {x = d.x, y = d.y}) end
  if not a.defending then
    ctx.log(string.format("defending home: %d against a threat worth %d at %d,%d", #ids, math.floor(worth), math.floor(at.x), math.floor(at.y)))
  end
  if moved then a.defending = {x = at.x, y = at.y, worth = worth} else a.defending.worth = worth end
  local w = a.wave
  if w and not w.back and worth > home_worth then
    w.back = true
    local back = {}
    for _, rec in ipairs(by.wave) do back[#back + 1] = rec.id end
    send(ctx, back, "attackmove", at)
    ctx.log(string.format("wave called home: the threat (%d) outweighs the home (%d)", math.floor(worth), math.floor(home_worth)))
  end
  return true
end

-- The final push (DESIGN.md, Pacing: "a final push against a base that fights back"): once its army reaches
-- push_share of the cap or it has sent push_after waves, all of it but the home guard and the scout goes at the
-- enemy's headquarters it believes in (its start if none seen), if what it sends is worth more than the defence it
-- believes stands there (no suicide); over when the headquarters falls or a quarter of what it sent is left.
-- The siege (docs/reviews/2026-11-28-prototype-consult.md, item 4): from its fourth wave, at 80% of the cap or from
-- minute SIEGE, a push every PUSH_EVERY minutes while it lives; between pushes its waves go at half size.
-- A push: all but the guard and the scout, at the headquarters it believes in (its start if none seen). It goes when
-- worth more than the defence it believes there, or after two holds running at 60% of it; held, it wants what cracks
-- that defence (economy.lua buys it first: dozers for turrets, sappers for generators, slug buggies for tanks). It
-- gathers GATHER seconds at the lane's derrick it believes weaker (misjudged now and then, its personality's), in sight
-- of the lane: the telegraph (EVA tells the player who sees it, eva.lua), then goes. Over when a quarter is left.
local SIEGE, PUSH_EVERY, GATHER, SIEGE_FROM = 14, 5, 20, 10
local function headquarters(ctx)
  local a, b = ctx.a, belief.of(ctx.force)
  for _, s in pairs(b.structures) do if s.force == a.enemy and shared.HEADQUARTERS[s.kind] then return {x = s.x, y = s.y}, s end end
  return {x = a.enemy_home.x, y = a.enemy_home.y}
end
local function wants(ctx, t)
  local a, b = ctx.a, belief.of(ctx.force)
  local turrets, generators, tanks = 0, 0, 0
  -- (Whichever side it faces: a turret is an armed defence, power a building that supplies it.)
  for _, s in pairs(b.structures) do
    if s.force == a.enemy and (s.x - t.x) ^ 2 + (s.y - t.y) ^ 2 <= 40 * 40 then
      local spec = shared.BUILD[s.kind]
      local st = shared.STATS[s.kind]
      if spec and spec.tab == "defenses" and st and st.warhead then turrets = turrets + 1 end
      if spec and spec.supply then generators = generators + 1 end
    end
  end
  for _, u in pairs(b.units) do if shared.CLASS[u.kind] == "armour" then tanks = tanks + belief.weight(u) end end
  -- (Only what it can buy now: Grubstake's held push asked nine times for a dozer its opening's tree never opened, valley
  -- 33. Against turrets, its dozer, else its siege unit, else whatever it can buy that breaks buildings best.)
  local c, F = ctx.f.cracks, ctx.f
  local function can(name) return name and production.available(ctx.force, name) and name or nil end
  local function breaker()
    local best, bw
    for name, spec in pairs(shared.BUILD) do
      local st = shared.STATS[name]
      local wh = st and st.warhead and shared.WARHEAD[st.warhead]
      if wh and (spec.faction or "engineer") == ctx.a.faction and (spec.tab == "infantry" or spec.tab == "vehicles")
          and production.available(ctx.force, name) and (not bw or wh.structure > bw) then best, bw = name, wh.structure end
    end
    return best
  end
  if turrets >= 2 then local w = can(c.turrets) or can(F.siege) or breaker(); if w then return w end end
  if tanks >= 2 then local w = can(c.tanks); if w then return w end end
  if generators >= 1 then local w = can(c.power) or breaker(); if w then return w end end
end
local PUSH_MAX = 4   -- minutes: a push out longer is over, whatever is left of it
local PUSH_MARGIN, DOMINATE = 1.6, 2
local function push(ctx, by, tick)
  local a = ctx.a
  local p = a.push
  if p then
    local ids, worth = {}, 0
    for _, rec in ipairs(by.wave) do ids[#ids + 1] = rec.id; worth = worth + value(rec.base) end
    if p.state == "gather" then
      if tick - p.at >= GATHER * 60 then
        p.state, p.went = "go", tick
        -- (Its dozers first: they take a turret's fire at 15%. The Engineer's tanks.)
        local lead = ctx.f.lead
        table.sort(ids, function(x, y)
          local rx, ry = own.unit(ctx.force, x), own.unit(ctx.force, y)
          return (rx and rx.base == lead and 1 or 0) > (ry and ry.base == lead and 1 or 0)
        end)
        send(ctx, ids, "attackmove", p.target, slowest(ctx, ids))
        ctx.log(string.format("the push goes: %d at its headquarters %d,%d", #ids, math.floor(p.target.x), math.floor(p.target.y)))
        ctx.bark("radio-push")
      end
      return true
    end
    -- (Or stalled: 4 minutes after it set off and nothing of it lost in the last 2 (8 of its units, alive and stuck short
    -- of the base, kept a push out for good, and no wave left again: at the cap with 38,000 banked it stood till the
    -- 30th minute, match.sh on a generated map; on 4 minutes alone it ended pushes still fighting at the base, and on
    -- Trucks the AI fell from 57% to 16%).)
    if not p.seen_worth or worth < p.seen_worth then p.seen_worth, p.seen_at = worth, tick end
    local stalled = p.went and tick - p.went > PUSH_MAX * 3600 and tick - (p.seen_at or tick) > 2 * 3600
    if worth <= p.sent * a.personality.push_end or stalled then
      for _, rec in ipairs(by.wave) do a.roles[rec.id] = "pool" end
      a.push = nil
      ctx.log(string.format("push over: %d of %d left", math.floor(worth), math.floor(p.sent)))
      scar(ctx, p.target, p.sent - worth)
      return false
    end
    local t = headquarters(ctx)
    local idle = {}
    -- (Not one breach or treads holds on a defence or a clump: sent again, it lost them each second.)
    local kept = a.treads and a.treads.kept or {}
    for _, rec in ipairs(by.wave) do
      if (rec.spec == nil or rec.spec.kind ~= "attackmove") and not (a.breach and a.breach[rec.id]) and not kept[rec.id] then idle[#idle + 1] = rec.id end
    end
    if #idle > 0 then send(ctx, idle, "attackmove", t) end
    -- (Arrived and out of reach, onto the nearest structure it believes in: 17 sappers whose attack-move ended 16 to
    -- 20 tiles from the headquarters stood in the player's base for 4 minutes, their guns a few tiles long, and the
    -- order, still an attack-move, never sent again. Every 10 s a unit at most.)
    local b = belief.of(ctx.force)
    p.nudged = p.nudged or {}
    for _, rec in ipairs(by.wave) do
      local q = rec.e.position
      if (q.x - t.x) ^ 2 + (q.y - t.y) ^ 2 < 1600 and tick - (p.nudged[rec.id] or -600) >= 600 then
        local far, fd = nil, math.huge
        for _, s in pairs(b.structures) do
          if s.force == a.enemy then
            local d = (s.x - q.x) ^ 2 + (s.y - q.y) ^ 2
            if d < fd then far, fd = s, d end
          end
        end
        if far and fd > 64 then
          p.nudged[rec.id] = tick
          own.order(ctx.force, rec.id, {kind = "attackmove", pos = {x = far.x, y = far.y}, radius = 1.5})
        end
      end
    end
    return true
  end
  -- (Its army's supply against the cap's: the cap is supply since 2026-11-30.)
  local army = 0
  for _, list in ipairs({by.pool, by.guard, by.wave, by.hunter, by.scout}) do for _, rec in ipairs(list) do army = army + shared.supply_of(rec.base) end end
  local minute = (tick - a.started) / 3600
  -- (Not before minute SIEGE_FROM whatever its army: on the cap alone it pushed at 7 to 10 minutes and every match was
  -- over by 12, the slice wanting 15 to 25.)
  if minute < SIEGE_FROM then return false end
  if not (army >= rules.cap() * a.personality.push_share or a.stats.waves >= a.personality.push_after or minute >= SIEGE) then return false end
  a.siege = true
  local float = floating(ctx)
  local every = float and shared.AI.float.every or PUSH_EVERY
  if a.last_push and tick - a.last_push < every * 3600 then return false end
  -- (Floating, a wave out or mending joins the push: its waves of three minutes and two more mending held each push
  -- back, 24 of its men in it at the cap, seed 4242.)
  if a.wave and float then
    for _, rec in ipairs(by.wave) do a.roles[rec.id] = "pool"; by.pool[#by.pool + 1] = rec end
    by.wave = {}
    a.wave = nil
    ctx.log("floating: its wave joins a push")
  end
  if a.wave then return false end
  local t = headquarters(ctx)
  local ids, sent = {}, 0
  for _, list in ipairs({by.pool, by.hunter}) do
    for _, rec in ipairs(list) do ids[#ids + 1] = rec.id; sent = sent + value(rec.base) end
  end
  -- (Far the stronger, its guard too but a quarter of it: its army DOMINATE times the enemy's it believes in. The
  -- Engineer at 12,500 to Grubstake's 750 pushed with 12 of its men, the rest at home, and the game ran out, valley
  -- 66's batch, 2026-12-01.)
  local theirs, mine = 0, 0
  local bel = belief.of(ctx.force)
  for _, u in pairs(bel and bel.units or {}) do theirs = theirs + belief.value_of(u.kind) * belief.weight(u) end
  for _, list in ipairs({by.pool, by.hunter, by.guard}) do for _, rec in ipairs(list) do mine = mine + value(rec.base) end end
  if mine >= DOMINATE * math.max(theirs, 1000) then
    local keep = math.floor(#by.guard / 4)
    for i = keep + 1, #by.guard do local rec = by.guard[i]; ids[#ids + 1] = rec.id; sent = sent + value(rec.base) end
  end
  -- (Past PUSH_MARGIN times the defence it believes in: a base is stronger than it is seen, and pushes of 4,600 into
  -- one believed 2,964 came home with 900, valley 66; held, its pool grows for the next.)
  local def = belief.strength(ctx.force, t.x, t.y, 30)
  local enough = sent > PUSH_MARGIN * def or ((a.push_holds or 0) >= 3 and sent >= def) or float
  if #ids < a.personality.wave_min or not enough then
    if not a.push_held or tick - a.push_held >= 60 * 60 then
      a.push_held = tick
      a.push_holds = (a.push_holds or 0) + 1
      a.push_wants = wants(ctx, t)
      ctx.log(string.format("push held (%d running): %d worth %d against a defence believed %d; wants %s", a.push_holds, #ids,
        math.floor(sent), math.floor(def), tostring(a.push_wants):gsub("^ert%-", "")))
    end
    return false
  end
  -- Its lane: the lane's derrick it believes weaker (the mission's lanes, the map's word), misjudged now and then.
  local lanes = own.lanes(ctx.force)
  local lane
  if #lanes > 0 then
    table.sort(lanes, function(x, y) return belief.strength(ctx.force, x.x, x.y, 40) < belief.strength(ctx.force, y.x, y.y, 40) end)
    lane = lanes[1]
    if #lanes > 1 and rng.float("ai-lane-" .. ctx.force) < (a.personality.misjudge or 0) then lane = lanes[2] end
  end
  for _, id in ipairs(ids) do a.roles[id] = "wave" end
  a.push = {sent = sent, at = tick, target = t, state = lane and "gather" or "go", lane = lane}
  a.last_push, a.push_holds, a.push_wants = tick, 0, nil
  a.stats.pushes = (a.stats.pushes or 0) + 1
  a.wave_log = a.wave_log or {}
  a.wave_log[#a.wave_log + 1] = {tick = tick, units = #ids, sent = sent, income = 0, what = "the push", push = true}
  if lane then send(ctx, ids, "move", lane) else send(ctx, ids, "attackmove", t) end
  ctx.log(string.format("push: %d worth %d, believed defence %d; gathering at %s", #ids, math.floor(sent), math.floor(def),
    lane and (math.floor(lane.x) .. "," .. math.floor(lane.y)) or "none"))
  return true
end

-- Expansion by capture: with fewer than two derricks, a claim jumper (economy.lua buys one) to the nearest derrick it
-- believes unheld or held with under EXPAND_DEF of defence, three of its pool as its escort; one jumper at a time.
local EXPAND_DEF, EARLY = 300, 6
local TRIP_STALL = 30   -- seconds a capture trip may make no way before it is given up
local function expand(ctx, by, tick)
  local a = ctx.a
  -- (Two at once in its first EARLY minutes, one after: one at a time, each used up by its capture since 2026-11-30, the
  -- race for the map went to whichever side trained faster, Grubstake 9.3 sites by minute 10 to the Engineer's 5.)
  local jumpers, busy = {}, {}
  for _, rec in ipairs(own.units(ctx.force)) do
    -- (Not one given up on while it stands where it stuck, and counted it kept every other capture home; walked 8 tiles
    -- off, home, it serves again: three stood idle at the rally on valley 99.)
    local gu = rec.given_up
    if gu and rec.e.valid and (rec.e.position.x - gu.x) ^ 2 + (rec.e.position.y - gu.y) ^ 2 > 64 then rec.given_up = nil end
    if rec.base == ctx.f.capturer and rec.e.valid and not rec.given_up then
      jumpers[#jumpers + 1] = rec
      if rec.spec and rec.spec.kind == "capture" and rec.spec.target then busy[rec.spec.target] = true end
    end
  end
  -- (A capturer gone with its site not taken scars that site, as a lost wave does: the Engineer sent three engineers
  -- in turn to one middle derrick a scrap cannon guarded, valley 99 watched.)
  a.trips = a.trips or {}
  local alive = {}
  for _, rec in ipairs(jumpers) do alive[rec.id] = true end
  -- (A trip that makes no way, its capturer not 2 tiles on in TRIP_STALL s and not at its site, given up: its site
  -- scarred, the capturer sent home. The Engineer's engineer of 31337 stood 13 tiles from its derrick among cliffs
  -- from 0:10 to its death at 11:45, the engine's walk stale and no failure heard, and it took no derrick all game.)
  for _, rec in ipairs(jumpers) do
    local trip = a.trips[rec.id]
    if trip then
      local p = rec.e.position
      local m = trip.moved
      if not m or (p.x - m.x) ^ 2 + (p.y - m.y) ^ 2 > 4 then
        trip.moved = {x = p.x, y = p.y, tick = tick}
      elseif tick - m.tick > TRIP_STALL * 60 and not rec.capture then
        scar(ctx, trip, shared.PRICE[shared.BUILD[ctx.f.capturer].price].cost * 2)
        ctx.log(string.format("capture trip given up at %d,%d: no way to the derrick at %d,%d", math.floor(p.x), math.floor(p.y), math.floor(trip.x), math.floor(trip.y)))
        rec.given_up = {x = p.x, y = p.y}
        own.order(ctx.force, rec.id, {kind = "move", pos = point(ctx, a.personality.rally), radius = 3})
        a.trips[rec.id] = nil
      end
    end
  end
  for id, trip in pairs(a.trips) do
    if not alive[id] then
      local mine = false
      for _, d in ipairs(own.derrick_spots(ctx.force)) do if d.n == trip.n and d.mine then mine = true end end
      if not mine then scar(ctx, trip, shared.PRICE[shared.BUILD[ctx.f.capturer].price].cost * 2) end
      a.trips[id] = nil
    end
  end
  local most = ((tick - a.started) / 3600 < EARLY) and 2 or 1
  a.jumper_wanted = #jumpers < most
  if #jumpers == 0 then
    for _, rec in ipairs(by.escort or {}) do a.roles[rec.id] = "pool" end
    return
  end
  -- (Its own orders' targets as derrick numbers: the id is its order's, its own knowledge.)
  for _, d in ipairs(own.derrick_spots(ctx.force)) do if d.id and busy[d.id] then busy[d.n] = true end end
  local b = belief.of(ctx.force)
  local sent_escort = false
  for _, jumper in ipairs(jumpers) do
    if not (jumper.spec and jumper.spec.kind == "capture") then
      local best, bd
      for _, d in ipairs(own.derrick_spots(ctx.force)) do
        local seen = b.derricks[d.n]
        -- (By its belief alone: `d.id` said whether a derrick out of its sight still stood, a read the oracle rule forbids;
        -- the morning consult found it. A jumper sent to one destroyed unseen finds out there.)
        -- (Its targets kept by the derrick's number, not its id: a fallen derrick has none, keyed a nil and ten mirror
        -- games stopped; and whether it has one is no read for the AI, the oracle rule's.)
        -- (On its own side of the map, or by its own army: its engineers walked one by one to sites deep in the enemy's
        -- half and six died to buggies between 4:13 and 8:02, valley 33 dissected.)
        local mine_d = (d.x - a.home.x) ^ 2 + (d.y - a.home.y) ^ 2
        local their_d = (d.x - a.enemy_home.x) ^ 2 + (d.y - a.enemy_home.y) ^ 2
        local covered = false
        for _, list in ipairs({by.wave, by.pool}) do
          for _, rec in ipairs(list) do
            local q = rec.e.position
            if (q.x - d.x) ^ 2 + (q.y - d.y) ^ 2 <= 900 then covered = true; break end
          end
          if covered then break end
        end
        if (mine_d <= their_d * 1.1 or covered) and not d.mine and not busy[d.n] and not (seen and seen.dead) and belief.strength(ctx.force, d.x, d.y, 20) + scarred(ctx, d.x, d.y) < EXPAND_DEF then
          -- (Weighed by what it is worth to hold: the oil works three derricks' pay, so worth going three times as far.)
          local worth = (shared.CAPTURABLE[d.kind or "derrick"] or {}).ai_worth or 1
          local dist = ((d.x - jumper.e.position.x) ^ 2 + (d.y - jumper.e.position.y) ^ 2) / (worth * worth)
          if not bd or dist < bd then best, bd = d, dist end
        end
      end
      if best then
        busy[best.n] = true
        own.order(ctx.force, jumper.id, {kind = "capture", target = best.id})
        a.trips[jumper.id] = {x = best.x, y = best.y, n = best.n}
        local escort = {}
        if not sent_escort then
          sent_escort = true
          for _, rec in ipairs(by.escort or {}) do escort[#escort + 1] = rec.id end
          for _, rec in ipairs(by.pool) do
            -- (Its plan's escort, three unless it says: Rush's one, its three a jumper had spread its army over nine trips
            -- in five minutes and no wave formed, the diary of match.sh's seed 101.)
            if #escort >= (ctx.plan.escort or 3) then break end
            if a.roles[rec.id] == "pool" then a.roles[rec.id] = "escort"; escort[#escort + 1] = rec.id end
          end
          send(ctx, escort, "attackmove", {x = best.x + 3, y = best.y + 3})
        end
        ctx.log(string.format("a claim jumper for the derrick at %d,%d, %d escorting", math.floor(best.x), math.floor(best.y), #escort))
      end
    end
  end
end

local function guard(ctx, by)
  local a = ctx.a
  local army = #by.pool + #by.guard + #by.wave + #by.hunter
  -- (Half of it while floating: what falls at home comes back at once.)
  local want = math.floor(army * shared.AI.home_guard * (floating(ctx) and 0.5 or 1) + 0.5)
  -- (Its cheapest at home, its best in the field: the guard took the pool's newest, kept them for good, and the newest
  -- were its best, eight scorchers waiting in Grubstake's base while its waves went without them, the author watching
  -- 8080.)
  local function by_value(x, y) return value(x.base) > value(y.base) end
  table.sort(by.pool, by_value)          -- dearest first; the cheapest at the end
  while #by.guard < want and #by.pool > 0 do
    local rec = table.remove(by.pool)
    a.roles[rec.id] = "guard"
    by.guard[#by.guard + 1] = rec
    own.order(ctx.force, rec.id, {kind = "move", pos = point(ctx, 6, (#by.guard % 2 == 0 and 1 or -1) * (#by.guard * 1.5)), radius = 1})
  end
  table.sort(by.guard, function(x, y) return value(x.base) < value(y.base) end)   -- cheapest first; the dearest at the end
  -- (More than it wants, floating: its dearest back to the pool.)
  while #by.guard > want + 1 do
    local rec = table.remove(by.guard)
    a.roles[rec.id] = "pool"
    by.pool[#by.pool + 1] = rec
  end
  -- (One swap a call: its dearest guard for the pool's cheapest, when that is under two thirds of its worth.)
  -- (Not while it defends: the swap's order took a guard off the threat, scenario defend.)
  local g, q = by.guard[#by.guard], by.pool[#by.pool]
  if not a.defending and g and q and value(q.base) < value(g.base) * 2 / 3 then
    by.guard[#by.guard], by.pool[#by.pool] = q, g
    a.roles[q.id], a.roles[g.id] = "guard", "pool"
    own.order(ctx.force, q.id, {kind = "move", pos = point(ctx, 6, (#by.guard % 2 == 0 and 1 or -1) * (#by.guard * 1.5)), radius = 1})
  end
end

-- Its breach (the author, from play: a dozer that had nearly broken through two turrets drove at the derrick they
-- guarded and rammed it, the turrets firing on): each 5 s, a building-breaker of a wave or a push (a sapper's structure
-- charge, a dozer's ram) within BREACH of its target goes at the nearest defence it believes in there, within BREACH_R
-- of the target, its order kept and given back once none is left. A crusher treads holds on a clump is left to it.
local BREACH, BREACH_R = 25, 20
local function breaker(kind)
  local st = shared.STATS[kind]
  return st and (st.structures ~= nil or st.warhead == "ram")
end
local function breach(ctx, by, tick)
  if tick % 300 >= 60 then return end
  local a, b = ctx.a, belief.of(ctx.force)
  if not b then return end
  local t = (a.push and a.push.state ~= "gather" and a.push.target) or (a.wave and not a.wave.back and a.wave.target)
  if not t then return end
  a.breach = a.breach or {}
  local held = a.treads and a.treads.kept or {}
  local defs = {}
  for id, s in pairs(b.structures) do
    local spec = shared.BUILD[s.kind]
    if s.force == a.enemy and spec and spec.tab == "defenses" and (s.x - t.x) ^ 2 + (s.y - t.y) ^ 2 <= BREACH_R * BREACH_R then
      defs[#defs + 1] = {id = id, x = s.x, y = s.y}
    end
  end
  table.sort(defs, function(p, q) return p.id < q.id end)
  for _, rec in ipairs(by.wave) do
    if breaker(rec.base) and rec.e.valid and not held[rec.id] then
      local p = rec.e.position
      local best, bd
      if (p.x - t.x) ^ 2 + (p.y - t.y) ^ 2 <= BREACH * BREACH then
        for _, d in ipairs(defs) do
          local dd = (d.x - p.x) ^ 2 + (d.y - p.y) ^ 2
          if not bd or dd < bd then best, bd = d, dd end
        end
      end
      if best then
        if not (rec.spec and rec.spec.kind == "attack" and rec.spec.target == best.id) then
          if not a.breach[rec.id] then a.breach[rec.id] = rec.spec end
          own.order(ctx.force, rec.id, {kind = "attack", target = best.id})
          ctx.log("breach: " .. rec.base:gsub("^ert%-", "") .. " at a defence")
          a.stats.breach = (a.stats.breach or 0) + 1
        end
      elseif a.breach[rec.id] then
        own.order(ctx.force, rec.id, a.breach[rec.id])
        a.breach[rec.id] = nil
      end
    end
  end
end

-- Its treads (Phase A, A4; the mechanics consult's item 6). Each 2 s a crusher of a wave (or a push) takes on the
-- middle of the nearest infantry clump it believes in (CLUMP or more within CLUMP_R, seen in the last SEEN ticks, within
-- REACH of it), its wave's order kept aside and given back once no clump is left. And its infantry step aside from a
-- crusher of the enemy's seen under way within SCATTER_R, after its reaction delay, its order given back after
-- SCATTER_FOR ticks. What it believes alone: belief's units, never the enemy's entities.
-- (A squad's reflex, not its command's decision: a quarter of its reaction delay, from 10 tiles. At its whole delay,
-- 4 to 6 s, from 6, a tank at 6 tiles a second had passed before it stepped aside: scenario treads.)
local CLUMP, CLUMP_R, SEEN, REACH, SCATTER_R, SCATTER_FOR = 3, 4, 120, 25, 16, 180
local function infantry(kind) local st = shared.STATS[kind]; return st and st.armour == "infantry" end
local function treads(ctx, by, tick)
  local a, b = ctx.a, belief.of(ctx.force)
  if not b then return end
  a.treads = a.treads or {kept = {}, scatter = {}, prev = {}}
  local T = a.treads
  -- The infantry it believes in, and the enemy's crushers under way (seen moving since its last look).
  local inf, moving = {}, {}
  for id, u in pairs(b.units) do
    if tick - u.seen <= SEEN then
      if infantry(u.kind) then inf[#inf + 1] = {id = id, x = u.x, y = u.y} end
      if shared.CRUSH.crushers[u.kind] then
        local q = T.prev[id]
        if q and (q.x - u.x) ^ 2 + (q.y - u.y) ^ 2 > 0.25 then moving[#moving + 1] = {x = u.x, y = u.y, dx = u.x - q.x, dy = u.y - q.y} end
        T.prev[id] = {x = u.x, y = u.y}
      end
    end
  end
  table.sort(inf, function(p, q) return p.id < q.id end)
  -- (Not a wave turning back: its crushers sent at a clump and their attack given back after, it never came home,
  -- and no wave left again, match.sh.)
  local going_back = a.wave and a.wave.back
  if going_back then T.kept = {} end
  if tick % 120 < 60 and not going_back then
    for _, rec in ipairs(by.wave) do
      if shared.CRUSH.crushers[rec.base] and rec.e.valid then
        local p = rec.e.position
        local best, bn, bd
        for _, u in ipairs(inf) do
          local d = (u.x - p.x) ^ 2 + (u.y - p.y) ^ 2
          if d < REACH * REACH then
            local n = 0
            for _, v in ipairs(inf) do if (v.x - u.x) ^ 2 + (v.y - u.y) ^ 2 <= CLUMP_R * CLUMP_R then n = n + 1 end end
            if n >= CLUMP and (not bn or n > bn or (n == bn and d < bd)) then best, bn, bd = u, n, d end
          end
        end
        if best then
          if not (rec.spec and rec.spec.kind == "attack" and rec.spec.target == best.id) then
            if not T.kept[rec.id] then T.kept[rec.id] = rec.spec end
            own.order(ctx.force, rec.id, {kind = "attack", target = best.id})
            ctx.log("treads: " .. rec.base:gsub("^ert%-", "") .. " at a clump of " .. bn)
            a.stats.treads = (a.stats.treads or 0) + 1
          end
        elseif T.kept[rec.id] then
          own.order(ctx.force, rec.id, T.kept[rec.id])
          T.kept[rec.id] = nil
        end
      end
    end
  end
  -- Its infantry stepping aside: noticed, then after its reaction delay, away 6 tiles from the crusher.
  local delay = (a.personality.reaction or 5) * 10
  for _, rec in ipairs(own.units(ctx.force)) do
    if infantry(rec.base) and rec.e.valid then
      local p = rec.e.position
      local threat
      for _, c in ipairs(moving) do if (c.x - p.x) ^ 2 + (c.y - p.y) ^ 2 <= SCATTER_R * SCATTER_R then threat = c; break end end
      local sc = T.scatter[rec.id]
      if threat and not sc then
        T.scatter[rec.id] = {at = tick + delay, from = threat}
      elseif sc and sc.at and tick >= sc.at and not sc.gone then
        -- (Off its line, to the side the man stands on: straight away from it, he stayed on its path while it closed,
        -- and all six were crushed, scenario treads.)
        local f = sc.from
        local hl = math.max(0.1, math.sqrt((f.dx or 0) ^ 2 + (f.dy or 0) ^ 2))
        local hx, hy = (f.dx or 1) / hl, (f.dy or 0) / hl
        local side = (p.x - f.x) * -hy + (p.y - f.y) * hx >= 0 and 1 or -1
        sc.kept, sc.gone, sc.back = rec.spec, true, tick + SCATTER_FOR
        ctx.log("treads: " .. rec.base:gsub("^ert%-", "") .. " steps aside from a crusher")
        a.stats.asides = (a.stats.asides or 0) + 1
        own.order(ctx.force, rec.id, {kind = "move", pos = {x = p.x - hy * side * 6, y = p.y + hx * side * 6}, radius = 1})
      elseif sc and sc.gone and tick >= sc.back then
        if sc.kept then own.order(ctx.force, rec.id, sc.kept) end
        T.scatter[rec.id] = nil
      elseif sc and not threat and not sc.gone and tick >= sc.at then
        T.scatter[rec.id] = nil
      end
    end
  end
end

-- Its grudge (the mechanics consult's item 3): a derrick of its own lost (its own state: it knows what it held, as
-- C&C's AI knows a building lost; who took it, only by its belief) is its next waves' preferred target.
local function grudge(ctx)
  local a = ctx.a
  a.held = a.held or {}
  for _, d in ipairs(own.derrick_spots(ctx.force)) do
    if (d.kind or "derrick") == "derrick" then
      if a.held[d.n] and not d.mine then
        a.grudge = {n = d.n, waves = shared.AI.grudge.waves}
        ctx.log("grudge: the derrick at " .. math.floor(d.x) .. "," .. math.floor(d.y) .. " it lost")
        ctx.bark("radio-grudge")
      end
      a.held[d.n] = d.mine or nil
    end
  end
end

-- Under a ring (an enemy's orbital strike it sees): its units within the ring's reach and 3 more run 10 tiles out from
-- its middle, once its reaction delay since it first saw the ring is past (on hard 3 s, the ring's 6 s leave time; on
-- easy 8, too late).
local function under_rings(ctx, tick)
  local a = ctx.a
  local rings = belief.rings(ctx.force)
  if #rings == 0 then return end
  a.rings_seen = a.rings_seen or {}
  local R = shared.POWERS.strike.spread + 3
  for _, r in ipairs(rings) do
    a.rings_seen[r.n] = a.rings_seen[r.n] or tick
    if tick - a.rings_seen[r.n] >= (a.personality.reaction or 5) * 60 and not a.rings_seen["done" .. r.n] then
      a.rings_seen["done" .. r.n] = true
      local n = 0
      for _, rec in ipairs(own.units(ctx.force)) do
        local p = rec.e.valid and rec.e.position
        if p and (p.x - r.x) ^ 2 + (p.y - r.y) ^ 2 <= R * R then
          local dx, dy = p.x - r.x, p.y - r.y
          local dl = math.max(0.5, math.sqrt(dx * dx + dy * dy))
          own.order(ctx.force, rec.id, {kind = "move", pos = {x = r.x + dx / dl * (R + 4), y = r.y + dy / dl * (R + 4)}, radius = 2})
          n = n + 1
        end
      end
      if n > 0 then ctx.log("a ring over " .. n .. " of its units: they run") end
    end
  end
end

-- Its orbital strike (its uplink's; the fun consult's item 1): each second, charged, at the point where it believes
-- most of the enemy's worth stands within the strike's spread (its structures, and its units seen in the last 20 s),
-- less its own units' there; not under AI.uplink.worth. What it believes alone, never the enemy's entities. Its foreman
-- says so when the dish first stands and when it fires.
-- Where it believes the enemy thickest: the point of a believed enemy (a structure, or a unit seen in 20 s) whose
-- circle of `spread` holds the most enemy worth, less 300 for each of its own units in it; nil under `worth`.
local function hot_spot(ctx, tick, spread, worth, seen)
  local a, b = ctx.a, belief.of(ctx.force)
  if not b then return nil end
  local r2 = spread * spread
  local pts = {}
  local best, bv
  for _, s in pairs(b.structures) do if s.force == a.enemy then pts[#pts + 1] = {x = s.x, y = s.y, v = value(s.kind)} end end
  for _, u in pairs(b.units) do if tick - u.seen <= 1200 then pts[#pts + 1] = {x = u.x, y = u.y, v = value(u.kind)} end end
  local mine = {}
  for _, rec in ipairs(own.units(ctx.force)) do if rec.e.valid then mine[#mine + 1] = rec.e.position end end
  for _, c in ipairs(pts) do
    -- (seen: a favour that does harm is aimed only where its side sees now, favours.use's rule; the memory still counts.)
    if not seen or sight.visible(ctx.force, c.x, c.y) then
      local v = 0
      for _, q in ipairs(pts) do if (q.x - c.x) ^ 2 + (q.y - c.y) ^ 2 <= r2 then v = v + q.v end end
      for _, m in ipairs(mine) do if (m.x - c.x) ^ 2 + (m.y - c.y) ^ 2 <= r2 then v = v - 300 end end
      if v >= worth and (not bv or v > bv) then best, bv = c, v end
    end
  end
  return best, bv
end

local function orbital(ctx, tick)
  local a, b = ctx.a, belief.of(ctx.force)
  local w = powers.strike_wait(ctx.force)
  if w == nil or not b then return end
  if not a.uplink_said then a.uplink_said = true; ctx.bark("radio-uplink") end
  if w > 0 then return end
  local best, bv = hot_spot(ctx, tick, shared.POWERS.strike.spread, shared.AI.uplink.worth)
  if not best then return end
  if powers.strike(ctx.force, {x = best.x, y = best.y}) then
    a.stats.strikes = (a.stats.strikes or 0) + 1
    ctx.log(string.format("orbital strike at %d,%d, believed worth %d", math.floor(best.x), math.floor(best.y), math.floor(bv)))
    ctx.bark("radio-strike")
  end
end

-- Garrisons (garrison.lua; shared.AI.garrison): each 15 s, a free town building it has seen within `reach` of its
-- home or of a derrick it holds takes idle infantry of its pool, its seats at most. They keep the role "garrison" on the
-- way; inside, their records are gone.
local function garrisons(ctx, by, tick)
  if math.floor(tick / 60) % 15 ~= 7 then return end
  local G = shared.AI.garrison
  local a, b = ctx.a, belief.of(ctx.force)
  if not (b and b.towns) then return end
  local anchors = {a.home}
  for _, d in ipairs(own.derrick_spots(ctx.force)) do if d.mine then anchors[#anchors + 1] = d end end
  local best, bd
  for un, t in pairs(b.towns) do
    if not t.holder and t.seats > 0 and not (a.garrisoning and a.garrisoning[un]) then
      for _, p in ipairs(anchors) do
        local d = (t.x - p.x) ^ 2 + (t.y - p.y) ^ 2
        if d <= G.reach * G.reach and (not bd or d < bd) then best, bd = {un = un, t = t}, d end
      end
    end
  end
  if not best then return end
  -- (A share of its army at most, none before its first wave: the Engineer's Rush had 14 of its men in town buildings
  -- by 2:37 and sent no wave in 16 minutes, valley 12345. Those sitting there already count, by their roles.)
  if not a.last_wave then return end
  local army, sat = 0, 0
  for id, r in pairs(a.roles) do
    if r == "garrison" then sat = sat + 1 end
    if r ~= "scout" then army = army + 1 end
  end
  local room = math.floor(army * G.share) - sat
  if room <= 0 then return end
  local sent = 0
  for _, rec in ipairs(by.pool) do
    if sent >= math.min(best.t.seats, G.most, room) then break end
    local st = shared.STATS[rec.base]
    if st and st.armour == "infantry" and st.warhead and rec.mover ~= "car" then
      own.order(ctx.force, rec.id, {kind = "garrison", pos = {x = best.t.x, y = best.t.y}, radius = best.t.half + 1, unit = best.un})
      a.roles[rec.id] = "garrison"
      sent = sent + 1
    end
  end
  -- (Out of this tick's pool list: the rally further on walked it and called them home again.)
  if sent > 0 then
    local keep = {}
    for _, rec in ipairs(by.pool) do if a.roles[rec.id] == "pool" then keep[#keep + 1] = rec end end
    by.pool = keep
    a.garrisoning = a.garrisoning or {}
    a.garrisoning[best.un] = tick
    ctx.log(string.format("garrison of %d sent to the town building at %d,%d", sent, math.floor(best.t.x), math.floor(best.t.y)))
  end
end

-- Clearing (garrison.lua's clearers; shared.AI.garrison.clear): each 15 s, an enemy-held town building it believes in
-- within `reach` of its home or a derrick it holds draws up to `clearers` of its pool's clearers (sappers, flame troopers)
-- on an attack-move to it; their hit empties it.
local function clear_garrisons(ctx, by, tick)
  if math.floor(tick / 60) % 15 ~= 11 then return end
  local G = shared.AI.garrison
  local a, b = ctx.a, belief.of(ctx.force)
  -- (Clearers back to the pool after a minute: the role "clearer" keeps the rally from calling them home meanwhile.)
  a.clearing = a.clearing or {}
  for _, rec in ipairs(by.clearer) do
    if not a.clearing[rec.id] or tick - a.clearing[rec.id] > 3600 then a.roles[rec.id] = "pool"; a.clearing[rec.id] = nil end
  end
  if not (b and b.towns) then return end
  -- (Its wave's target and the derricks on its side of the map too: held town buildings by the middle derricks killed
  -- 10 and 5 of the Engineer's for none, and it never cleared one, held derricks alone its anchors; valley 33.)
  local anchors = {a.home}
  for _, d in ipairs(own.derrick_spots(ctx.force)) do
    local near_mine = (d.x - a.home.x) ^ 2 + (d.y - a.home.y) ^ 2 <= (d.x - a.enemy_home.x) ^ 2 + (d.y - a.enemy_home.y) ^ 2
    if d.mine or near_mine then anchors[#anchors + 1] = d end
  end
  if a.wave and a.wave.target then anchors[#anchors + 1] = a.wave.target end
  local best, bd
  for _, t in pairs(b.towns) do
    if t.holder and t.holder ~= ctx.force then
      for _, p in ipairs(anchors) do
        local d = (t.x - p.x) ^ 2 + (t.y - p.y) ^ 2
        if d <= G.reach * G.reach and (not bd or d < bd) then best, bd = t, d end
      end
    end
  end
  if not best then return end
  local sent = 0
  local cands = {}
  for _, rec in ipairs(by.pool) do cands[#cands + 1] = rec end
  for _, rec in ipairs(by.wave) do cands[#cands + 1] = rec end
  for _, rec in ipairs(cands) do
    if sent >= G.clearers then break end
    if shared.GARRISON.clear[rec.base] then
      -- (To a point outside it on the clearer's side, not its middle: a walk that ends inside a building the engine
      -- plans through it, and an armed man blocked by what he can destroy shoots it, so they fired on at it emptied;
      -- the author, spectating forest 4242, 2026-12-01; scenario aiclear sappers=3.)
      local p = rec.e.position
      local dx, dy = p.x - best.x, p.y - best.y
      local dl = math.max(0.1, math.sqrt(dx * dx + dy * dy))
      local off = (best.half or 3) + 3
      own.order(ctx.force, rec.id, {kind = "attackmove", pos = {x = best.x + dx / dl * off, y = best.y + dy / dl * off}, radius = 2})
      a.roles[rec.id] = "clearer"
      a.clearing[rec.id] = tick
      sent = sent + 1
    end
  end
  if sent > 0 then
    local keep = {}
    for _, rec in ipairs(by.pool) do if a.roles[rec.id] == "pool" then keep[#keep + 1] = rec end end
    by.pool = keep
    ctx.log(string.format("%d clearers sent at a held town building at %d,%d", sent, math.floor(best.x), math.floor(best.y)))
  end
end

-- Its favours (favours.lua; shared.AI.favours): each 10 s a point it has to spend, bought in its order (those not its
-- side's or above its rank passed over), the field repair where its own hurt are thickest, and its strikes ready at
-- the hot spot of their reach (the landings only where it sees, favours.use's rule).
local function use_favours(ctx, tick)
  -- (Each tenth second: the layer runs at phase 23 of a second, so a tick count's multiple of 600 never comes.)
  if math.floor(tick / 60) % 10 ~= 0 then return end
  local force = ctx.force
  local A = shared.AI.favours
  if favours.of(force).points > 0 then
    for _, k in ipairs(A.order) do if favours.buy(force, k) then ctx.log("favour " .. k); break end end
  end
  -- (Field repair where its own hurt are thickest: three or more under 60% within its radius.)
  if favours.wait(force, "repair") == 0 then
    local hurt = {}
    for _, rec in ipairs(own.units(force)) do
      if rec.e.valid and rec.e.health and rec.e.health < rec.e.max_health * 0.6 then hurt[#hurt + 1] = rec.e.position end
    end
    local R = shared.FAVOURS.repair.radius
    local best, bn
    for _, p in ipairs(hurt) do
      local n = 0
      for _, q in ipairs(hurt) do if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 <= R * R then n = n + 1 end end
      if n >= 3 and (not bn or n > bn) then best, bn = p, n end
    end
    if best and favours.use(force, "repair", {x = best.x, y = best.y}) then ctx.log(string.format("field repair on %d hurt at %d,%d", bn, math.floor(best.x), math.floor(best.y))) end
  end
  for _, k in ipairs(A.strike) do
    if favours.wait(force, k) == 0 then
      local P = shared.FAVOURS[k]
      local at = hot_spot(ctx, tick, math.max(4, P.spread or P.radius or 5), A.worth, shared.FAVOURS.seen[k])
      if at and favours.use(force, k, {x = at.x, y = at.y}) then ctx.log(string.format("%s at %d,%d", k, math.floor(at.x), math.floor(at.y))) end
    end
  end
  local a = ctx.a
  local home = a.home
  local function unit(dx, dy) local d = math.sqrt(dx * dx + dy * dy); if d < 1 then return 1, 0 end; return dx / d, dy / d end
  local function used(k, at) ctx.log(string.format("%s at %d,%d", k, math.floor(at.x), math.floor(at.y))) end
  -- (The runs, the gun run's and the napalm's: along its way from home to the hot spot, the spot at the strip's middle.)
  for _, k in ipairs({"gunrun", "napalm"}) do
    if favours.wait(force, k) == 0 and home then
      local G = shared.FAVOURS[k]
      local at = hot_spot(ctx, tick, G.length / 2, A.worth, true)
      if at then
        local ux, uy = unit(at.x - home.x, at.y - home.y)
        local start = {x = at.x - ux * G.length / 2, y = at.y - uy * G.length / 2}
        if favours.use(force, k, start, {x = start.x + ux, y = start.y + uy}) then used(k, at) end
      end
    end
  end
  -- (Mines across the way the enemy comes, while it has fewer than its most down.)
  if favours.wait(force, "mines") == 0 and home and a.enemy_home then
    if favours.mines_down(force) < A.mines_most then
      local ux, uy = unit(a.enemy_home.x - home.x, a.enemy_home.y - home.y)
      local mid = {x = home.x + ux * A.mines_out, y = home.y + uy * A.mines_out}
      local half = (shared.FAVOURS.mines.count - 1) * shared.FAVOURS.mines.gap / 2
      local start = {x = mid.x + uy * half, y = mid.y - ux * half}
      if favours.use(force, "mines", start, {x = start.x - uy, y = start.y + ux}) then used("mines", mid) end
    end
  end
  -- (Its wave's front: one of its wave within cover_near of the wave's target.)
  local w = a.wave
  local front
  if w and w.target and home then
    for _, rec in ipairs(own.units(force)) do
      local p = rec.e.valid and rec.e.position
      if p and a.roles and a.roles[rec.id] == "wave" and (p.x - w.target.x) ^ 2 + (p.y - w.target.y) ^ 2 <= A.cover_near * A.cover_near then front = p; break end
    end
  end
  -- (Smoke or dust over a wave nearing its target: between them, on its side.)
  if front and favours.wait(force, "smoke") == 0 then
    local at = {x = (front.x + w.target.x) / 2, y = (front.y + w.target.y) / 2}
    if favours.use(force, "smoke", at) then used("smoke", at) end
  end
  -- (The landings, the airlift's and the ambush's: down where its own side fights, never on the enemy's thickest:
  -- land_behind tiles behind its wave's front as it nears its target, or halfway out to a threat it is defending its
  -- home against. Aimed at the enemy's hot spot, each side dropped its men into the other's base every clock, six lost
  -- and nothing killed, five times a game: seed 11 traced, 2026-12-05.)
  for _, k in ipairs({"airlift", "ambush"}) do
    if favours.wait(force, k) == 0 then
      local at
      if front then
        local ux, uy = unit(home.x - front.x, home.y - front.y)
        at = {x = front.x + ux * A.land_behind, y = front.y + uy * A.land_behind}
      elseif a.defending and home and (a.defending.worth or 0) >= A.worth then
        at = {x = (home.x + a.defending.x) / 2, y = (home.y + a.defending.y) / 2}
      end
      if at and favours.use(force, k, at) then used(k, at) end
    end
  end
  -- (The flyover over the enemy's home while it believes no building of theirs.)
  if favours.wait(force, "flyover") == 0 and a.enemy_home then
    local b = belief.of(force)
    local known = false
    for _, s in pairs(b and b.structures or {}) do if s.force == a.enemy then known = true; break end end
    if not known and favours.use(force, "flyover", {x = a.enemy_home.x, y = a.enemy_home.y}) then used("flyover", a.enemy_home) end
  end
  -- (The supply drop at home.)
  if favours.wait(force, "supply") == 0 and home then
    local at = {x = home.x, y = home.y + 8}
    if favours.use(force, "supply", at) then used("supply", at) end
  end
  -- (The technical on the nearest wreck it sees near home.)
  if favours.wait(force, "technical") == 0 and home then
    local best = favours.wreck_seen(force, home, A.wreck_reach)
    if best and favours.use(force, "technical", best) then used("technical", best) end
  end
  -- (Sabotage on an enemy building it sees now, its power first.)
  if favours.wait(force, "sabotage") == 0 then
    local b = belief.of(force)
    local best
    for _, s in pairs(b and b.structures or {}) do
      if s.force == a.enemy and sight.visible(force, s.x, s.y) then
        local power = shared.BUILD[s.kind] and shared.BUILD[s.kind].supply
        if not best or (power and not best.power) then best = {x = s.x, y = s.y, power = power} end
      end
    end
    if best and favours.use(force, "sabotage", best) then used("sabotage", best) end
  end
end

-- Outposts (the author, 2026-11-30: a second base a deployed vehicle's, a refinery a mining outpost): a refinery of its
-- more than OUT_FROM tiles from home with no outpost of its within OUT_NEAR wants one (a.outpost_wanted, economy.lua
-- buys its deployable); the deployable goes to the spot nearest home round that refinery where its building fits, and
-- deploys there. Each 10 s.
local OUT_FROM, OUT_NEAR, STUCK_FOR = 40, 20, 30
local function outposts(ctx, tick)
  if tick % 600 >= 60 then return end
  local a, F = ctx.a, ctx.f
  if not F.deployable then return end
  local into = shared.DEPLOYS[F.deployable]
  local posts = {}
  for _, b in ipairs(own.buildings(ctx.force)) do if b.name == into and b.e.valid then posts[#posts + 1] = b.e.position end end
  a.outposts = posts
  local want
  for _, b in ipairs(own.buildings(ctx.force)) do
    if shared.REFINERIES[b.name] and b.e.valid then
      local p = b.e.position
      if (p.x - a.home.x) ^ 2 + (p.y - a.home.y) ^ 2 > OUT_FROM * OUT_FROM then
        local has = false
        for _, q in ipairs(posts) do if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 <= OUT_NEAR * OUT_NEAR then has = true end end
        if not has and not want then want = {x = p.x, y = p.y} end
      end
    end
  end
  -- (First a field its economy wants to mine and cannot build by: the outpost goes beside it, its refinery after.)
  local ef = a.expand_field
  if ef then
    local has = false
    for _, q in ipairs(posts) do if (q.x - ef.x) ^ 2 + (q.y - ef.y) ^ 2 <= OUT_NEAR * OUT_NEAR then has = true end end
    if not has then want = {x = ef.x, y = ef.y} end
  end
  a.outpost_wanted = want
  if not want then return end
  for _, rec in ipairs(own.units(ctx.force)) do
    if rec.base == F.deployable and rec.e.valid then
      local g = a.outpost_goal
      if not g or (g.for_x ~= want.x or g.for_y ~= want.y) then
        -- (Its spot: round the refinery, 8 to 14 tiles out, nearest home, where its building fits.)
        local best, bd
        for r = 8, 14, 2 do
          for k = 0, 15 do
            local an = k / 16 * 2 * math.pi
            local q = {x = math.floor(want.x + r * math.cos(an)) + 0.5, y = math.floor(want.y + r * math.sin(an)) + 0.5}
            local d = (q.x - a.home.x) ^ 2 + (q.y - a.home.y) ^ 2
            if (not bd or d < bd) and deploy.fits(F.deployable, q, ctx.force) then best, bd = q, d end
          end
          if best then break end
        end
        if not best then return end
        g = {x = best.x, y = best.y, for_x = want.x, for_y = want.y}
        a.outpost_goal = g
      end
      local p = rec.e.position
      -- (Stopped short: not moved 2 tiles in STUCK_FOR s. Within OUT_NEAR of its field it deploys at its spot or where it
      -- stands; else it is sent again. Sent once and never again, the Engineer's command truck sat 14 tiles from its
      -- field from 13:00 to the end and Grubstake's wagon 33 tiles short from 3:30 to 10:00, 8080.)
      local tr = a.outpost_track
      if not tr or tr.id ~= rec.id or (p.x - tr.x) ^ 2 + (p.y - tr.y) ^ 2 > 4 then
        tr = {id = rec.id, x = p.x, y = p.y, since = tick}
        a.outpost_track = tr
      end
      local stuck = tick - tr.since >= STUCK_FOR * 60
      local by_field = (p.x - want.x) ^ 2 + (p.y - want.y) ^ 2 <= OUT_NEAR * OUT_NEAR
      if (p.x - g.x) ^ 2 + (p.y - g.y) ^ 2 <= 9 or (stuck and by_field) then
        -- (At its spot when within 6 tiles of it, else where it stands: never a building 14 tiles from its vehicle.)
        local near_g = (p.x - g.x) ^ 2 + (p.y - g.y) ^ 2 <= 36
        if deploy.one(rec.id, near_g and {x = g.x, y = g.y} or nil) then
          ctx.log(string.format("outpost deployed at %d,%d by its refinery at %d,%d", math.floor(g.x), math.floor(g.y), math.floor(want.x), math.floor(want.y)))
          a.outpost_goal = nil
          a.stats.outposts = (a.stats.outposts or 0) + 1
        end
      elseif stuck or not (rec.spec and rec.spec.kind == "move" and rec.spec.pos and rec.spec.pos.x == g.x and rec.spec.pos.y == g.y) then
        if stuck then
          ctx.log(string.format("outpost vehicle stuck at %d,%d (for %d,%d): sent again", math.floor(p.x), math.floor(p.y), math.floor(g.x), math.floor(g.y)))
          tr.since = tick
        end
        own.order(ctx.force, rec.id, {kind = "move", pos = {x = g.x, y = g.y}, radius = 1})
      end
      return
    end
  end
end

function military.tick(ctx, tick)
  if not ctx.a.home then return end
  outposts(ctx, tick)
  grudge(ctx)
  under_rings(ctx, tick)
  orbital(ctx, tick)
  use_favours(ctx, tick)
  local by = roster(ctx)
  garrisons(ctx, by, tick)
  clear_garrisons(ctx, by, tick)
  -- A passive plan (a camp) only answers threats at its home; its units stand where they were put.
  if ctx.plan.passive then defend(ctx, by, tick); return end
  scout(ctx, by, tick)
  hunt(ctx, by, tick)
  guard(ctx, by)
  expand(ctx, by, tick)
  -- (Defending, the pool stays on its threat: the rally would pull it back, and no wave leaves.)
  -- (A push out goes on while it defends: defending froze it, neither sent again nor ended, the consult found; in a
  -- mirror each side's raiders stopped the other's offence.)
  -- (Defending takes what it needs and the rest goes on: its push and its waves run beside it.)
  defend(ctx, by, tick)
  if push(ctx, by, tick) then treads(ctx, by, tick); breach(ctx, by, tick); return end
  waves(ctx, by, tick)
  treads(ctx, by, tick)
  breach(ctx, by, tick)
end

function military.lines(ctx)
  local a = ctx.a
  local counts = {}
  for _, r in pairs(a.roles) do counts[r] = (counts[r] or 0) + 1 end
  local w = a.wave
  return {string.format("army: scout %d, hunters %d, guard %d, pool %d, wave %d", counts.scout or 0, counts.hunter or 0,
    counts.guard or 0, counts.pool or 0, counts.wave or 0),
    w and string.format("wave out at a %s %d,%d, sent worth %d%s", tostring(w.target.what):gsub("^ert%-", ""), math.floor(w.target.x),
      math.floor(w.target.y), math.floor(w.sent), w.back and ", turning back" or "") or "no wave out"}
end

return military
