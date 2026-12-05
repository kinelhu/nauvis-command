-- The after-action report's record (the author, 2026-11-30). One record a game, kept in storage, read by whatever draws
-- it: today tools/aar.py's page from a test's aar.json; later the debrief's own tabs. Nothing here draws.
--   storage.aar = {started, every, sides = {[force] = side}, events = {{t, force, kind, text, x, y}}}
--   side = {faction, samples = {{t, army, supply, bank, earned}}, kinds = {[name] = {built, lost, lost_value, kills,
--     killed_value}}, ai = {plan, lines = {{t, text}}} | nil}
-- t: seconds since the game's start. army: the worth of its units standing (their price); earned: all it has earned
-- (refunds aside), so income is a difference of two samples.
local shared = require("shared")
local ledger = require("scripts.ledger")
local registry = require("scripts.registry")
local ore = require("scripts.ore")

local aar = {}
local EVERY = 30 * 60          -- ticks a sample
local MOST = {events = 600, lines = 600, deaths = 5000, snaps = 180}
local SNAP = 10 * 60           -- ticks an army snapshot (the trace: the author, 2026-11-30, wanting to see
                               -- what happens within single games)
aar.roles = nil                -- set by control.lua: an AI force's unit roles (storage.ai[f].roles), or nil
aar.supply = nil               -- set by control.lua: production.headcount
aar.faction = nil              -- set by control.lua: production.faction
aar.spots = nil                -- set by control.lua: the mission's spots (homes, derricks, sites, ore fields)

