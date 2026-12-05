-- Layer 2, economy and build: the plan's build order first, then standing rules.
--   power: a structure that would draw past the supply waits for a power shack, bought first;
--   trucks: the plan's number kept;
--   units: an idle unit tab buys by the composition rule (its plan's mix, leaning to the class that beats what it
--     believes the enemy fields most of), under the cap (rules.cap()) that binds the AI as it binds the player;
--   a lost scout is replaced first.
local shared = require("shared")
local rules = require("scripts.rules")
local production = require("scripts.production")
local base = require("scripts.base")
local own = require("scripts.own")
local belief = require("scripts.ai.belief")
local planner = require("scripts.ai.planner")
local ledger = require("scripts.ledger")
local derricks = require("scripts.derricks")
local ore = require("scripts.ore")

local economy = {}

local function count_built(force, name) return base.count(force, name) end
local function queued(force, tab, name)
  local t = production.of(force)[tab]
  local n = (t.ready == name) and 1 or 0
  for _, q in ipairs(t.queue) do if q == name then n = n + 1 end end
  return n
end

-- The next building of the build order on this tab not yet had (built, building or ready), counting repeats; and
-- whether any of the order is left on it.
local function next_in_order(ctx, tab)
  local seen, left = {}, false
  -- (A lean start, under shared.AI.lean_start in hand at its first look, takes its plan's lean_order where it has one.)
  for _, name in ipairs((ctx.a.lean and ctx.plan.lean_order) or ctx.plan.order) do
    seen[name] = (seen[name] or 0) + 1
    local spec = shared.BUILD[name]
    if spec and spec.tab == tab and count_built(ctx.force, name) + queued(ctx.force, tab, name) < seen[name] and planner.has_slot(ctx.a, name) then
      left = true
      -- (What it cannot buy yet is passed over, not waited on: a tree that wants a later item first would stop it.)
      if production.available(ctx.force, name) then return name, true end
    end
  end
  return nil, left
end

local function draw_of(name) local s = shared.BUILD[name]; return s and s.draw or 0 end

-- The composition rule: the plan's mix, weighted toward the class that beats what it believes the enemy fields most of.
-- Its buys of a kind, their ticks (the breakers' lean counts the recent ones).
function economy.note_buy(a, name)
  a.bought = a.bought or {}
  local l = a.bought[name] or {}
  l[#l + 1] = game.tick
  while #l > 0 and game.tick - l[1] > 7200 do table.remove(l, 1) end
  a.bought[name] = l
end

function economy.pick(ctx, tab)
  local mix = {}
  for name, w in pairs(ctx.plan.mix) do mix[name] = w end
  local b = belief.of(ctx.force)
  local by = {}
  for _, u in pairs(b and b.units or {}) do
    local c = shared.CLASS[u.kind]
    if c and c ~= "none" then by[c] = (by[c] or 0) + belief.weight(u) end
  end
  local most, mw = nil, 0
  for c, w in pairs(by) do if w > mw then most, mw = c, w end end
  -- (Any kind of its faction it can buy now, not its mix's alone: Rush's mix, shotgun hands, sappers and buggies, had
  -- nothing that beats massed rifles or tanks, and it met both every game; the mirror match, 11%.)
  if most then
    local fac = ctx.a.faction
    for name, spec in pairs(shared.BUILD) do
      local mine = (spec.faction or "engineer") == fac
      local fighter = spec.tab == "infantry" or spec.tab == "vehicles" or spec.tab == "air"
      if mine and fighter and not shared.UNARMED[name] and not shared.HARVESTERS[name] and not shared.DEPLOYS[name]
          and production.available(ctx.force, name) then
        for _, c in ipairs(shared.BEATS[shared.CLASS[name]] or {}) do if c == most then mix[name] = (mix[name] or 0) + 0.5 end end
      end
    end
  end
  -- (And toward its building-breakers when it believes in defences: a third or more of the enemy's worth it sees in
  -- turrets leans its mix to the warheads strong against structures, the sapper's charge, the dozer's ram. The author,
  -- and it avoided the player's turrets instead.)
  if belief.defence_share(ctx.force) >= 1 / 3 then
    for name in pairs(mix) do
      local st = shared.STATS[name]
      local wh = st and st.warhead and shared.WARHEAD[st.warhead]
      -- (0.8: high explosive and ram; armour-piercing's 0.6 is no building-breaker, and the RPG trooper took the lean
      -- from the sapper, scenario turrets.)
      -- (Four of a kind at most: against the Engineer's AI, which builds its turrets and coils as it goes, the lean never
      -- ended and Grubstake's army was a third sappers by minute 8, siege men losing in the open; the mirror match, 17%.)
      if wh and wh.structure >= 0.8 then
        -- (Alive, queued, and bought in the last two minutes: alive alone, and they died fast, kept the lean on and
        -- Grubstake bought 77 sappers in a game, valley 33.)
        local n = queued(ctx.force, shared.BUILD[name].tab, name)
        for _, rec in ipairs(own.units(ctx.force)) do if rec.base == name then n = n + 1 end end
        for _, t in ipairs((ctx.a.bought or {})[name] or {}) do if game.tick - t < 7200 then n = n + 1 end end
        if n < shared.AI.breakers.max then mix[name] = mix[name] + shared.AI.breakers.lean end
      end
    end
    -- (Its mortars, which outrange the turrets: three at most. The Engineer's artillery truck, its faction's siege.)
    local siege = ctx.f.siege
    if siege and production.available(ctx.force, siege) then
      local n = queued(ctx.force, "vehicles", siege)
      for _, rec in ipairs(own.units(ctx.force)) do if rec.base == siege then n = n + 1 end end
      if n < shared.AI.mortars.max then mix[siege] = (mix[siege] or 0) + shared.AI.mortars.lean end
    end
  end
  -- (Against enemy garrisons it believes in: its clearers (shared.GARRISON.clear), AI.garrison.clearers of a kind at
  -- most. Garrisoned town buildings by the middle derricks killed the Engineer's for none, valley 33.)
  local held = 0
  for _, t in pairs(b and b.towns or {}) do if t.holder and t.holder ~= ctx.force then held = held + 1 end end
  if held > 0 then
    -- (Not a building-breaker, which has its own lean: the sapper is both, and on both leans and its plan's share
    -- Grubstake bought 82, lost 65 and they destroyed 5,500, valley 33. As many alive as a clearing sends.)
    for name in pairs(shared.GARRISON.clear) do
      local st = shared.STATS[name]
      local wh = st and st.warhead and shared.WARHEAD[st.warhead]
      local breaker = wh and wh.structure >= 0.8
      if not breaker and production.available(ctx.force, name) then
        local n = queued(ctx.force, shared.BUILD[name].tab, name)
        for _, rec in ipairs(own.units(ctx.force)) do if rec.base == name then n = n + 1 end end
        if n < shared.AI.garrison.clearers then mix[name] = (mix[name] or 0) + 0.3 end
      end
    end
  end
  -- (Against the enemy's air, a fifth or more of what it sees: its quad cannons, four at most, the lean of
  -- shared.AI.anti_air. With none, the Engineer's drones met only its small arms.)
  local AA = shared.AI.anti_air
  local aa = ctx.f.anti_air
  if AA and aa and belief.air_share(ctx.force) >= AA.from and production.available(ctx.force, aa) then
    local n = queued(ctx.force, "vehicles", aa)
    for _, rec in ipairs(own.units(ctx.force)) do if rec.base == aa then n = n + 1 end end
    if n < AA.max then mix[aa] = (mix[aa] or 0) + AA.lean end
  end
  -- (Near its cap, the dearer kinds a head: from AI.dear.from of the cap each kind's weight grows with its price over
  -- AI.dear.price, to its full ratio at the cap. The cap counts heads: Grubstake's cheap men filled it by minute 8 with
  -- half the Engineer's worth, and it banked its income from then on; the mirror match, 15%.)
  local D = shared.AI.dear
  local used = production.headcount(ctx.force)
  local k = math.max(0, math.min(1, (used / rules.cap() - D.from) / (1 - D.from)))
  if k > 0 then
    for name, w in pairs(mix) do
      local c = shared.PRICE[shared.BUILD[name].price].cost
      mix[name] = w * (c / D.price) ^ k
    end
  end
  -- What it has in the field against what the mix wants: the most wanting kind of this tab.
  local have, total = {}, 0
  for _, rec in ipairs(own.units(ctx.force)) do if mix[rec.base] then have[rec.base] = (have[rec.base] or 0) + 1; total = total + 1 end end
  local sum = 0
  for _, w in pairs(mix) do sum = sum + w end
  local best, bv
  for name, w in pairs(mix) do
    if shared.BUILD[name].tab == tab and production.available(ctx.force, name) then
      local want = w / sum * (total + 1) - (have[name] or 0) - queued(ctx.force, tab, name)
      if not bv or want > bv or (want == bv and name < best) then best, bv = name, want end
    end
  end
  return best
end

-- Expansion (the ore fields, 2026-11-30): a refinery at the next field when the ore left by its refineries is under its
-- plan's expand_at, or while it has fewer than its plan's refineries (Boom's two); each 10 s, its structures tab idle,
-- the price in hand. Ahead of its build order: a field run dry is no income. (What is left it reads of the fields its
-- own refineries serve alone: its harvesters' knowledge.)
local EXPAND_AT, SAVE_FOR, DEPLOY_FOR = 15000, 150, 90
local DEAR_WAIT, DEPLOY_OFF = 45, 60
local LEFT_BY = shared.FIELD_SERVED
local function expand(ctx, tick)
  if tick % 600 >= 60 then return end
  local force, a, F = ctx.force, ctx.a, ctx.f
  local st = production.of(force).structures
  if #st.queue > 0 or st.ready then return end
  local refinery = F.refinery
  a.saving_for = nil
  if not (refinery and production.available(force, refinery)) then return end
  a.expand_field = nil
  -- (Whether it needs to, before where: it asked where first, and a field it read as unserved, its own mined home
  -- field, had it wanting an outpost and saving for one at 0:50, skirmish 55.)
  local refs = planner.refineries(force)
  -- (Not before its first refinery, its build order's: from a skirmish's bare start, 2026-12-05, Boom's plan of two took
  -- the structures tab at 1:00 for a second smelter it found no field for at 1:40, and its barracks came at 2:08.)
  if #refs == 0 then return end
  local left = 0
  -- (A field within LEFT_BY of a refinery counted as its: its first refinery stands at the base's spot nearest a field
  -- out of its reach, its trucks mining it, and by SERVES alone the field read as none, the AI saving for a second from
  -- 5:00 and its first wave held to 7.6 minutes, scenario ai.)
  for _, f in ipairs(ore.fields()) do
    for _, p in ipairs(refs) do
      if (p.x - f.x) ^ 2 + (p.y - f.y) ^ 2 <= LEFT_BY * LEFT_BY then left = left + ore.left(f); break end
    end
  end
  local why, low = nil, left < (ctx.plan.expand_at or EXPAND_AT)
  -- (Its plan's second refinery once both its producers stand: from a skirmish's bare start Boom's took the tab
  -- before its barracks, 2026-12-05. A laid base has them from the start.)
  local producing = true
  for _, name in pairs(F.producers or {}) do if base.count(force, name) == 0 then producing = false end end
  if low then why = math.floor(left) .. " ore left by its refineries"
  elseif #refs < (ctx.plan.refineries or 1) and producing then why = "its plan's " .. ctx.plan.refineries end
  if not why then return end
  -- (No field it can build by: the field it would want an outpost at, for its military to deploy beside, C&C's way.)
  local q, _, want = planner.field_spot(ctx, refinery)
  if not q then
    if want then
      if not (a.expand_said and a.expand_said.x == want.x and a.expand_said.y == want.y) then
        ctx.log(string.format("wants an outpost by the %s field at %d,%d (no field in its reach; %s)", want.kind, math.floor(want.x), math.floor(want.y), why))
        a.expand_said = {x = want.x, y = want.y}
      end
      a.expand_field = {x = want.x, y = want.y}
    end
    return
  end
  -- (Short of its price, it saves for it: units wait on it, as on the build order. The Engineer, spending as it earned,
  -- never had a smelter's 1,500 and mined a far field with no smelter by it, the mirror match's seed 11.)
  -- (Only for ore running low: saving for Boom's planned second refinery held its army back through its first wave's
  -- window, 8 minutes on a generated map. That one it buys when it can.)
  if ledger.balance(force) < shared.PRICE[shared.BUILD[refinery].price].cost then
    if not low then return end
    if not a.saving_said then ctx.log("saving for a " .. refinery:gsub("^ert%-", "") .. " to expand (" .. why .. ")") end
    a.saving_said = true
    -- (A saving lapses after SAVE_FOR seconds, and none again for five minutes: one never spent held its units short for
    -- good.)
    if a.saving_off_until and tick < a.saving_off_until then return end
    a.saving_since = a.saving_since or tick
    if tick - a.saving_since > SAVE_FOR * 60 then
      ctx.log("saving lapsed")
      a.saving_for, a.saving_since, a.saving_said = nil, nil, nil
      a.saving_off_until = tick + 300 * 60
      return
    end
    a.saving_for = refinery
    return
  end
  if production.buy(force, refinery) then
    a.saving_said, a.saving_since = nil, nil
    ctx.log("build " .. refinery:gsub("^ert%-", "") .. " to expand (" .. why .. ")")
  end
end

-- More factories (shared.AI.factories, the governor's rung): each 10 s its earnings noted; another producer, the tab
-- with fewer lines, when its income of the last two minutes runs past its lines' spending, or when it floats with its
-- lines busy, or at its cap while it holds twice the producer's price (spare lines bring a lost army back in a minute:
-- the time to re-max is what a capped side buys). PRODUCERS.max a tab, one a minute.
local function factories(ctx, tick)
  if tick % 600 >= 60 then return end
  local force, a, F = ctx.force, ctx.a, ctx.f
  local A = shared.AI.factories
  a.earn_hist = a.earn_hist or {}
  local h = a.earn_hist
  h[#h + 1] = {tick = tick, earned = own.earned(force)}
  if #h > 13 then table.remove(h, 1) end
  if not F.producers or #h < 13 then return end
  if a.factory_at and tick - a.factory_at < A.gap * 60 then return end
  local income = (h[#h].earned - h[1].earned) * 3600 / math.max(1, h[#h].tick - h[1].tick)
  local spend, pick, fewest, busy = 0, nil, nil, true
  -- (Its producers' lines alone, the tabs it builds factories for. From 80% of them since the Engineer's AI added no
  -- factory in any of twenty games at two-thirds income, 19 to 51 supply at its peak.)
  for tab, name in pairs(F.producers) do
    local open = production.open(force, tab)
    local n = open and production.capacity(force, tab) or 0
    spend = spend + n * A.rate[tab]
    if open and #production.of(force)[tab].queue < n then busy = false end
    if n < shared.PRODUCERS.max and production.available(force, name) and (not fewest or n < fewest or (n == fewest and tab == "infantry")) then
      pick, fewest = name, n
    end
  end
  if not pick then return end
  local price = shared.PRICE[shared.BUILD[pick].price].cost
  local capped = production.headcount(force) >= rules.cap() * 0.9
  local why
  if income > spend * A.past then why = string.format("income %d a minute past %d%% of its lines' %d", math.floor(income), math.floor(A.past * 100), spend)
  elseif a.float and busy then why = "floating, its lines busy"
  elseif capped and ledger.balance(force) > 2 * price then why = "at its cap with " .. math.floor(ledger.balance(force)) .. " in hand" end
  if not why then return end
  local st = production.of(force).structures
  if #st.queue > 0 or st.ready then return end
  if ledger.balance(force) < price + 500 then return end
  if production.buy(force, pick) then
    a.factory_at = tick
    ctx.log("build " .. pick:gsub("^ert%-", "") .. " (" .. why .. ")")
  end
end

-- Its front derrick: of those it holds, the nearest the enemy's home with fewer than two of its spare defence by it.
local function front_derrick(ctx)
  local a, F = ctx.a, ctx.f
  local best, bd
  for _, d in ipairs(own.derrick_spots(ctx.force)) do
    -- (Only one in its base's reach, where a defence may stand since 2026-12-05: its ring of spots runs 3 to 8 out.)
    if d.mine and d.kind == "derrick" and base.near_anchor(ctx.force, d, 8) then
      local n = 0
      for _, b in ipairs(own.buildings(ctx.force)) do
        if b.name == F.spare and b.e.valid and (b.e.position.x - d.x) ^ 2 + (b.e.position.y - d.y) ^ 2 <= 100 then n = n + 1 end
      end
      local dist = (d.x - a.enemy_home.x) ^ 2 + (d.y - a.enemy_home.y) ^ 2
      if n < 2 and (not bd or dist < bd) then best, bd = d, dist end
    end
  end
  return best
end

-- Its army's supply, its armed units' (shared.AI.army_floor: under it, units first).
local function armed_supply(force)
  local n = 0
  for _, rec in ipairs(own.units(force)) do if not shared.UNARMED[rec.base] then n = n + shared.supply_of(rec.base) end end
  return n
end

function economy.tick(ctx, tick)
  local force, a, F = ctx.force, ctx.a, ctx.f
  if ctx.plan.passive then return end
  -- (Its start lean or not, read once: the mission sets its credits after brain.start.)
  if a.lean == nil then a.lean = ledger.balance(force) < shared.AI.lean_start end
  -- (Thin: an army under the floor. Its units then come first: nothing held back for the order or a saving, no spare
  -- defences. At half the income, the Engineer's Armour bought coils and its workshop and saved six minutes for a
  -- smelter, and stood with 2 to 4 armed men for 25 minutes, the mirror match's seed 2024.)
  -- (The floor grows with the game: 4 a minute from 12 to 40; a flat 12 was met for good by minute 5.)
  local minutes = (game.tick - (a.started or 0)) / 3600
  local thin = armed_supply(force) < math.min(40, math.max(shared.AI.army_floor, 4 * minutes))
  -- Alarmed (shared.AI.alarm): the enemy's army it believes in, out in the field, past `ratio` times its own and worth
  -- `least`; it stops building but its power and defences and buys men. (Valley 99 watched: the Engineer's Boom put
  -- its first minutes into a smelter, generators, a bay, a radar and a workshop while Grubstake's Rush stood 34 strong
  -- at the map's middle and took ten sites to its one.)
  local AL = shared.AI.alarm
  local theirs, mine = 0, 0
  local bel = belief.of(force)
  for _, u in pairs(bel and bel.units or {}) do theirs = theirs + belief.value_of(u.kind) * belief.weight(u) end
  for _, rec in ipairs(own.units(force)) do if not shared.UNARMED[rec.base] then mine = mine + belief.value_of(rec.base) end end
  local was_alarmed = a.alarmed
  -- (Once alarmed, at ease only below `calm` times its own: at one ratio it flipped every few seconds, 8080.)
  a.alarmed = theirs > AL.least and theirs > mine * (was_alarmed and AL.calm or AL.ratio)
  if a.alarmed ~= was_alarmed then
    ctx.log(a.alarmed and string.format("alarmed: %d of theirs in the field to its %d; men before buildings", math.floor(theirs), math.floor(mine))
      or string.format("at ease: %d of theirs to its %d", math.floor(theirs), math.floor(mine)))
  end
  thin = thin or a.alarmed
  -- The governor's float (shared.AI.governor): seconds of production its credits in hand would pay for.
  local G = shared.AI.governor
  local rate = 0
  for tab, r in pairs(shared.AI.factories.rate) do
    if production.of(force)[tab] and production.open(force, tab) then rate = rate + production.capacity(force, tab) * r end
  end
  a.float_s = ledger.balance(force) / math.max(1, rate / 60)
  local was = a.float
  -- (No unit line, no float: a skirmish's bare start has none, and its 7,500 read as floating, 2026-12-05.)
  if rate > 0 and a.float_s > G.on and ledger.balance(force) > G.bank then a.float = true elseif rate == 0 or a.float_s < G.off then a.float = false end
  if a.float ~= was then ctx.log(a.float and string.format("floating: %d s of production in hand", math.floor(a.float_s)) or "spending: its credits down") end
  expand(ctx, tick)
  factories(ctx, tick)
  -- Defences: the order's on their own tab, beside the base's (the defenses tab).
  local dt = production.of(force).defenses
  local dname, dleft = nil, false
  if #dt.queue == 0 and not dt.ready then
    dname, dleft = next_in_order(ctx, "defenses")
    if dname and production.buy(force, dname) then ctx.log("build " .. dname:gsub("^ert%-", "")) end
  end
  -- Structures: the order, power first.
  local st = production.of(force).structures
  if #st.queue == 0 and not st.ready then
    local name = next_in_order(ctx, "structures")
    -- (Whether its order is done: a structures tab idle with credits before then is a stall, match.sh's check.)
    -- (Done: nothing on either tab it can buy now, as before the defences had a tab of their own. Counting a defence
    -- it could not buy yet as undone, a match read 1,710 s of stall, seed 101.)
    a.order_done = name == nil and dname == nil and #dt.queue == 0 and not dt.ready
    -- (Alarmed, only its power from the order, the order not done for that. And saving for an expansion's refinery:
    -- the order waits, so the tab is free for it. Its order held the tab and Grubstake saved for a refinery from 5:20 to
    -- the end, its units short of 1,500 all game, valley 33.)
    -- (Its outpost's deployable too, unless alarmed: with the order going on, the Engineer never had the price in 90 s.)
    local deploying = a.saving_deploy and not a.alarmed
    if (a.alarmed or a.saving_for or deploying) and name and name ~= F.power then name = nil; a.order_done = false end
    if name then
      local supply, draw = base.power(force)
      if draw + draw_of(name) > supply and name ~= F.power and production.available(force, F.power) then
        name = F.power
      end
      if production.buy(force, name) then ctx.log("build " .. name:gsub("^ert%-", "")) end
    else
      -- The order done: power kept, then its defences' slots filled while credits are spare. (Its splash, the scrap
      -- cannon, is its answer to small arms; with the order's three alone, the scripted Engineer's troopers took its base
      -- in every seed, match.sh.)
      local supply, draw = base.power(force)
      if supply - draw < 4 and production.available(force, F.power) and production.buy(force, F.power) then
        ctx.log("build " .. F.power:gsub("^ert%-", "") .. " (power margin " .. (supply - draw) .. ")")
      -- (Its scrapyard with credits spare, once: at the end of Boom's order it came before minute 5 and its 800 put the
      -- first wave past it, scenario ai.)
      -- (Its uplink, once: from minute AI.uplink.from, the order done, AI.uplink.spare past its price. The fun
      -- consult's item 1: the late game's deadline.)
      elseif not thin and not a.saving_for and not (a.saving_deploy and not a.alarmed) and F.top and ((game.tick - (a.started or 0)) >= shared.AI.uplink.from * 3600 or a.float)
          and ledger.balance(force) > shared.PRICE[shared.BUILD[F.top].price].cost + shared.AI.uplink.spare
          and base.count(force, F.top) == 0 and planner.has_slot(a, F.top)
          and production.available(force, F.top) and production.buy(force, F.top) then
        ctx.log("build " .. F.top:gsub("^ert%-", "") .. " (credits spare)")
      -- (Not before shared.AI.tier3.from minutes: the start's credits read as spare.)
      elseif not thin and not a.saving_for and not (a.saving_deploy and not a.alarmed) and F.tier3 and ledger.balance(force) > 1800 and base.count(force, F.tier3) == 0 and planner.has_slot(a, F.tier3)
          and (game.tick - (a.started or 0)) >= shared.AI.tier3.from * 3600
          and production.available(force, F.tier3) and production.buy(force, F.tier3) then
        ctx.log("build " .. F.tier3:gsub("^ert%-", "") .. " (credits spare)")
      elseif not thin and not a.saving_for and not (a.saving_deploy and not a.alarmed) and F.spare and ledger.balance(force) > 1500 and #dt.queue == 0 and not dt.ready
          and production.available(force, F.spare) and (front_derrick(ctx) or planner.has_slot(a, F.spare)) then
        -- (By its front derrick first, two there, then its home's slots: its defences stood at home while 116 of 162
        -- fights were away from a base, and Grubstake's destroyed 155 a game for 3,170 spent.)
        local fd = front_derrick(ctx)
        a.outpost_defend = fd and {x = fd.x, y = fd.y} or nil
        if production.buy(force, F.spare) then
          ctx.log("build " .. F.spare:gsub("^ert%-", "") .. (fd and string.format(" for its derrick at %d,%d", math.floor(fd.x), math.floor(fd.y)) or " (credits spare)"))
        end
      end
    end
  end
  -- Upgrades (the third tier): its build order done, 1,800 spare, its upgrades tab idle: the next of its order, led by
  -- what it sees of the enemy (mostly bullets: Scrap plating first; any fire: Asbestos first).
  local ut = production.of(force).upgrades
  if not a.saving_for and (a.order_done or a.float) and ut and #ut.queue == 0 and production.open(force, "upgrades") and ledger.balance(force) > 1800 then
    local list = {}
    local by = {}
    local b = belief.of(force)
    for _, u in pairs(b and b.units or {}) do
      local st = shared.STATS[u.kind]
      if st and st.warhead then by[st.warhead] = (by[st.warhead] or 0) + belief.weight(u) end
    end
    local total = 0
    for _, w in pairs(by) do total = total + w end
    for _, k in ipairs(shared.AI_UPGRADES[a.faction] or {}) do list[#list + 1] = k end
    for _, k in ipairs(list) do
      local name = "ert-up-" .. a.faction .. "-" .. k
      if shared.UPGRADE[name] and production.available(force, name) then
        if production.buy(force, name) then ctx.log("upgrade " .. k) end
        break
      end
    end
  end
  -- Units, under the cap, and from what the build order leaves: what the structure under way still owes and the next
  -- one's price are kept back (its whole 3,000 went on shotgun hands before its refinery, and with no trucks it had no
  -- income again: scenario ai). Trucks and the scout are its economy and its eyes: they need no leave.
  -- Its deployable for an outpost its military wants (its order done, the price and 800 in hand; at its cap too: a
  -- deployable counts for none); then two of its spare
  -- defence by each outpost, while credits are spare (planner.lua puts them there).
  a.saving_deploy = nil
  if a.outpost_wanted and F.deployable and (a.order_done or a.expand_field) and production.available(force, F.deployable)
      and queued(force, "vehicles", F.deployable) == 0 then
    local have = false
    for _, rec in ipairs(own.units(force)) do if rec.base == F.deployable then have = true end end
    -- (Saved for, as an expansion's refinery is: with room under a supply cap it spent all it earned on units.)
    -- (Its saving lapses after DEPLOY_FOR seconds, and none again for DEPLOY_OFF: five minutes off, the Engineer's next
    -- try came at 8:35, its home field dry at 9:00 and its harvesters driving 100 tiles to the far field, 8080.)
    a.saving_deploy = not have and F.deployable or nil
    if a.saving_deploy and a.deploy_off_until and game.tick < a.deploy_off_until then
      -- (Its pause first: stamped in the pause, every saving after it lapsed the moment it began, 8080.)
      a.saving_deploy = nil
    elseif a.saving_deploy then
      a.deploy_since = a.deploy_since or game.tick
      if game.tick - a.deploy_since > DEPLOY_FOR * 60 then
        ctx.log("outpost saving lapsed")
        a.saving_deploy, a.deploy_since, a.deploy_off_until = nil, nil, game.tick + DEPLOY_OFF * 60
      end
    else
      a.deploy_since = nil
    end
    if not have and ledger.balance(force) >= shared.PRICE[shared.BUILD[F.deployable].price].cost and production.buy(force, F.deployable) then
      a.saving_deploy, a.deploy_since = nil, nil
      ctx.log("train " .. F.deployable:gsub("^ert%-", "") .. " (an outpost by its refinery at " .. math.floor(a.outpost_wanted.x) .. "," .. math.floor(a.outpost_wanted.y) .. ")")
    end
  end
  if F.spare and a.outposts and #dt.queue == 0 and not dt.ready and ledger.balance(force) >= 1200 and production.available(force, F.spare) then
    for _, q in ipairs(a.outposts) do
      local n = 0
      for _, b in ipairs(own.buildings(force)) do
        if b.name == F.spare and b.e.valid and (b.e.position.x - q.x) ^ 2 + (b.e.position.y - q.y) ^ 2 <= 144 then n = n + 1 end
      end
      if n < 2 then
        a.outpost_defend = {x = q.x, y = q.y}
        if production.buy(force, F.spare) then ctx.log("build " .. F.spare:gsub("^ert%-", "") .. " for its outpost") end
        break
      end
    end
  end
  local units = own.units(force)
  -- (Its supply, queued units' too: two tabs buying in one second took it past the cap, scenario ai. Within 1 of the
  -- cap nothing more fits: production refuses what would pass it.)
  if production.headcount(force) >= rules.cap() then return end
  local reserve = 0
  if not thin then
    local cur = st.queue[1]
    if cur then reserve = reserve + shared.PRICE[shared.BUILD[cur].price].cost - (st.pay[1] or 0) end
    -- (Its structures' next: called with no tab, it matched no item and never held the next one back, a consult found.)
    local nxt = next_in_order(ctx, "structures")
    if nxt and nxt ~= cur then reserve = reserve + shared.PRICE[shared.BUILD[nxt].price].cost end
  end
  -- (An expansion's refinery saved for thin or alarmed alike: the army floor and the alarm let units spend it, and neither
  -- side built a second refinery; both harvests stopped at minute 12, valley 33. Its deployable's price unless alarmed,
  -- for DEPLOY_FOR seconds at most: its price and 800 held always kept the Engineer from units from 10:00 to 12:09
  -- against Grubstake's 64, which took its base, 8080; held only when not thin, it never saved enough to deploy one.)
  if a.saving_for then reserve = reserve + shared.PRICE[shared.BUILD[a.saving_for].price].cost end
  if a.saving_deploy and not a.alarmed then reserve = reserve + shared.PRICE[shared.BUILD[a.saving_deploy].price].cost end
  local spare = ledger.balance(force) - reserve
  -- (Floating, against its whole bank: a reserve then only kept its lines idle.)
  -- (Floating, its whole balance, but not while it saves: saving made it float, and floating spent the saving on gun
  -- buggies, its outpost's every saving lapsing, valley 33.)
  local saving = a.saving_for or (a.saving_deploy and not a.alarmed)
  local function affords(name) return ((a.float and not saving) and ledger.balance(force) or spare) >= shared.PRICE[shared.BUILD[name].price].cost end
  local trucks, scout_needed = 0, true
  for _, rec in ipairs(units) do
    if shared.HARVESTERS[rec.base] then trucks = trucks + 1 end
    if a.roles[rec.id] == "scout" then scout_needed = false end
  end
  -- A tab queues more while credits are spare (a unit tab held one at a time, and it sat on 2,000 for 170 s once its
  -- order was done, match.sh): one, and one more for each 1,000 spare, up to shared.QUEUE_MAX.
  local depth = math.min(shared.QUEUE_MAX, 1 + math.max(0, math.floor(spare / 1000)))
  -- What its military asks for first: a claim jumper to expand, what cracks a held push's defence. (While it saves for
  -- an outpost, from what the saving leaves: three engineers and a harvester took the Engineer's command truck's price
  -- each time, and it never deployed one, 8080.)
  local deploying = a.saving_deploy and not a.alarmed
  local function leave(name) return not deploying or spare >= shared.PRICE[shared.BUILD[name].price].cost end
  for _, want in ipairs({a.jumper_wanted and F.capturer or false, a.push_wants or false}) do
    if want and production.available(force, want) and leave(want) then
      local tab = shared.BUILD[want].tab
      local q = production.of(force)[tab]
      if queued(force, tab, want) == 0 and #q.queue < shared.QUEUE_MAX and production.buy(force, want) then
        ctx.log("train " .. want:gsub("^ert%-", "") .. " (asked for)")
        if want == a.push_wants then a.push_wants = nil end
      end
    end
  end
  local veh = production.of(force).vehicles
  if production.open(force, "vehicles") and #veh.queue < math.max(depth, production.capacity(force, "vehicles")) then
    local want
    -- (Two harvesters, its scout, then the rest of its plan's: Boom's four ahead of the scout had it unscouted at 4
    -- minutes, scenario ai.)
    local tq = trucks + queued(force, "vehicles", F.harvester)
    local hv_ok = production.available(force, F.harvester)
    if tq < math.min(2, ctx.plan.trucks) and hv_ok then
      want = F.harvester
    elseif scout_needed and production.available(force, ctx.plan.scout) then
      want = ctx.plan.scout
    elseif tq < ctx.plan.trucks and hv_ok and leave(F.harvester) then
      want = F.harvester
    else
      want = economy.pick(ctx, "vehicles")
      -- (Its pick short of its price: noted, so the other tabs keep it back DEAR_WAIT s at most. The barracks bought
      -- whatever was cheap whenever they could, its 900 tank never came, and the Engineer met Grubstake's scorchers
      -- with 48 flame troopers, 46 grenadiers and three tanks; the author watching 8080.)
      if want and not affords(want) then
        if not (a.dear and a.dear.name == want) then a.dear = {name = want, since = tick} end
        want = nil
      else
        a.dear = nil
      end
    end
    if want and production.buy(force, want) then ctx.log("train " .. want:gsub("^ert%-", "")); economy.note_buy(ctx.a, want) end
  end
  -- (What a dear vehicle waits on, kept back from the other tabs.)
  local dear_hold = 0
  if a.dear and tick - a.dear.since < DEAR_WAIT * 60 then dear_hold = shared.PRICE[shared.BUILD[a.dear.name].price].cost end
  local function affords_after(name) return dear_hold == 0 and affords(name) or (spare - dear_hold >= shared.PRICE[shared.BUILD[name].price].cost) end
  local inf = production.of(force).infantry
  if production.open(force, "infantry") and #inf.queue < math.max(depth, production.capacity(force, "infantry")) then
    local want = economy.pick(ctx, "infantry")
    if want and affords_after(want) and production.buy(force, want) then ctx.log("train " .. want:gsub("^ert%-", "")); economy.note_buy(ctx.a, want) end
  end
  -- Its air, by the same rule.
  local air = production.of(force).air
  if air and production.open(force, "air") and #air.queue < math.max(depth, production.capacity(force, "air")) then
    local want = economy.pick(ctx, "air")
    if want and affords_after(want) and production.buy(force, want) then ctx.log("train " .. want:gsub("^ert%-", "")); economy.note_buy(ctx.a, want) end
  end
end

return economy