-- The map, once, at the first sample (the mission laid by then): its ground every STEP tiles as a row of letters ("w"
-- water, " " off the map, "." ground), its half-width, and its spots: for the heatmaps (the author, 2026-11-30).
local STEP = 6
local function map_of()
  local s = game.surfaces.nauvis
  local half = (storage.mission and storage.mission.half) or 225
  local rows = {}
  for y = -half, half, STEP do
    local row = {}
    for x = -half, half, STEP do
      local t = s.get_tile(x, y)
      local n = t and t.valid and t.name or "out-of-map"
      row[#row + 1] = (n:find("water") and "w") or (n == "out-of-map" and " ") or "."
    end
    rows[#rows + 1] = table.concat(row)
  end
  local sp = aar.spots and aar.spots() or {}
  local function pts(list)
    local out = {}
    for _, p in ipairs(list or {}) do out[#out + 1] = {x = p.x or p[1], y = p.y or p[2], kind = p.kind or p[3]} end
    return out
  end
  -- (The ore fields as laid, each its square and kind, for the replay to draw: the author, 2026-11-30. The mission's
  -- spots when none was laid.)
  local fields = {}
  for _, f in ipairs(ore.fields()) do fields[#fields + 1] = {x = f.x, y = f.y, kind = f.kind, size = f.size} end
  return {half = half, step = STEP, rows = rows, homes = {player = sp.player, foe = sp.ai}, derricks = pts(sp.derricks),
    sites = pts(sp.sites), ores = #fields > 0 and fields or pts(sp.ores)}
end

local function cost(name)
  local b = shared.BUILD[name]
  local p = b and shared.PRICE[b.price]
  return p and p.cost or 0
end
local function base(name) return shared.base_of(name) end
local function now() return storage.aar and math.floor((game.tick - storage.aar.started) / 60) or 0 end

-- A new record for a game beginning (campaign.begin): the sides that play it.
function aar.start(forces)
  storage.aar = {started = game.tick, every = EVERY / 60, sides = {}, events = {}, deaths = {}, snaps = {}, control = {}, powers = {}}
  for _, f in ipairs(forces) do storage.aar.sides[f] = {samples = {}, kinds = {}} end
end

local function side(force)
  local r = storage.aar
  return r and r.sides[force]
end
local function kind(s, name)
  local k = s.kinds[name]
  if not k then k = {built = 0, lost = 0, lost_value = 0, kills = 0, killed_value = 0}; s.kinds[name] = k end
  return k
end

function aar.event(force, what, text, pos)
  local r = storage.aar
  if not r or r.ended or #r.events >= MOST.events then return end
  r.events[#r.events + 1] = {t = now(), force = force, kind = what, text = text, x = pos and math.floor(pos.x), y = pos and math.floor(pos.y)}
end

-- A building put down (base.place): its kind's built count and the worth spent on it (defences' worth, set
-- against what they destroyed: whether they paid).
function aar.placed(force, name)
  local s = side(force)
  if not s or storage.aar.ended then return end
  local k = kind(s, name)
  k.built, k.spent = k.built + 1, (k.spent or 0) + cost(name)
end

function aar.built(force, name)
  local s = side(force)
  if s then kind(s, name).built = kind(s, name).built + 1 end
end

-- A death: the loser's kind lost its worth; the killer's kind (the cause's) killed it. A building's loss is a moment.
function aar.died(e)
  local en = e.entity
  if not (en and en.valid and storage.aar) then return end
  local name = base(en.name)
  if not shared.BUILD[name] then return end
  local v = cost(name)
  -- (Each death's time and place: the fights are read from them, clusters in time and space.)
  local r = storage.aar
  if not r.ended and #r.deaths < MOST.deaths then
    -- (Its killer's kind, none for a script's damage: a power's shells, a car bomb, a crush; the trace sets those
    -- against the powers used near them.)
    local by = e.cause and e.cause.valid and base(e.cause.name) or nil
    r.deaths[#r.deaths + 1] = {t = now(), x = math.floor(en.position.x), y = math.floor(en.position.y), force = en.force.name, value = v,
      name = name, by = by, by_force = e.force and e.force.name or nil}
  end
  local s = side(en.force.name)
  if s then
    local k = kind(s, name)
    k.lost, k.lost_value = k.lost + 1, k.lost_value + v
  end
  local killer = e.cause and e.cause.valid and base(e.cause.name)
  local ks = e.force and side(e.force.name)
  if ks and killer and shared.BUILD[killer] then
    local k = kind(ks, killer)
    k.kills, k.killed_value = k.kills + 1, k.killed_value + v
  end
  -- (A building's loss, not a defence's or a wall's: the moments a base is broken.)
  local st = shared.STATS[name]
  if st and st.armour == "structure" and shared.BUILD[name].tab ~= "defenses" then
    aar.event(en.force.name, "building-lost", name, en.position)
  end
end

-- What its AI decided (brain.log's lines), the routine buys left out: the opponent's game, as it played it.
local ROUTINE = {"^train ", "^placed ", "^upgrade ", "^scout sent", "^threat at home gone", "^hunters ", "^build [%w-]+$",
  "^build [%w-]+ %(credits spare%)", "^build [%w-]+ %(power margin", "^slot ", "^wave back in the pool", "^treads: ",
  "^garrison of ", "^a buggy sent for salvage", "^a [%w-]+ sent for salvage", "^a claim jumper for ",
  "^build [%w-]+ for its outpost", "^barrage at ", "^clearing ", "^breach: "}
function aar.ai_line(force, text)
  local s = side(force)
  if not s then return end
  for _, p in ipairs(ROUTINE) do if text:find(p) then return end end
  s.ai = s.ai or {lines = {}}
  if storage.aar.ended then return end
  -- (Its home defended again within a minute: one line, the first.)
  local last = s.ai.lines[#s.ai.lines]
  -- (The same line again: once.)
  if last and last.text == text then return end
  if last and text:find("^defending home") and last.text:find("^defending home") and now() - last.t < 60 then return end
  if #s.ai.lines < MOST.lines then s.ai.lines[#s.ai.lines + 1] = {t = now(), text = text} end
  local plan = text:match("^start: [%w]+, plan (%w+)")
  if plan then s.ai.plan = plan end
end

-- A power or favour used (favours.lua, powers.lua): its kind, where, when.
function aar.power(force, key, pos)
  local r = storage.aar
  if not r or r.ended or #r.powers >= 400 or not pos then return end
  -- (Once: a favour's salvo reaches here by its favour and by its strike.)
  local last = r.powers[#r.powers]
  if last and last.force == force and last.t == now() and last.x == math.floor(pos.x or pos[1]) then return end
  r.powers[#r.powers + 1] = {t = now(), force = force, key = key, x = math.floor(pos.x or pos[1]), y = math.floor(pos.y or pos[2])}
end

-- An army snapshot (each SNAP ticks): each side's units by what they do (their AI role, or "none"), each group's count,
-- worth, middle and spread. What the armies were doing, where, all game.
local function snap()
  local r = storage.aar
  local by = {}
  for _, rec in ipairs(registry.each()) do
    if rec.kind == "unit" and rec.e.valid then
      local f = rec.e.force.name
      if r.sides[f] then
        local roles = aar.roles and aar.roles(f)
        local role = roles and roles[rec.id] or (shared.HARVESTERS[rec.base] and "harvest") or (shared.UNARMED[rec.base] and "unarmed") or "none"
        local g = by[f .. "|" .. role]
        if not g then g = {force = f, role = role, n = 0, value = 0, sx = 0, sy = 0, pts = {}}; by[f .. "|" .. role] = g end
        local p = rec.e.position
        g.n, g.value, g.sx, g.sy = g.n + 1, g.value + cost(rec.base), g.sx + p.x, g.sy + p.y
        g.pts[#g.pts + 1] = p
      end
    end
  end
  local groups = {}
  for _, g in pairs(by) do
    local mx, my = g.sx / g.n, g.sy / g.n
    -- (The spread of its nearest four fifths, and how many stand 40 tiles and more off its middle: the farthest one
    -- alone read a straggler as a scattered group.)
    local ds = {}
    for _, p in ipairs(g.pts) do ds[#ds + 1] = math.sqrt((p.x - mx) ^ 2 + (p.y - my) ^ 2) end
    table.sort(ds)
    local far = 0
    for _, d in ipairs(ds) do if d > 40 then far = far + 1 end end
    local spread = ds[math.max(1, math.ceil(#ds * 0.8))] or 0
    groups[#groups + 1] = {force = g.force, role = g.role, n = g.n, value = g.value, x = math.floor(mx), y = math.floor(my),
      spread = math.floor(spread), far = far}
  end
  -- (And every unit and building where it stands, for the replay: per side, flat rows of kind index, x, y, health in
  -- tenths, role index. The author, 2026-11-30)
  r.kinds = r.kinds or {}; r.kind_ix = r.kind_ix or {}
  r.role_names = r.role_names or {}; r.role_ix = r.role_ix or {}
  local function ix(list, map, name)
    local i = map[name]
    if not i then list[#list + 1] = name; i = #list; map[name] = i end
    return i
  end
  local frame = {}
  for _, rec in ipairs(registry.each()) do
    if rec.e.valid and r.sides[rec.e.force.name] then
      local f = rec.e.force.name
      local row = frame[f]
      if not row then row = {}; frame[f] = row end
      local roles = rec.kind == "unit" and aar.roles and aar.roles(f)
      local role = rec.kind ~= "unit" and "building" or (roles and roles[rec.id]) or (shared.HARVESTERS[rec.base] and "harvest") or "none"
      local p = rec.e.position
      local hp = rec.e.max_health and rec.e.max_health > 0 and math.floor(rec.e.health / rec.e.max_health * 10 + 0.5) or 10
      local ki = ix(r.kinds, r.kind_ix, rec.base)
      -- (Its tab, for how the replay draws it: infantry, vehicles, air, defenses, structures, hq.)
      r.kind_tab = r.kind_tab or {}
      if not r.kind_tab[ki] then local b = shared.BUILD[rec.base]; r.kind_tab[ki] = b and (b.tab or "hq") or "other" end
      row[#row + 1] = ki
      row[#row + 1] = math.floor(p.x)
      row[#row + 1] = math.floor(p.y)
      row[#row + 1] = hp
      row[#row + 1] = ix(r.role_names, r.role_ix, role)
    end
  end
  r.snaps[#r.snaps + 1] = {t = now(), groups = groups, units = frame}
  -- And who holds each site.
  local owners = {}
  for _, d in ipairs((storage.derricks and storage.derricks.list) or {}) do owners[#owners + 1] = d.id and (d.owner or "-") or "x" end
  r.control[#r.control + 1] = {t = now(), owners = table.concat(owners, ",")}
end

-- The game's end (campaign.tick): its result, the player's, and a last sample; the record then stands still.
function aar.finish(result)
  local r = storage.aar
  if not r or r.ended then return end
  r.result = result
  aar.sample()
  r.ended = now()
  -- (Its spending by item at the end: the trace sorts it by tab.)
  for f, s in pairs(r.sides) do
    local b = ledger.book(f)
    s.spent_by, s.spent_tab = {}, {}
    for what, v in pairs(b.spent or {}) do
      s.spent_by[what] = math.floor(v)
      local spec = shared.BUILD[what]
      local tab = (spec and (spec.tab or (spec.opens and "headquarters"))) or what
      s.spent_tab[tab] = (s.spent_tab[tab] or 0) + math.floor(v)
    end
  end
end

function aar.tick(tick)
  local r = storage.aar
  if not r or r.ended then return end
  if (tick - r.started) % SNAP == 0 and #r.snaps < MOST.snaps then snap() end
  if (tick - r.started) % EVERY ~= 0 then return end
  aar.sample()
end

function aar.sample()
  local r = storage.aar
  if r and not r.map then r.map = map_of() end
  local worth = {}
  for _, rec in ipairs(registry.each()) do
    -- (Armed units only: harvesters, trucks, capturers and deployables counted in it until 2026-11-30, four harvesters
    -- 2,400 of a 4,100 "army" at minute 6, valley 33.)
    local st = rec.kind == "unit" and shared.STATS[rec.base]
    if st and st.warhead and rec.e.valid then
      local f = rec.e.force.name
      worth[f] = (worth[f] or 0) + cost(rec.base)
    end
  end
  -- (The ore left in each field, the map's order, each sample.)
  if #ore.fields() > 0 then
    local left = {}
    for i, f in ipairs(ore.fields()) do left[i] = ore.left(f) end
    r.ore = r.ore or {}
    r.ore[#r.ore + 1] = {t = now(), left = left}
  end
  for f, s in pairs(r.sides) do
    s.faction = s.faction or (aar.faction and aar.faction(f))
    local b = ledger.book(f)
    local earned = 0
    for src, v in pairs(b.earned or {}) do if src ~= "refund" then earned = earned + v end end
    local spent = 0
    for what, v in pairs(b.spent or {}) do spent = spent + v end
    s.samples[#s.samples + 1] = {t = now(), army = worth[f] or 0, supply = aar.supply and aar.supply(f) or 0,
      bank = math.floor(ledger.balance(f)), earned = math.floor(earned), spent = math.floor(spent)}
  end
end

function aar.record() return storage.aar end

-- The most valuable unit a side had (the score page's MVP; the menu pass, 2026-12-04): the unit whose kills were worth
-- the most, kept at each kill (its tally only rises, so the best at any kill is the best of the game). Its kind, rank,
-- the worth it destroyed, and whether it stood at the end.
function aar.mvp(rec)
  local r = storage.aar
  if not (r and not r.ended and rec and rec.e and rec.e.valid and rec.vet) then return end
  local s = r.sides[rec.e.force.name]
  if not s then return end
  local best = s.mvp
  if best and best.id ~= rec.id and best.value >= rec.vet.value then return end
  s.mvp = {id = rec.id, name = rec.base, rank = rec.vet.rank, value = math.floor(rec.vet.value)}
end

-- An order given by a side's player (a right-click, a mode's click, a key's order, a purchase): the score page's
-- orders a minute, C&C's and StarCraft's actions a minute.
function aar.order(force)
  local s = side(force)
  if s and not storage.aar.ended then s.orders = (s.orders or 0) + 1 end
end

return aar
