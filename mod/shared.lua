-- Numbers read by the data stage and the control stage alike: never typed twice (CLAUDE.md). Sources: DESIGN.md
-- (Decided, Pacing, Economy, The opponent's AI) and the consult's section 2 grid
-- (docs/reviews/2026-11-27-rts-consult.md), to be tuned headless; the ratios matter more than the values.
-- The folder is `mod/` until the mod has a name; nothing here names it.
local shared = {}

-- Scale (decided 2026-11-28).
-- The cap is supply, not heads (the author, 2026-11-30): a side's units' supply, standing, queued, aboard and
-- garrisoned, at most CAP, the AI's too. At 60 heads Grubstake's cheap men filled it with half the Engineer's worth in
-- the field (shared.supply_of: infantry 1, light vehicles and fliers 2, heavy 3). (100 to 150, 2026-11-30, the author:
-- the rich side stood at 100 with its money into defences.)
shared.CAP = 150
-- The skirmish's setup screen (the menu pass, 2026-12-04; scripts/setup.lua, scripts/rules.lua): each setting's choices
-- and the one it opens on. Credits a side at the start (5,000 a side since the skirmish began); the supply cap (CAP the
-- default); the game's speed (single player; the units are tuned at 1). Superweapons, favours and crates are on or off,
-- on by default. The kinds offered, in the screen's order (missions/mapgen.lua's KINDS). (The credits and the start
-- calibrated on Red Alert 2's skirmish, 2026-12-05; the author. DESIGN.md, The skirmish's start: RA2's 10,000 paid for
-- its power, refinery, barracks and war factory, 5,300, 1.9 times over; this game's same four with the power they draw
-- cost 4,100 for the Engineer and 3,550 for Grubstake, 0.72 of RA2's, so 7,500 pays for them as often. Each side starts
-- with its headquarters vehicle alone (start "mcv"; "full" the base laid as before) and `units` of its starting force,
-- shared.START_FORCE.)
shared.SKIRMISH = {credits = {2500, 5000, 7500, 10000, 15000, 20000}, credits_default = 7500, caps = {100, 150, 200},
  units = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10}, units_default = 4, starts = {"mcv", "full"}, start_default = "mcv",
  speeds = {0.75, 1, 1.25, 1.5}, kinds = {"valley", "plain", "river", "forest", "corners", "city"},
  factions = {"engineer", "grubstake"}, difficulties = {"easy", "normal", "hard"},
  -- (The end: the battlefield at this speed for so many seconds of the game's own, then paused; C&C's.)
  slow = {speed = 0.25, seconds = 0.5}}
-- What the first release ships (the author, 2026-12-05): the campaign's missions stay in the code and the tests, and
-- the mission screen opens the skirmish's setup screen instead (campaign.shown; a test's remote show_campaign brings
-- the mission screen back).
shared.RELEASE = {campaign = false}
shared.PEAK = {min = 20, max = 40}    -- units a side at a mission's peak
shared.MAP = {min = 400, max = 500}   -- tiles a side

-- Speeds, tiles a second. A prototype's movement_speed is tiles a tick: shared.per_tick(shared.SPEED.infantry).
shared.SPEED = {infantry = 4.5, medium_armour = 6, light_vehicle = 10, flier = 12}
function shared.per_tick(tiles_a_second) return tiles_a_second / 60 end

-- Ranges, tiles (Landing Party's). A pair is the band its kind spans.
shared.RANGE = {small_arms = {13, 15}, tank = {16, 18}, turret = 18, laser = 24, railgun = 30}

-- Sight: radii in tiles, read by the sight module (our own fog at tile grain, DESIGN.md): infantry and vehicles 24 (the
-- fog probe's, past every unit's range), scouts 36, the radar 80. Set by Claude, the author leaving balance for later.
shared.SIGHT = {unit = 24, scout = 36, radar = 80, building = 20}
-- The sidebar's minimap (C&C's radar screen): shown while the force has a radar of its own and power enough for it.
-- It draws the engine's chart, on which an enemy out of sight is a twin flagged not-on-map, so it shows what the fog does;
-- every side's units and buildings on it are the radar's own blips, in their side's colour (scripts/blips.lua).
-- EVA's voice: a sound a line (mod/sound/voice/<key>.wav, made by scripts/voice.sh from the locale's eva- lines).
-- Each unit's voice for its answers (tools/voice/voices.json's units, the same map: the pipeline renders a set a voice,
-- mod/sound/ack/<voice>/<kind>-<n>.wav; the trooper's set is mod/sound/ack/<kind>-<n>.wav, every unit's before).
shared.VOICE_OF = {["ert-trooper"] = "trooper", ["ert-rocket-trooper"] = "trooper", ["ert-grenadier"] = "trooper",
  ["ert-engineer"] = "engineer", ["ert-gun-buggy"] = "crew", ["ert-battle-tank"] = "crew",
  ["ert-shotgun-hand"] = "grubstake", ["ert-sapper"] = "grubstake", ["ert-claim-jumper"] = "grubstake",
  ["ert-buggy"] = "grubstake", ["ert-slug-buggy"] = "grubstake", ["ert-ore-truck"] = "grubstake",
  ["ert-scorcher"] = "grubstake", ["ert-dozer"] = "grubstake"}
shared.VOICE = {"complete", "ready", "harvester-idle", "funds", "low", "restored", "attack", "lost", "massing", "radar-on", "radar-off",
  "claim-hello", "claim-camp", "squatters-foreman", "squatters-derrick", "squatters-reinforced", "squatters-saloon",
  "squatters-office", "squatters-answer", "squatters-yours", "paydirt-awake", "paydirt-moved", "pact-hello", "pact-jumpers", "pact-stirring", "pact-a1", "pact-broken", "pact-call-off",
  "derrick-capture", "derrick-captured", "derrick-lost", "pump-online", "derrick-attack", "engineer-attack", "units-attack",
  "structure-lost", "enemy-base", "new-options", "approach-north", "approach-south", "approach-east", "approach-west",
  "upgrade", "strike-ready", "radio-truck", "radio-derrick-lost", "radio-derrick-taken", "radio-fall-back",
  "radio-push", "radio-office", "radio-grudge", "enemy-uplink", "enemy-strike", "radio-uplink", "radio-strike",
  "scout-air", "scout-infantry", "scout-vehicles", "scout-artillery", "favour", "reinforcements",
  "favour-ready", "airstrike-inbound", "artillery-inbound", "recon-inbound", "supplies-inbound", "enemy-airstrike", "enemy-artillery", "enemy-tremor", "enemy-emp", "sabotaged", "drones-away",
  -- (The end, C&C's words: the menu pass, 2026-12-04.)
  "mission-accomplished", "mission-failed"}
-- Grubstake's announcer (the author, 2026-12-04, the foreman's voice, Grubstake's radio voice): its line for each of
-- EVA's that a side's game can say (not the campaign's missions, which are the Engineer's), text in the locale's
-- foreman-<key>, its sound ert-foreman-<key> once rendered (mod/sound/voice/foreman/<key>.wav, listed in
-- mod/sound/voice/foreman/rendered.lua); a line not yet rendered is spoken by EVA's sound under the foreman's words.
-- mission-accomplished and mission-failed are the menu pass's end lines.
shared.FOREMAN = {"complete", "ready", "harvester-idle", "funds", "low", "restored", "attack", "lost", "massing", "radar-on", "radar-off",
  "derrick-capture", "derrick-captured", "derrick-lost", "pump-online", "derrick-attack", "engineer-attack", "units-attack",
  "structure-lost", "enemy-base", "new-options", "approach-north", "approach-south", "approach-east", "approach-west",
  "upgrade", "strike-ready", "enemy-uplink", "enemy-strike", "scout-air", "scout-infantry", "scout-vehicles", "scout-artillery",
  "favour", "reinforcements", "favour-ready", "airstrike-inbound", "artillery-inbound", "recon-inbound", "supplies-inbound",
  "enemy-airstrike", "enemy-artillery", "enemy-tremor", "enemy-emp", "sabotaged", "drones-away",
  "mission-accomplished", "mission-failed"}
-- The units' answers (C&C's acknowledgements): a sound a kind, its lines its variations (the engine picks one), spoken
-- by macOS's Daniel (scripts/voice.sh) to mod/sound/ack/<kind>-<n>.wav; at most one each ACK_GAP seconds a player.
shared.ACKS = {
  select = {"Reporting.", "Ready.", "Awaiting orders.", "Yes, commander?"},
  move = {"Moving out.", "On my way.", "Acknowledged.", "Going."},
  attack = {"Engaging.", "Weapons free.", "Attacking.", "Target sighted."},
}
shared.ACK_GAP = 0.6
shared.MINIMAP = {radars = {["ert-radar"] = true, ["ert-radar-mast"] = true}, half = 225}
-- Its blips (scripts/blips.lua; set by Claude, 2026-12-03): ticks between refreshes, a man's and a car's dot radius in
-- tiles (at the radar's 0.63 px a tile, 2 reads as the engine's own dot), a building's least half side, how far a unit's
-- colour is lifted toward white, a remembered building's dimming.
shared.MINIMAP.blip = {every = 30, unit = 2, car = 2.5, building_min = 1, lift = 0.12, memory = 0.55}
-- What the radar draws itself (its blips) and the engine's chart does not: a side's units and buildings, any faction's.
function shared.on_radar(name)
  return shared.HIDEABLE[name] ~= nil or shared.BUILD[name] ~= nil or shared.SIGHT_OF[name] ~= nil or shared.HEADQUARTERS[name] ~= nil
end
-- The fog (DESIGN.md, Fog of war): tiles a cell, ticks an update, the darkness of seen ground (the author's pick) and
-- of ground never seen, tiles of ramp at its edges, its render layer.
shared.FOG = {cell = 4, every = 20, fog = 0.6, shroud = 0.995, soft = 8, layer = "200",
  half = 256,       -- tiles from the origin the fog covers, until missions bring their own maps
  eye = 10}         -- radar_range, in chunks, of the eye that keeps the engine's chunks live under the fog
-- The commander's view: where it starts, and how far out it may zoom (a distance in tiles; Factorio's
-- ZoomSpecification). zoom: the camera's at a mission's start (the author chose 1.1 of three shot at 0.6, 0.85 and 1.1,
-- 2026-11-28; the wheel still takes it out to `furthest`).
shared.VIEW = {start = {x = 0, y = 0}, furthest = 120, furthest_max = 160, zoom = 1.1}

-- Prices in credits and build times in seconds at full power: the consult's grid. Times run about a second per 20
-- credits (descriptive, not a rule the code applies: the grid's own times are the values).
shared.PRICE = {
  -- The Engineer
  trooper = {cost = 100, time = 8},
  rocket_trooper = {cost = 300, time = 12},
  engineer = {cost = 300, time = 10},     -- (500 to 300 and 15 s to 10, 2026-11-30: used up by a capture now, and in the race for the map with the claim jumper, 250 and 10 s; its 50 more for taking buildings too)
  gun_buggy = {cost = 300, time = 15},
  battle_tank = {cost = 900, time = 45},
  -- (Generator 25 s to 18 and barracks 40 to 32, 2026-12-05, the author's go on the prices table: his first two
  -- buildings took 65 s to Grubstake's shack and bunkhouse's 42.)
  generator = {cost = 300, time = 18},
  barracks = {cost = 500, time = 32},
  vehicle_bay = {cost = 1500, time = 60},
  radar = {cost = 800, time = 40},
  gun_turret = {cost = 500, time = 30},
  wall = {cost = 13, time = 2},       -- a segment of 1 tile (a block of 4 at 50 till 2026-12-05)
  -- Grubstake's units (consult section 3: costs only, no times given)
  shotgun_hand = {cost = 80},
  sapper = {cost = 250},
  buggy = {cost = 250},
  slug_buggy = {cost = 400},
  ore_truck = {cost = 600},
}
-- Set by Claude (2026-11-27, the author leaving balance for later) in line with the grid: a headquarters near C&C's
-- construction yard; Grubstake's buildings cheaper and quicker than the Engineer's of the same slot, its shacks many.
shared.PRICE.command_post = {cost = 3000, time = 90}    -- in the slice it stands at the start; later a command truck's
shared.PRICE.claim_office = {cost = 2500, time = 75}
-- (Shack 12 s to 15 and bunkhouse 30 to 33, 2026-12-05, the author's go with the Engineer's above: the first two
-- buildings 50 s for the Engineer, 48 s for Grubstake.)
shared.PRICE.power_shack = {cost = 150, time = 15}
shared.PRICE.bunkhouse = {cost = 400, time = 33}
shared.PRICE.motor_pool = {cost = 1200, time = 50}
shared.PRICE.refinery = {cost = 1500, time = 60}
shared.PRICE.scrap_cannon = {cost = 600, time = 30}
-- Grubstake's units' times by the grid's rule, about a second per 20 credits.
shared.PRICE.shotgun_hand.time = 5
shared.PRICE.sapper.time = 12
shared.PRICE.buggy.time = 15
shared.PRICE.slug_buggy.time = 20
shared.PRICE.ore_truck.time = 30

-- Every order ends in a stop with this distraction: the unit stands and never wanders (probe density idle: 0.8 tiles off
-- its slot, against 20 for the engine's idle). by_enemy, not by_damage: a unit on a stop by_damage never fired at an
-- enemy standing 10 tiles off that did not fire at it (scenario hold near). It engages what its engine vision sees (its
-- range and a tile), chases at most its max_pursue_distance, and its order takes it back (orders.on_completed).
shared.HOLD_DISTRACTION = "by_enemy"

-- How units share space (docs/reviews/2026-11-28-units-consult.md; probes P1 and P3, scenario jam). separation: the
-- engine's, at these radii (tiles past the unit's own box: StateSteeringSettings), on or off; hull_layer: vehicles on
-- a collision layer of their own (ert-hull), so a vehicle is a body to infantry, and to other vehicles when hull_self.
-- Measured (scenario jam): infantry at 1.0 thins a heap on one point to 6 overlapping pairs of 190 and keeps scenario
-- hold's formation (2.0 shoved it off its slots; 0.3 did nothing); vehicles on their own layer, colliding with each
-- other, stand clear of each other (0 pairs of 120), queue at a 4-tile gap (25 s for 10, none stuck) and go round a
-- squad. Slots for every order do the rest.
shared.BODY = {separation = true, radius = {infantry = 1.0, vehicle = 0.4}, hull_layer = true, hull_self = true}

-- C&C's crush (scripts/crush.lua; the author, 2026-11-28): a crusher under an order (not holding) kills enemy units of
-- armour `infantry` at its front (biters too), checked each `every` ticks: a circle of `radius` tiles centred `ahead`
-- tiles before its middle, along its facing. A crusher told to attack infantry drives at it (orders.lua). The blood and
-- its stain (mod/prototypes/crush.lua) stay `stain_seconds`.
-- The selection panel (the UI consult's item 2): its fixed size at scale 1, its cards' size and columns, its portrait.
shared.UI = {panel = {width = 900, height = 138}, card = 44, card_columns = 12, portrait = 112}
-- A mission's camera pan (missions/beats.lua): the zoom it shows its point at, whatever the player's own (given back
-- after). At the player's zoom the scene read or not by chance, the author's play test, 2026-12-05. At 0.7 a 1920-pixel
-- screen shows 86 tiles across: the field office's compound with its approach.
shared.PAN_ZOOM = 0.7

-- The sidebar's cameos (the UI consult, item 1): 80 by 64, three a row; each unit's picture from Landing Party's icons
-- (landing-party-graphics/graphics/icons/units/<file>.png); a building without one shows its entity icon on the plate.
shared.CAMEO = {width = 80, height = 64, columns = 3, pictures = {
  ["ert-trooper"] = "lp-trooper", ["ert-grenadier"] = "lp-breacher", ["ert-rocket-trooper"] = "lp-rocket-trooper",
  ["ert-engineer"] = "lp-technician", ["ert-gun-buggy"] = "lp-gun-buggy", ["ert-battle-tank"] = "lp-battle-tank",
  ["ert-shotgun-hand"] = "lp-shotgun-hand", ["ert-sapper"] = "lp-grubstake-sapper", ["ert-claim-jumper"] = "lp-grubstake-scavenger",
  ["ert-buggy"] = "lp-grubstake-buggy", ["ert-slug-buggy"] = "lp-grubstake-slug", ["ert-ore-truck"] = "lp-grubstake-hauler",
  ["ert-scorcher"] = "lp-grubstake-scorcher", ["ert-dozer"] = "lp-grubstake-dozer",
  ["ert-flame-trooper"] = "lp-flame-trooper", ["ert-bomb-drone"] = "lp-scavenger"}}

-- Vehicles as the engine's cars, driven by script (scripts/drive.lua; the car model's gate, DESIGN.md: 96% of orders
-- arrived on the Trucks map, gunnery and fog swaps exact). A vehicle named here is a car; any other stays the biter
-- model's unit, and one goes back by its line here. turn: its hull's turn a tick (turns); turret: its turret's.
-- body: whose pictures it wears (vanilla's tank or car, with their turret; own: its roster art, its weapon drawn on
-- its hull, so its gun bears any way it must, as a gunner's).
shared.MOVER = {
  ["ert-battle-tank"] = {kind = "car", body = "tank", turn = 0.008, turret = 0.01},
  ["ert-gun-buggy"] = {kind = "car", body = "car", turn = 0.012, turret = 0.025},
  ["ert-buggy"] = {kind = "car", body = "own", turn = 0.012, turret = 0.03},
  ["ert-slug-buggy"] = {kind = "car", body = "own", turn = 0.012, turret = 0.02},
  ["ert-scorcher"] = {kind = "car", body = "own", turn = 0.007, turret = 0.02},
  ["ert-dozer"] = {kind = "car", body = "own", turn = 0.007, turret = 0.05},
}
-- A warhead's hit, as drawn where an instant shot lands (roster.lua's attacks; scripts/gunnery.lua's).
shared.HIT = {bullet = "explosion-hit", ap = "explosion", he = "grenade-explosion", fire = "explosion", ram = "explosion", laser = "explosion-hit"}

-- Veterancy (the units consult, item 6; Landing Party's, 2026-11-10, with its three C&C ranks and its chevrons): a
-- unit's kills counted by the price of what it killed; Veteran at `at` times its own price, Elite and Heroic at the
-- next. Each rank's damage dealt and taken, as shares, and a heal (a share of its health a second). (Not Landing
-- Party's qualities: their tooltip says "Uncommon", which the author disliked there.)
shared.VETERANCY = {ranks = {{at = 2, dealt = 1.25, taken = 0.8}, {at = 4, dealt = 1.5, taken = 0.65, heal = 0.01},
  {at = 8, dealt = 1.75, taken = 0.5, heal = 0.02}}}

-- (The author, of the first film. So a man goes under it before its body meets his: `lead` tiles past the hull's front
-- edge, a circle of `radius`; the tank rolls on, coasting `coast` of its speed a tick when its target is gone, and its
-- tracks smear blood behind it for `trail` ticks, a smear each `trail_every`.)
shared.CRUSH = {crushers = {["ert-battle-tank"] = true, ["ert-scorcher"] = true, ["ert-dozer"] = true},
  every = 2, lead = 0.7, radius = 0.85, stain_seconds = 45, coast = 0.94, trail = 50, trail_every = 7}
-- Infantry scattering from a crusher (scripts/scatter.lua; the author, 2026-12-04): a man crushed, his side's men
-- within `radius` tiles of the crusher run `min` to `max` tiles away from it, once a crusher each `every` seconds, and
-- take their order back after `back` seconds (the AI's orders to them refused till then). (Set by Claude, 2026-12-04.)
-- (In its path: AHEAD tiles along its heading, LANE either side; a dash of MIN to MAX tiles at his own speed in walks
-- of LEG tiles, BACK seconds at most.)
shared.SCATTER = {ahead = 6, lane = 2, min = 1.5, max = 2, leg = 0.5, every = 3, back = 1.2}

shared.LOW_POWER_TIME = 2
-- (The tabs low power does not slow: what keeps a base going, the author, 2026-12-05.)
shared.FULL_SPEED_TABS = {structures = true, defenses = true}
-- A building sold returns this share of its price (by its health); repaired, it mends `rate` of its health a second,
-- full health costing `cost` of its price (C&C's sidebar: sell and repair).
shared.REPAIR = {sell = 0.5, rate = 0.02, cost = 0.5}
-- The pull-back loop (Phase C; the mechanics consult's item 4): near a building of its side that trains its kind (one
-- that opens its tab: barracks and bunkhouse, vehicle bay and motor pool), a unit mends. Vehicles 3% a second, a whole
-- hull a quarter of its price; infantry 2% a second, free. (Set by Claude, 2026-11-28, from the consult.)
shared.MEND = {radius = 8, vehicles = {rate = 0.03, cost = 0.25}, infantry = {rate = 0.02, cost = 0}}
             -- build times multiply by this under low power
shared.POWER = {generator = 10, power_shack = 4}
-- What the sidebar builds (scripts/production.lua): its price (a key of shared.PRICE), its tab, what must stand first
-- (C&C's tree, kept short), the power it supplies or draws (set by Claude, 2026-11-27, against a generator's 10), and the tab it opens. The command post is not bought in the
-- slice: a mission starts with it. Tabs: one a kind of producer, as C&C's sidebar has.
shared.TABS = {"structures", "defenses", "infantry", "vehicles"}
-- The tabs that build buildings: one at a time each, held ready until placed. Defences have a tab of their own, as in
-- C&C's later sidebars, so a wall or a turret never holds up the base (the author, 2026-11-28).
shared.STRUCTURE_TABS = {structures = true, defenses = true}
-- Build speed a tab: a build time divides by it (the author, 2026-11-28).
shared.BUILD_SPEED = {structures = 1.5, defenses = 1.5, infantry = 1.25, vehicles = 1.25}
-- A unit tab trains as many of its queue at once as it has producers, up to MAX (Generals' factories, the author's pick
-- 2026-11-29: two barracks had shared one faster queue, Red Alert 2's, and nothing showed it). Structures one at a
-- time.
shared.PRODUCERS = {max = 3}
-- Each side builds its own faction's (a key of shared.BUILD's `faction`; the Engineer's by default): set per force by a
-- mission or a test (scripts/production.lua).
shared.BUILD = {
  ["ert-command-post"] = {price = "command_post", opens = "structures", also_opens = "defenses"},
  ["ert-generator"] = {price = "generator", tab = "structures", needs = {"ert-command-post"}, supply = shared.POWER.generator},
  ["ert-barracks"] = {price = "barracks", tab = "structures", needs = {"ert-generator"}, draw = 5, opens = "infantry"},
  ["ert-gun-turret"] = {price = "gun_turret", tab = "defenses", needs = {"ert-barracks"}},
  -- A wall is bought as a block of 2 by 2 (the consult's segment of 4 tiles), placed as one.
  ["ert-wall"] = {price = "wall", tab = "defenses", needs = {"ert-command-post"}},
  ["ert-vehicle-bay"] = {price = "vehicle_bay", tab = "structures", needs = {"ert-barracks"}, draw = 8, opens = "vehicles"},
  ["ert-rocket-trooper"] = {price = "rocket_trooper", tab = "infantry", needs = {"ert-barracks"}},
  ["ert-gun-buggy"] = {price = "gun_buggy", tab = "vehicles", needs = {"ert-vehicle-bay"}},
  ["ert-battle-tank"] = {price = "battle_tank", tab = "vehicles", needs = {"ert-vehicle-bay"}},
  -- Grubstake: shacks many and cheap, its draw spread over them.
  ["ert-claim-office"] = {faction = "grubstake", price = "claim_office", opens = "structures", also_opens = "defenses"},
  ["ert-power-shack"] = {faction = "grubstake", price = "power_shack", tab = "structures", needs = {"ert-claim-office"},
    supply = shared.POWER.power_shack},
  ["ert-bunkhouse"] = {faction = "grubstake", price = "bunkhouse", tab = "structures", needs = {"ert-power-shack"}, draw = 2,
    opens = "infantry"},
  ["ert-refinery"] = {faction = "grubstake", price = "refinery", tab = "structures", needs = {"ert-power-shack"}, draw = 3},
  -- (After its refinery, as C&C's war factory: with the bunkhouse needed first, the AI's order put the motor pool before
  -- one and it waited for good, scenario ai.)
  ["ert-motor-pool"] = {faction = "grubstake", price = "motor_pool", tab = "structures", needs = {"ert-refinery"}, draw = 4,
    opens = "vehicles"},
  ["ert-scrap-cannon"] = {faction = "grubstake", price = "scrap_cannon", tab = "defenses", needs = {"ert-bunkhouse"}, draw = 2},
  ["ert-shotgun-hand"] = {faction = "grubstake", price = "shotgun_hand", tab = "infantry", needs = {"ert-bunkhouse"}},
  ["ert-buggy"] = {faction = "grubstake", price = "buggy", tab = "vehicles", needs = {"ert-motor-pool"}},
  ["ert-slug-buggy"] = {faction = "grubstake", price = "slug_buggy", tab = "vehicles", needs = {"ert-motor-pool"}},
  ["ert-ore-truck"] = {faction = "grubstake", price = "ore_truck", tab = "vehicles", needs = {"ert-motor-pool", "ert-refinery"}},
  ["ert-trooper"] = {price = "trooper", tab = "infantry", needs = {"ert-barracks"}},
  ["ert-engineer"] = {price = "engineer", tab = "infantry", needs = {"ert-barracks"}},
}
-- Units queued a tab at most (C&C's five); a structure tab builds one at a time and holds it ready until placed.
shared.QUEUE_MAX = 5
-- A structure stands within this many tiles of one of its force's buildings (not a turret or a wall: C&C's rule, so a
-- base cannot creep across the map by its defences).
shared.BUILD_REACH = 6
shared.NOT_ANCHORS = {["ert-gun-turret"] = true, ["ert-wall"] = true, ["ert-scrap-cannon"] = true}
-- Turrets that go dark under their side's low power (base.lua).
shared.POWERED_TURRETS = {["ert-scrap-cannon"] = true}
-- Where a unit comes out of its producer: tiles south of its centre.
shared.EXIT = 3

-- Economy.
-- (Back to 6, the pump 10, a load 250, 2026-11-30, the author. Cut to two thirds while the AI floated; with its
-- governor spending what it earns, the cut left the Engineer's AI at 19 to 51 supply, its fights small.)
shared.DERRICK = {income = 6, respawn = 60}
-- A paying site's pay shown over it to its holder's side (scripts/derricks.lua; the author, 2026-12-04): each `every`
-- seconds, "+N" for what it paid in them, rising `rise` tiles from `height` above it over `life` ticks and fading,
-- gold.
shared.PAY_TEXT = {every = 3, height = 2.2, rise = 1.2, life = 80, scale = 2.2, colour = {1, 0.8, 0.2}}
-- What an engineer captures (Phase B, B4; the maps consult's "tech buildings"): each kind's entity, its pay a second
-- (a derrick 6; the oil works three derricks' worth), an observation post's sight (its holder sees 56 round it), a
-- repair yard's mending (its holder's vehicles within radius gain hp a second). (Set by Claude, 2026-11-28.)
shared.CAPTURABLE = {
  derrick = {entity = "ert-derrick", income = shared.DERRICK.income, ai_worth = 1},
  works = {entity = "ert-oil-works", income = 3 * shared.DERRICK.income, ai_worth = 3},
  outpost = {entity = "ert-outpost", income = 0, sight = "outpost", ai_worth = 0.8},
  yard = {entity = "ert-repair-yard", income = 0, repair = {radius = 12, hp = 10}, ai_worth = 0.7},
}
-- A blocker's name (data-final-fixes.lua, scripts/blockers.lua): this and its obstacle's.
shared.BLOCKER_PREFIX = "ert-block-"
-- Base buildings a mission places neutral, destructible, for engineers to take: a blocker each laid over them by the
-- mission (blockers.add), their own collision left as in any base (data-final-fixes.lua). Squatter's Rights' office.
shared.BLOCKED_BUILDINGS = {"ert-barracks", "ert-generator"}
-- Team colour (scripts/teamcolour.lua; DESIGN.md, Team colour): eight, Red Alert 2's way; a faction's default in the
-- campaign; a side whose colour another has takes the next free one (a mirror match, co-op, allies).
shared.TEAM = {
  order = {"blue", "red", "yellow", "green", "orange", "purple", "teal", "pink"},
  colours = {blue = {r = 0.18, g = 0.36, b = 0.86}, red = {r = 0.82, g = 0.14, b = 0.1}, yellow = {r = 0.9, g = 0.76, b = 0.12},
    green = {r = 0.2, g = 0.66, b = 0.22}, orange = {r = 0.95, g = 0.48, b = 0.08}, purple = {r = 0.55, g = 0.22, b = 0.78},
    teal = {r = 0.1, g = 0.66, b = 0.66}, pink = {r = 0.92, g = 0.42, b = 0.66}},
  default = {engineer = "blue", grubstake = "red"},
}
-- The road kit (scripts/roads.lua, tools/road_kit.py): its styles, its cell (a piece's side) in tiles, its pieces,
-- its render layer (over the tiles, under the decoratives, trees and everything standing).
-- The ground's decals (scripts/decals.lua, tools/decal_kit.py): flat marks on the decals layer, under the roads. Each
-- kind's side in tiles and its variants.
shared.DECALS = {size = {oil = 4, scorch = 6, mud = 6}, variants = 3, layer = "decals"}
-- (2026-12-04: street a city's asphalt, kerbed, its crosswalks; cobble the old town's. Asphalt a country road's, its
-- gravel shoulder: kerbed, it read urban in a field, the city map's shots.)
shared.ROADS = {styles = {"dirt", "gravel", "asphalt", "street", "cobble"}, cell = 4,
  pieces = {"end", "straight", "corner", "tee", "cross", "chord", "bend-a", "bend-a-m", "bend-b", "bend-b-m", "walk"},
  only = {walk = {street = true}},
  -- (A chord and bend-b draw past their cell, the corner north-west of it: their side in tiles.)
  size = {chord = 7, ["bend-b"] = 7, ["bend-b-m"] = 7}, layer = "above-tiles",
  -- Transitions drawn (a straight, the first style west, the second east; the other way round is it turned), and a fade
  -- a style (a straight running out east over what is under it).
  trans = {{"dirt", "gravel"}, {"gravel", "asphalt"}, {"dirt", "asphalt"}, {"asphalt", "street"}, {"gravel", "street"},
    {"street", "cobble"}},
  -- Each piece drawn in each orientation it can stand in (tools/road_kit.py: lit by one sun, its ground world-aligned,
  -- so never turned in the game): a straight's two, a crossing's one, the rest four; a bend's mirror images as well.
  orients = {["end"] = 4, straight = 2, corner = 4, tee = 4, cross = 1, chord = 4, ["bend-a"] = 4, ["bend-a-m"] = 4,
    ["bend-b"] = 4, ["bend-b-m"] = 4, fade = 4, walk = 4}}
shared.CAPTURE_SITE = {}
for kind, c in pairs(shared.CAPTURABLE) do shared.CAPTURE_SITE[c.entity] = kind end
shared.SIGHT.outpost = 56
-- High ground (Phase B, B7, step one; the maps consult's 2.3): a seer standing on a plateau or a mesa sees this much
-- farther. (Set by Claude, 2026-11-28; the consult's 6.)
-- And it shoots 2 farther at a target below it that its side sees (the author's pick, 2026-11-28; at 3 the defender on
-- its plateau outranged every wave up its ramp and the AI won 2 of 7 decided, match.sh's ten seeds).
shared.HIGH_GROUND = {sight = 6, range = 2}
-- Powers on a clock (Phase C; the mechanics consult's item 5). (The radar's scan cut, 2026-12-03: the radar only opens
-- the minimap, C&C's.)
shared.POWERS = {
  -- The orbital strike (the item's second power): an uplink charges it in 4 minutes, paused under low power; a click
  -- rings the point for 6 s to every side that sees it, then five shells fall within 7 tiles, 600 HE each over 3.
  strike = {charge = 240, ring = 6, shells = 5, spread = 7, damage = 600, radius = 3, gap = 12}}

-- A headquarters' pay, credits a second, to every side with one standing: a floor under a side that has lost its
-- derricks. (Without it the scripted Engineer's derrick pay was 0 from minute 7 in all five matches, its bank at 0 or
-- 1 to the end: the morning consult, 2026-11-28.)
shared.HQ_INCOME = 2        -- credits a second while held; seconds before a destroyed one is back
-- An engineer captures a derrick (or, later, an enemy structure) by standing within `reach` tiles of it for `time`
-- seconds, and is not used up (the consult's opening has one standing by its derrick after the capture). Set by Claude,
-- 2026-11-27; the consult left it open.
-- (held_time: a derrick another side holds takes longer, and its holder is warned: the mechanics consult's item 1.)
-- (consumed: the capturer is used up by a capture, since 2026-11-30.)
shared.CAPTURE = {time = 3, held_time = 10, reach = 3, consumed = true}
-- (A derrick's pump, 600 for 10 a second not 6, was cut 2026-12-05: the author.) (A held derrick anchored any defence
-- within 3 of it, 2026-11-28 to 2026-12-05; now every defence is in a base's reach alone: the author.)
shared.CAPTURERS = {["ert-engineer"] = true}
-- Units with no weapon worth the name: they never engage (their orders' distraction is none), and a right-click on an
-- enemy moves them instead of sending them at it.
shared.UNARMED = {["ert-engineer"] = true, ["ert-ore-truck"] = true}
shared.DERRICKS_A_MAP = {min = 6, max = 10}
-- Credits a trip, seconds a trip (the trip's length is the map's). (At 700 two trucks gave Grubstake 1,400 a minute over its
-- derricks, 1.65 times the scripted Engineer's earnings by minute 4, and it won 5 of 5 by minute 14, match.sh; at 500
-- the two sides' start and earnings are even by minute 4, and the trucks are still what to kill. With the headquarters'
-- pay, the siege from minute 10 and the AI's defence mended, 500 gave it 5 of 5; 400 gave it 3 of 5, 350 with a start
-- of 2,500 none: match.sh beside a copy, ERT_VARIANT.)
-- (250 since the ore fields, 2026-11-30: a home field's round was 20 s, all filling and unloading, and 400 a load gave a
-- harvester 1,200 a minute, three derricks'; the cap at minute 6, the mirror match's seed 11.)
shared.TRUCK = {pays = 250, trip = 90}
-- The harvester's round (scripts/trucks.lua): seconds standing on ore for a full load and unloading at its refinery's
-- dock, the ore a full load takes from the field, and how far from its refinery it looks for ore (search). Tiles:
-- under, ore within it of its middle is ore it stands on; clear, no ore within it of a dock is harvested (no harvester
-- fills and unloads in one place, the play test of 2026-12-05); dock_r, at its dock within it; approach, it asks for
-- the dock within it of it (else waits at a queue spot); field, the tiles round the spot it was sent to or last filled
-- at that it works; busy, the tiles each harvester bound for a refinery adds to that refinery's distance (a free one
-- first). Seconds: resume, a harvester taken off its round and left standing goes back to work after it (C&C's); hold,
-- a dock not reached within it of taking it is let go, its harvester to the back of the queue.
-- (Fill 24 and unload 6 since the ore fields: with the pay above, about 430 a minute from a home field, a harvester's
-- price back in two minutes; half that from a far field without a refinery by it. Fill 20 since the round drives
-- between ore and dock, 2026-12-05: at 24 one harvester by a home field made 450 a minute where the old round made 500,
-- and the Engineer's AI's four in scenario outposts 11,750 where they had made 15,500; at 20, 550 and 14,500.) (clear:
-- no ore taken within it of a dock, nor within lane of its approach. A harvester counts as docked within dock_r of the
-- dock and reaches ore within under of itself, so clear is their sum: docked, it is never on ore it may take. It was 8,
-- a ring of ore lost round every refinery, the author, 2026-12-05; at 3 it filled at its dock, scenario harvestpark.)
shared.HARVEST = {fill = 20, unload = 6, load = 700, search = 250, under = 2.5, lane = 2, dock_r = 2.5, approach = 14,
  field = 12, busy = 25, resume = 8, hold = 25}
shared.HARVEST.clear = shared.HARVEST.dock_r + shared.HARVEST.under
-- The ore's kinds (prototypes/ore.lua, ore.lua): gold ore, and a rich field's gems, a load of which pays ORE_VALUE times a
-- load of ore (Red Alert's, double). Each its tint, its map colour, a gem its glow.
shared.ORE_NAME = "ert-ore"
shared.GEMS = {"ert-gem-ruby", "ert-gem-sapphire", "ert-gem-emerald"}
shared.ORE_VALUE = {["ert-ore"] = 1, ["ert-gem-ruby"] = 2, ["ert-gem-sapphire"] = 2, ["ert-gem-emerald"] = 2}
shared.ORE_LOOK = {
  ["ert-ore"] = {sheet = "__nauvis-command__/graphics/ore/ore.png", map = {r = 0.85, g = 0.68, b = 0.2}},
  ["ert-gem-ruby"] = {sheet = "__nauvis-command__/graphics/ore/gem-ruby.png", tint = {r = 1, g = 0.28, b = 0.34}, map = {r = 0.8, g = 0.2, b = 0.3}},
  ["ert-gem-sapphire"] = {sheet = "__nauvis-command__/graphics/ore/gem-sapphire.png", tint = {r = 0.42, g = 0.55, b = 1}, map = {r = 0.25, g = 0.4, b = 0.9}},
  ["ert-gem-emerald"] = {sheet = "__nauvis-command__/graphics/ore/gem-emerald.png", tint = {r = 0.35, g = 1, b = 0.5}, map = {r = 0.2, g = 0.75, b = 0.35}},
}
shared.HARVESTERS = {["ert-ore-truck"] = true}
-- Ore fields (scripts/ore.lua; the author, 2026-11-30): each kind's size in tiles a side and ore a tile. A home field
-- by each base runs out in about 40 loads; the far field by a lane holds three times that; the rich pair in the lanes
-- more. reach: a refinery stands within this many tiles of any field (base.can_place), a side's expansion.
shared.ORE = {home = {size = 5, amount = 1200}, far = {size = 6, amount = 3000}, rich = {size = 7, amount = 4000}, reach = 10}
shared.START_CREDITS = {min = 3000, max = 5000}
shared.PEAK_INCOME = 2000                          -- credits a minute, at most, at a mission's peak

-- The opponent's AI.
shared.AI = {
  cell = 16,                 -- tiles a belief cell
  unseen_half_life = 60,     -- seconds: a unit count halves for each this long unseen
  scout_every = 90,          -- seconds
  wave_share = 0.6,          -- of the income since the last wave
  wave_cap = 40,             -- units (25 to 40 with the cap of 150, 2026-11-30)
  retreat_at = 0.4,          -- of a wave's value lost
  home_guard = 0.25,         -- of the army
  counter_share = 0.25,      -- of a buy against what killed it last
  reaction = {min = 3, max = 8},   -- seconds, set by personality and difficulty
  rebuild_wait = 30,         -- seconds before a lost building is rebuilt (at full price)
  first_attack = {min = 3, max = 5},   -- minutes: the regression's bound
  wave_every = {min = 3, max = 4},     -- minutes
}

-- Every prototype that can hide from the player in fog (data-final-fixes.lua makes each a twin, `<name>-hid`), and
-- the sight class of everything that sees (a key of shared.SIGHT).
shared.TWIN_SUFFIX = "-hid"
shared.HIDEABLE = {["ert-trooper"] = "unit", ["ert-engineer"] = "unit", ["ert-rocket-trooper"] = "unit",
  ["ert-gun-buggy"] = "unit", ["ert-battle-tank"] = "unit",
  ["ert-shotgun-hand"] = "unit", ["ert-buggy"] = "unit", ["ert-slug-buggy"] = "unit", ["ert-ore-truck"] = "unit",
  ["ert-claim-office"] = "building", ["ert-power-shack"] = "building", ["ert-bunkhouse"] = "building",
  ["ert-motor-pool"] = "building", ["ert-refinery"] = "building", ["ert-scrap-cannon"] = "building"}
shared.SIGHT_OF = {["ert-trooper"] = "unit", ["ert-engineer"] = "unit", ["ert-rocket-trooper"] = "unit",
  ["ert-gun-buggy"] = "scout", ["ert-battle-tank"] = "unit", ["ert-command-post"] = "building",
  ["ert-generator"] = "building", ["ert-barracks"] = "building", ["ert-vehicle-bay"] = "building", ["ert-gun-turret"] = "unit",
  ["ert-shotgun-hand"] = "unit", ["ert-buggy"] = "scout", ["ert-slug-buggy"] = "unit", ["ert-ore-truck"] = "unit",
  ["ert-claim-office"] = "building", ["ert-power-shack"] = "building", ["ert-bunkhouse"] = "building",
  ["ert-motor-pool"] = "building", ["ert-refinery"] = "building", ["ert-scrap-cannon"] = "unit"}

-- The AI's plan, base and composition (scripts/ai/*; set by Claude, 2026-11-27, to be tuned headless).
-- Counter classes (DESIGN.md, Factions): small arms beat air, splash beats small arms and swarms, armour beats splash,
-- anti-armour beats armour.
shared.CLASS = {["ert-trooper"] = "small_arms", ["ert-engineer"] = "none", ["ert-rocket-trooper"] = "anti_armour",
  ["ert-gun-buggy"] = "small_arms", ["ert-battle-tank"] = "armour", ["ert-shotgun-hand"] = "small_arms",
  ["ert-buggy"] = "small_arms", ["ert-slug-buggy"] = "anti_armour", ["ert-ore-truck"] = "none"}
shared.BEATS = {small_arms = "air", splash = "small_arms", armour = "splash", anti_armour = "armour"}
-- Each faction's plans: its build order of structures (the economy layer's first rules) and its base mix of units.
shared.AI_PLANS = {
  grubstake = {
    economy = {
      -- (Its income first: refinery, motor pool and so its trucks before the bunkhouse. With the bunkhouse first, 3,000
      -- ran out before the motor pool and it never earned again: scenario ai.)
      -- (The bunkhouse second on the bare start's 7,500, 2026-12-05: last, it stood at 2:04; Boom held 4,480 at minute 2
      -- with its three shotgun hands and no claim jumper to buy, 1 site at minute 2 and 2 at minute 3 to a Rush's 4 and
      -- 6, earned less than the Rush by minute 7 (10,400 to 14,300) and won 2 of 13, both seatings. Second, 3 sites at
      -- minute 2 and 5 at minute 3; won 8 of 13. On a lean start, under shared.AI.lean_start, the old order: with the
      -- bunkhouse first, scenario ai's 5,000 had no motor pool and no scout by minute 4.)
      order = {"ert-power-shack", "ert-bunkhouse", "ert-refinery", "ert-power-shack", "ert-motor-pool", "ert-power-shack",
        "ert-scrap-cannon", "ert-power-shack", "ert-scrap-cannon", "ert-scrap-cannon", "ert-radar-mast"},
      lean_order = {"ert-power-shack", "ert-refinery", "ert-power-shack", "ert-motor-pool", "ert-bunkhouse", "ert-power-shack",
        "ert-scrap-cannon", "ert-power-shack", "ert-scrap-cannon", "ert-scrap-cannon", "ert-radar-mast"},
      -- (The radar mast: without it the scorcher and the dozer, 15% of its mix and what its siege asks for, could never
      -- be bought; none came in any match. The morning consult, 2026-11-28. Last: after its first cannon its first wave
      -- came at 5.5 minutes, scenario ai, the design wanting 3 to 5.)
      trucks = 2,                -- ore trucks kept, a refinery's worth
      mix = {["ert-shotgun-hand"] = 0.45, ["ert-buggy"] = 0.35, ["ert-slug-buggy"] = 0.2},
      scout = "ert-buggy", hunter = "ert-buggy",
    },
    -- A camp (mission 1): no economy, no waves, no scout; it defends its home, and the mission's events send its units.
    camp = {order = {}, trucks = 0, mix = {}, scout = "ert-buggy", hunter = "ert-buggy", passive = true},
  },
}
-- The base planner's template (layer 3): slots by name, in tiles from the headquarters, +x toward the enemy (turned to
-- face it), +y to its right. Power behind, production to the sides, defences in front. A slot the ground blocks is
-- dropped, not moved: each faction's base looks the same on every map.
shared.AI_TEMPLATES = {
  grubstake = {
    ["ert-power-shack"] = {{-9, -6}, {-9, 0}, {-9, 6}, {-14, -6}, {-14, 0}, {-14, 6}, {-19, -6}, {-19, 0}, {-19, 6}},
    -- (The motor pool 14 north, the second bunkhouse at -7,15 and the masts at 16: the claim office's roof rises 9 tiles
    -- north of its middle, the mast's 7, the second bunkhouse's 5; at -9, 13, 12 and 18 each roof stood over the ground
    -- of the building behind it, the scenario fullbase, 2026-12-05.)
    ["ert-bunkhouse"] = {{0, 9}, {-7, 15}},
    ["ert-motor-pool"] = {{0, -14}},
    ["ert-scrap-cannon"] = {{8, -6}, {8, 6}, {10, 0}, {6, -12}, {6, 12}},
    -- (With no slot it was built, sold back for want of one and bought again, round and round: scenario ai.)
    -- ((-5, 18) first was out of reach with one bunkhouse, its anchor's second slot: dropped, scenario ai, once the
    -- build speed brought the mast before the four-minute check.)
    ["ert-radar-mast"] = {{-14, 16}, {-20, 16}},
  },
}
-- A personality (layer 5): how often it scouts, when a wave turns back, how slow it is to react, its rally.
shared.AI_PERSONALITY = {scout_every = shared.AI.scout_every, retreat_at = shared.AI.retreat_at, reaction = 5,
  rally = 30, hunt_reach = 60, wave_min = 4,
  -- The final push (military.lua): when its army reaches this share of the cap, or after so many waves; it ends at a
  -- quarter of what it sent. Its harassment's order (DESIGN.md: derricks, then generators to darken lasers, then
  -- production) from this wave on.
  push_share = 0.8, push_after = 4, push_end = 0.25, harass_from = 3}
-- What a wave prefers, past its harassment's first waves (credits taken off a target's score: higher, likelier).
shared.AI_PREFER = {["ert-generator"] = 400, ["ert-barracks"] = 250, ["ert-vehicle-bay"] = 250, ["ert-power-shack"] = 300,
  ["ert-bunkhouse"] = 250, ["ert-motor-pool"] = 250}
-- What a final push goes for: the enemy's headquarters.
shared.HEADQUARTERS = {["ert-command-post"] = true, ["ert-claim-office"] = true}

-- The rosters (docs/reviews/2026-11-28-prototype-consult.md, section 3; set 2026-11-28, tuned by the arena).
-- Warheads against armours, C&C's device: the share of a hit that lands, written into every prototype's resistances
-- (prototypes/roster.lua), no flat decrease anywhere.
shared.WARHEAD = {
  bullet = {infantry = 1.00, light = 0.45, heavy = 0.08, structure = 0.30},
  ap     = {infantry = 0.30, light = 0.70, heavy = 1.00, structure = 0.60},
  he     = {infantry = 1.00, light = 0.60, heavy = 0.30, structure = 1.00},
  -- (Fire light 0.60 to 0.30, 2026-11-30: the flame trooper beat every Grubstake vehicle at equal spend and the Engineer's
  -- own gun buggy, the scorcher every light hull; a flamer is the infantry's answer, not the vehicles'.)
  fire   = {infantry = 1.00, light = 0.30, heavy = 0.05, structure = 0.50},
  laser  = {infantry = 1.00, light = 1.00, heavy = 0.80, structure = 0.20},
  ram    = {infantry = 0.50, light = 0.60, heavy = 0.40, structure = 1.00},
  -- (Toxin, Grubstake's toxin cloud, a favour: men choke, hulls and walls hardly; 2026-12-03.)
  toxin  = {infantry = 1.00, light = 0.10, heavy = 0.05, structure = 0.00},
  -- (Napalm, Grubstake's napalm drums, a favour: fire's shares but buildings scorched, not burnt down, 2026-12-04: its
  -- strip lays dozens of overlapping fires, so a share of 0.08 still took 45% off a headquarters under it; at 0.02 a
  -- tenth. At fire's 0.50 its overlapping fires took the Engineer's headquarters in about 15 of the AI's 17 lost
  -- matches; the author.)
  napalm = {infantry = 1.00, light = 0.30, heavy = 0.05, structure = 0.02},
}
-- A unit's or building's numbers: health, armour, its attack (warhead, damage, splash radius, cooldown s, range,
-- count of pellets; `structures` more to buildings in its splash), speed in tiles a second, the engine's vision and
-- pursuit where they differ from range and a tile. (Cost and time: shared.PRICE.)
shared.STATS = {
  ["ert-trooper"] = {health = 120, armour = "infantry", warhead = "bullet", damage = 8, cooldown = 0.33, range = 12, speed = 4.5},
  ["ert-grenadier"] = {health = 110, armour = "infantry", warhead = "he", damage = 40, splash = 2.5, cooldown = 2, range = 11, speed = 4.5},
  ["ert-rocket-trooper"] = {health = 110, armour = "infantry", warhead = "ap", damage = 120, cooldown = 2.5, range = 18, speed = 4.5, projectile = true},
  ["ert-engineer"] = {health = 80, armour = "infantry", speed = 5.4},   -- (4.95 to 5.4, the claim jumper's, 2026-11-30)
  ["ert-gun-buggy"] = {health = 300, armour = "light", warhead = "bullet", damage = 10, cooldown = 0.13, range = 12, speed = 10},
  ["ert-battle-tank"] = {health = 900, armour = "heavy", warhead = "ap", damage = 90, cooldown = 3, range = 17, speed = 6, projectile = true,
    blast = {warhead = "he", damage = 25, radius = 2}},
  ["ert-shotgun-hand"] = {health = 110, armour = "infantry", warhead = "bullet", damage = 8, pellets = 4, cooldown = 1.07, range = 10,
    speed = 5.4, vision = 16, pursue = 12},
  ["ert-sapper"] = {health = 90, armour = "infantry", warhead = "he", damage = 40, splash = 3, structures = 120, cooldown = 3, range = 9, speed = 4.5},
  ["ert-claim-jumper"] = {health = 70, armour = "infantry", speed = 5.4},
  -- (Damage 9 to 10, 2026-11-30: even with the gun buggy a credit; at 9 the gun buggy kept 73% of its worth beating it.)
  ["ert-buggy"] = {health = 240, armour = "light", warhead = "bullet", damage = 10, cooldown = 0.13, range = 12, speed = 11},
  ["ert-slug-buggy"] = {health = 220, armour = "light", warhead = "ap", damage = 90, cooldown = 1.5, range = 16, speed = 9},
  ["ert-ore-truck"] = {health = 500, armour = "light", speed = 6.6},
  -- (650, the arena's: at the consult's 500 rocket troopers took it with 83% left, an edge it named.)
  ["ert-scorcher"] = {health = 650, armour = "heavy", warhead = "fire", damage = 18, splash = 2.5, cooldown = 0.2, range = 8, speed = 6},
  -- (Its blade sweeps 1.5 tiles round what it rams, and 1,100 health, the arena's: a ram of one target at the consult's
  -- 1,000 never pinned infantry down, and lost to troopers and hands by 74 and 82%, to the tank by 73.)
  ["ert-dozer"] = {health = 1100, armour = "heavy", warhead = "ram", damage = 150, splash = 1.5, cooldown = 1.5, range = 1.5, speed = 5},
  -- Structures.
  -- (3,000 to 5,000, 2026-11-30, the claim office with it: the author; half the mirror games were over by minute 13.)
  ["ert-command-post"] = {health = 5000, armour = "structure"},
  ["ert-generator"] = {health = 500, armour = "structure"},
  ["ert-barracks"] = {health = 1000, armour = "structure"},
  ["ert-vehicle-bay"] = {health = 1500, armour = "structure"},
  ["ert-radar"] = {health = 600, armour = "structure"},
  ["ert-gun-turret"] = {health = 600, armour = "structure", warhead = "bullet", damage = 8, cooldown = 0.1, range = 18},
  ["ert-wall"] = {health = 350, armour = "structure"},
  ["ert-claim-office"] = {health = 5000, armour = "structure"},
  ["ert-power-shack"] = {health = 300, armour = "structure"},
  ["ert-refinery"] = {health = 1500, armour = "structure"},
  ["ert-bunkhouse"] = {health = 800, armour = "structure"},
  ["ert-motor-pool"] = {health = 1200, armour = "structure"},
  ["ert-radar-mast"] = {health = 500, armour = "structure"},
  -- (Damage 16 to 26 and range 16 to 18, 2026-11-30: 24 a second against the gun turret's 80 for 100 more, outranged by
  -- the rocket trooper; Grubstake's defences destroyed 155 a game for 3,170 spent, the mirror match.)
  ["ert-scrap-cannon"] = {health = 500, armour = "structure", warhead = "he", damage = 26, splash = 2, cooldown = 0.67, range = 18},
  ["ert-derrick"] = {health = 400, armour = "structure"},
  ["ert-oil-works"] = {health = 800, armour = "structure"}, ["ert-outpost"] = {health = 500, armour = "structure"},
  ["ert-repair-yard"] = {health = 700, armour = "structure"},
}
for _, name in ipairs({"grenadier", "sapper", "claim_jumper", "scorcher", "dozer", "radar_mast", "tesla_coil"}) do
  shared.PRICE[name] = shared.PRICE[name] or {}
end
shared.PRICE.grenadier = {cost = 200, time = 10}
shared.PRICE.sapper = {cost = 250, time = 12}
shared.PRICE.claim_jumper = {cost = 250, time = 10}   -- (300 to 250, 2026-11-30: used up by a capture now)
shared.PRICE.scorcher = {cost = 800, time = 40}
shared.PRICE.dozer = {cost = 1000, time = 45}
shared.PRICE.radar_mast = {cost = 500, time = 25}
shared.PRICE.tesla_coil = {cost = 1000, time = 40}
-- (At 90 credits it beat the trooper by 0.35 in the arena, the consult wanting them within 0.30; at 100 and 7 a pellet
-- it lost by 0.42; at 100 and 8, lost by 0.30, and the dozer beats it, 0.22.)
shared.PRICE.shotgun_hand = {cost = 100, time = 5}
shared.PRICE.slug_buggy = {cost = 450, time = 20}
shared.BUILD["ert-grenadier"] = {price = "grenadier", tab = "infantry", needs = {"ert-barracks"}}
shared.BUILD["ert-radar"] = {price = "radar", tab = "structures", needs = {"ert-barracks"}, draw = 6}
shared.BUILD["ert-tesla-coil"] = {price = "tesla_coil", tab = "defenses", needs = {"ert-radar"}, draw = 6}
shared.BUILD["ert-wall"].needs = {"ert-barracks"}
shared.BUILD["ert-sapper"] = {faction = "grubstake", price = "sapper", tab = "infantry", needs = {"ert-bunkhouse"}}
shared.BUILD["ert-claim-jumper"] = {faction = "grubstake", price = "claim_jumper", tab = "infantry", needs = {"ert-bunkhouse"}}
shared.BUILD["ert-radar-mast"] = {faction = "grubstake", price = "radar_mast", tab = "structures", needs = {"ert-bunkhouse"}, draw = 2}
shared.BUILD["ert-scorcher"] = {faction = "grubstake", price = "scorcher", tab = "vehicles", needs = {"ert-motor-pool", "ert-radar-mast"}}
shared.BUILD["ert-dozer"] = {faction = "grubstake", price = "dozer", tab = "vehicles", needs = {"ert-motor-pool", "ert-radar-mast"}}
shared.POWERED_TURRETS["ert-tesla-coil"] = true
shared.NOT_ANCHORS["ert-tesla-coil"] = true
for name, kind in pairs({["ert-grenadier"] = "unit", ["ert-sapper"] = "unit", ["ert-claim-jumper"] = "unit", ["ert-scorcher"] = "unit",
    ["ert-dozer"] = "unit", ["ert-radar-mast"] = "building"}) do shared.HIDEABLE[name] = kind end
for name, s in pairs({["ert-grenadier"] = "unit", ["ert-sapper"] = "unit", ["ert-claim-jumper"] = "unit", ["ert-scorcher"] = "unit",
    ["ert-dozer"] = "unit", ["ert-radar"] = "radar", ["ert-radar-mast"] = "radar", ["ert-tesla-coil"] = "unit"}) do shared.SIGHT_OF[name] = s end
shared.CLASS["ert-grenadier"], shared.CLASS["ert-sapper"], shared.CLASS["ert-scorcher"] = "splash", "splash", "splash"

-- Mission 3's wild (prototypes/wild.lua, scripts/wild.lua). The biter: 150 health, infantry armour, a 20 bullet bite
-- every 0.5 s, 7 tiles a second (the consult's). A nest keeps `guard` biters on a ring `ring` tiles out, one more each
-- `grow` seconds, and its biters guard `reach` tiles round it.
shared.STATS["ert-biter"] = {health = 150, armour = "infantry", warhead = "bullet", damage = 20, cooldown = 0.5, range = 1,
  speed = 7, vision = 16, pursue = 24}
shared.STATS["ert-nest"] = {health = 1500, armour = "structure"}
shared.STATS["ert-antenna"] = {health = 800, armour = "structure"}
shared.WILD = {guard = 6, ring = 16, grow = 20, reach = 40}
shared.HIDEABLE["ert-biter"], shared.HIDEABLE["ert-nest"], shared.HIDEABLE["ert-antenna"] = "unit", "building", "building"
-- (A car's twin is a car's: data-final-fixes.lua.)
for name, m in pairs(shared.MOVER) do if shared.HIDEABLE[name] and m.kind == "car" then shared.HIDEABLE[name] = "car" end end
shared.SIGHT_OF["ert-biter"], shared.SIGHT_OF["ert-nest"], shared.SIGHT_OF["ert-antenna"] = "unit", "building", "building"
shared.CLASS["ert-dozer"], shared.CLASS["ert-claim-jumper"] = "armour", "none"
shared.BEATS = {small_arms = {"anti_armour"}, splash = {"small_arms"}, armour = {"splash", "small_arms"}, anti_armour = {"armour"}}
-- Who captures what: the engineer derricks (kept) and enemy buildings (used up, not turrets or headquarters); the claim
-- jumper derricks alone.
shared.CAPTURERS = {["ert-engineer"] = true, ["ert-claim-jumper"] = true}
shared.TAKES_BUILDINGS = {["ert-engineer"] = true}
shared.CAPTURE.building_time = 5
shared.UNARMED["ert-claim-jumper"] = true
shared.AI_PLANS.grubstake.economy.mix = {["ert-shotgun-hand"] = 0.35, ["ert-buggy"] = 0.2, ["ert-slug-buggy"] = 0.2,
  ["ert-sapper"] = 0.1, ["ert-scorcher"] = 0.15}
-- Grubstake's three openings (Phase C; the mechanics consult's item 3), one drawn from the seed by a slice's start
-- (brain.start's plan "draw"), each showing from outside. Boom: the economy plan (its refinery and trucks first). Rush: two
-- bunkhouses first, a first wave of 6 or more between 2 and 3.5 minutes, its motor pool late. Wheels: the motor pool
-- first, a yard of buggies, four hunters reaching 90 tiles. (Set by Claude, 2026-11-28.)
-- (Boom keeps two trucks: with a third it won 2 of 5 on match.sh's seeds, with two 3 of 5, the games as before.)
shared.AI_PLANS.grubstake.rush = {
  order = {"ert-power-shack", "ert-bunkhouse", "ert-power-shack", "ert-bunkhouse", "ert-refinery", "ert-power-shack",
    "ert-motor-pool", "ert-scrap-cannon", "ert-power-shack", "ert-scrap-cannon", "ert-radar-mast"},
  trucks = 2, mix = {["ert-shotgun-hand"] = 0.65, ["ert-sapper"] = 0.1, ["ert-buggy"] = 0.15, ["ert-rpg-trooper"] = 0.1},
  scout = "ert-buggy", hunter = "ert-buggy", first_attack = {min = 2, max = 3.5}, wave_min = 6, escort = 1,
}
shared.AI_PLANS.grubstake.wheels = {
  -- (Its bunkhouse second, as Boom's, 2026-12-06: fifth, it stood at 2:12 and Wheels had no claim jumper till then, 1
  -- site at minute 2 to the Engineer's 3, 800 a minute to his 1,700, 2,600 unspent; it lost 15 of 20 decided in the
  -- grid. On a lean start the old order, as Boom's.)
  order = {"ert-power-shack", "ert-bunkhouse", "ert-refinery", "ert-motor-pool", "ert-power-shack", "ert-power-shack",
    "ert-scrap-cannon", "ert-power-shack", "ert-scrap-cannon", "ert-radar-mast"},
  lean_order = {"ert-power-shack", "ert-refinery", "ert-motor-pool", "ert-power-shack", "ert-bunkhouse", "ert-power-shack",
    "ert-scrap-cannon", "ert-power-shack", "ert-scrap-cannon", "ert-radar-mast"},
  trucks = 2, mix = {["ert-buggy"] = 0.45, ["ert-slug-buggy"] = 0.3, ["ert-shotgun-hand"] = 0.15, ["ert-scorcher"] = 0.1},
  scout = "ert-buggy", hunter = "ert-buggy", hunters = 4, hunt_reach = 90,
}
-- Grubstake's air (DESIGN.md's Factions: its drone shed; Landing Party's fliers, 2026-10-23: "Grubstake is a more
-- scrappy opponent ... kamikaze drones"): the scrap drone (Landing Party's harrier: weak, cheap, a machine gun) and the
-- bomb drone (its scavenger: it dives on what it attacks and bursts, dying in it). On a layer of their own (walls,
-- cliffs and water do not stop them). What shoots up: bullets and rockets (small arms beat air); the rest is ground only,
-- its hits passing under a flier (Landing Party's air rule). (Set by Claude, 2026-11-28, after Landing Party's numbers.)
-- (Its own warhead, the balance night: on HE three drones, 1,350 credits, took a 1,000 barracks; a unit's hunter.)
shared.WARHEAD.bomb = {infantry = 1.00, light = 0.80, heavy = 0.50, structure = 0.40}
shared.STATS["ert-bomb-drone"] = {health = 60, armour = "light", warhead = "bomb", damage = 200, splash = 2.5, cooldown = 0.5, range = 1.5, speed = 18}
-- (The scrap drone, a gun drone, was cut: the author, 2026-11-29, chose suicide drones only for Grubstake's air.)
shared.AIR = {["ert-bomb-drone"] = true}
shared.GROUND_ONLY = {["ert-battle-tank"] = true, ["ert-grenadier"] = true, ["ert-sapper"] = true, ["ert-scorcher"] = true,
  ["ert-dozer"] = true, ["ert-slug-buggy"] = true, ["ert-scrap-cannon"] = true, ["ert-bomb-drone"] = true}
shared.PRICE.bomb_drone = {cost = 450, time = 18}
shared.PRICE.drone_shed = {cost = 1000, time = 40}
shared.BUILD["ert-bomb-drone"] = {faction = "grubstake", price = "bomb_drone", tab = "air", needs = {"ert-drone-shed"}}
shared.BUILD["ert-drone-shed"] = {faction = "grubstake", price = "drone_shed", tab = "structures", needs = {"ert-motor-pool"}, draw = 3, opens = "air"}
shared.STATS["ert-drone-shed"] = {health = 700, armour = "structure"}
shared.CLASS["ert-bomb-drone"] = "splash"
shared.SIGHT_OF["ert-bomb-drone"] = "unit"
shared.SIGHT_OF["ert-drone-shed"] = "building"
shared.HIDEABLE["ert-bomb-drone"], shared.HIDEABLE["ert-drone-shed"] = "unit", "building"
-- (Its tab before the upgrades on the sidebar.)
table.insert(shared.TABS, #shared.TABS + 1, "air")
shared.AI_TEMPLATES.grubstake["ert-drone-shed"] = {{-12, -15}}   -- (-10 stood under the shacks' roofs, 2026-12-05)
-- (The raider's opening alone builds a shed, last, with a shack before it: fourth in its order it had one buggy at 4
-- minutes, and in Boom's it cost its power and its first wave, scenarios plans and ai.)
shared.AI_PLANS.grubstake.wheels.mix["ert-bomb-drone"] = 0.2
table.insert(shared.AI_PLANS.grubstake.wheels.order, "ert-power-shack")
table.insert(shared.AI_PLANS.grubstake.wheels.order, "ert-drone-shed")
-- Cheap defences (DESIGN.md's Factions): Grubstake's shotgun nest (short and heavy, its answer to infantry at the door)
-- and fences (its walls, cheaper and weaker); the Engineer's gate (a wall its own units pass). (Set by Claude,
-- 2026-11-28.) (Range 13 from 10, 2026-12-04: the trooper's 12 outranged it, troopers stopping 11.5 off and shooting it
-- unanswered, the trailer's siege; the author.)
shared.STATS["ert-shotgun-nest"] = {health = 450, armour = "structure", warhead = "bullet", damage = 8, pellets = 5, cooldown = 1.0, range = 13}
shared.STATS["ert-fence"] = {health = 220, armour = "structure"}
shared.STATS["ert-gate"] = {health = 350, armour = "structure"}
shared.PRICE.shotgun_nest = {cost = 350, time = 20}
shared.PRICE.fence = {cost = 8, time = 2}      -- a segment of 1 tile (a block of 4 at 30 till 2026-12-05)
shared.PRICE.gate = {cost = 100, time = 4}
shared.BUILD["ert-shotgun-nest"] = {faction = "grubstake", price = "shotgun_nest", tab = "defenses", needs = {"ert-bunkhouse"}}
shared.BUILD["ert-fence"] = {faction = "grubstake", price = "fence", tab = "defenses", needs = {"ert-claim-office"}}
shared.BUILD["ert-gate"] = {price = "gate", tab = "defenses", needs = {"ert-command-post"}}
for _, n in ipairs({"ert-shotgun-nest", "ert-fence", "ert-gate"}) do shared.NOT_ANCHORS[n] = true end
-- Walls laid as a line (the author, 2026-12-03): one bought, the player keeps its ghost and lays segment after segment,
-- clicked or dragged, each past the first its price from the balance at once, till the cursor is cleared (Esc, Q) or
-- the credits run out. (Set by Claude, 2026-12-03.) Since 2026-12-05 (the author's): a segment is one tile, its price a
-- quarter of the old block's; the line is dragged with ert-wall-tool and previewed before it is laid
-- (scripts/walls.lua); and a wall or fence goes only in a base's reach, never by a refinery or a derrick alone (the
-- author).
shared.WALL_LINE = {["ert-wall"] = true, ["ert-fence"] = true}
shared.SIGHT_OF["ert-shotgun-nest"] = "unit"
shared.HIDEABLE["ert-shotgun-nest"] = "building"
shared.CLASS["ert-shotgun-nest"] = "small_arms"
-- (The AI's: a nest by its door in Boom and Rush, after its first cannon; its slots by the base's front. Not in Wheels,
-- the thin base: there it cost three raiders at 4 minutes, scenario plans.)
shared.AI_TEMPLATES.grubstake["ert-shotgun-nest"] = {{11, -3}, {11, 3}}
for _, plan in ipairs({"economy", "rush"}) do
  local o = shared.AI_PLANS.grubstake[plan].order
  for i, n in ipairs(o) do if n == "ert-scrap-cannon" then table.insert(o, i + 1, "ert-shotgun-nest"); break end end
end
-- The Engineer's flame trooper (DESIGN.md's Factions, one of its "later" three): fire, short, splashing a little; strong
-- against infantry and good against buildings; ground only; the counter Grubstake's Asbestos answers. (Set by Claude,
-- 2026-11-29, by the scorcher's numbers, lighter.)
shared.STATS["ert-flame-trooper"] = {health = 170, armour = "infantry", warhead = "fire", damage = 13, splash = 2, cooldown = 0.25, range = 8, speed = 4.2}
shared.PRICE.flame_trooper = {cost = 200, time = 10}
shared.BUILD["ert-flame-trooper"] = {price = "flame_trooper", tab = "infantry", needs = {"ert-barracks", "ert-radar"}}
shared.CLASS["ert-flame-trooper"] = "splash"
shared.SIGHT_OF["ert-flame-trooper"] = "unit"
shared.HIDEABLE["ert-flame-trooper"] = "unit"
shared.GROUND_ONLY["ert-flame-trooper"] = true
shared.VOICE_OF["ert-flame-trooper"] = "trooper"
-- Grubstake's scrapyard (DESIGN.md's Factions: miners, thieves, trucks; its identity as scavengers): within its reach,
-- one wreck at a time is hauled off for credits, each `every` seconds: a vehicle's wreck 40, a hulk of the map's 150.
-- Fights near its base pay it, and the map's hulk fields are worth holding. (Set by Claude, 2026-11-29.)
shared.SCRAPYARD = {reach = 30, every = 6, wreck = 40, hulk = 150, wrecks = {["car-remnants"] = true, ["tank-remnants"] = true}}
shared.PRICE.scrapyard = {cost = 800, time = 30}
shared.BUILD["ert-scrapyard"] = {faction = "grubstake", price = "scrapyard", tab = "structures", needs = {"ert-refinery", "ert-radar-mast"}, draw = 1}
-- (The dozer, Grubstake's heaviest, at tier three with the scrapyard.)
shared.BUILD["ert-dozer"].needs = {"ert-motor-pool", "ert-scrapyard"}
shared.STATS["ert-scrapyard"] = {health = 700, armour = "structure"}
shared.SIGHT_OF["ert-scrapyard"] = "building"
shared.HIDEABLE["ert-scrapyard"] = "building"
shared.AI_TEMPLATES.grubstake["ert-scrapyard"] = {{-16, 0}}
-- The Engineer's command truck (DESIGN.md's Factions, one of its "later" three; C&C's MCV): an unarmed armoured truck
-- that deploys (ALT + D) where it stands into a forward post, an anchor for building as any of its buildings is: its
-- way to expand. (Set by Claude, 2026-11-29.)
shared.STATS["ert-command-truck"] = {health = 900, armour = "heavy", speed = 5}
shared.PRICE.command_truck = {cost = 2000, time = 40}
shared.BUILD["ert-command-truck"] = {price = "command_truck", tab = "vehicles", needs = {"ert-vehicle-bay", "ert-radar"}}
shared.MOVER["ert-command-truck"] = {kind = "car", body = "own", turn = 0.007, turret = 0.01}
shared.UNARMED["ert-command-truck"] = true
shared.CLASS["ert-command-truck"] = "none"
shared.SIGHT_OF["ert-command-truck"] = "unit"
shared.HIDEABLE["ert-command-truck"] = "car"
shared.VOICE_OF["ert-command-truck"] = "crew"
shared.PRICE.forward_post = {cost = 0, time = 0}
shared.BUILD["ert-forward-post"] = {price = "forward_post"}
shared.STATS["ert-forward-post"] = {health = 1500, armour = "structure"}
shared.SIGHT_OF["ert-forward-post"] = "building"
shared.HIDEABLE["ert-forward-post"] = "building"
-- Grubstake's answer (the author, 2026-11-30): the prospector's wagon, cheaper and weaker than the command truck, that
-- unpacks into a tent camp, an anchor of a shorter reach. It expands often and loses camps cheaply; the Engineer seldom
-- and solidly. (Set by Claude; its art a stand-in, the hauler and Landing Party's depot.)
shared.STATS["ert-prospector-wagon"] = {health = 450, armour = "light", speed = 6.2}
shared.PRICE.prospector_wagon = {cost = 1000, time = 25}
shared.BUILD["ert-prospector-wagon"] = {faction = "grubstake", price = "prospector_wagon", tab = "vehicles", needs = {"ert-motor-pool", "ert-radar-mast"}}
shared.UNARMED["ert-prospector-wagon"] = true
shared.CLASS["ert-prospector-wagon"] = "none"
shared.SIGHT_OF["ert-prospector-wagon"] = "unit"
shared.HIDEABLE["ert-prospector-wagon"] = "unit"
shared.VOICE_OF["ert-prospector-wagon"] = "grubstake"
shared.PRICE.tent_camp = {cost = 0, time = 0}
shared.BUILD["ert-tent-camp"] = {faction = "grubstake", price = "tent_camp"}
shared.STATS["ert-tent-camp"] = {health = 700, armour = "structure"}
shared.SIGHT_OF["ert-tent-camp"] = "building"
shared.HIDEABLE["ert-tent-camp"] = "building"
-- What deploys into what (command.deploy_one, ALT + D), and an anchor's own reach where it is not shared.BUILD_REACH.
shared.DEPLOYS = {["ert-command-truck"] = "ert-forward-post", ["ert-prospector-wagon"] = "ert-tent-camp"}
shared.ANCHOR_REACH = {["ert-tent-camp"] = 4}
-- A side's headquarters vehicle (C&C's MCV): a skirmish starts with it undeployed, and it deploys into its faction's
-- headquarters, not its outpost, while its side has no headquarters standing (deploy.into; the author, 2026-12-05,
-- RA2's start). Grubstake's is its prospector's wagon, its claim office then. One undeployed keeps its side in the game
-- (slice.result), as RA2's MCV does.
shared.HQ_VEHICLE = {engineer = "ert-command-truck", grubstake = "ert-prospector-wagon"}
shared.DEPLOYS_HQ = {["ert-command-truck"] = "ert-command-post", ["ert-prospector-wagon"] = "ert-claim-office"}
-- A skirmish's starting force (the setup's "Starting units", 0 to 10): the first n of its faction's list. Basic infantry
-- first, its capturer fourth, light vehicles from the fifth (RA2's starting units were basic infantry and light
-- vehicles). Ten are worth 1,800 for the Engineer and 1,600 for Grubstake; the default four 600 and 550.
shared.START_FORCE = {
  engineer = {"ert-trooper", "ert-trooper", "ert-trooper", "ert-engineer", "ert-gun-buggy", "ert-trooper",
    "ert-rocket-trooper", "ert-trooper", "ert-gun-buggy", "ert-trooper"},
  grubstake = {"ert-shotgun-hand", "ert-shotgun-hand", "ert-shotgun-hand", "ert-claim-jumper", "ert-buggy",
    "ert-shotgun-hand", "ert-rpg-trooper", "ert-shotgun-hand", "ert-buggy", "ert-shotgun-hand"},
}
shared.AI_DRAW = {grubstake = {"economy", "rush", "wheels"}}

-- Upgrades (Phase C, the third tier; the mechanics consult's item 2 and the author's, 2026-11-28): bought from the
-- upgrades tab, once each, finished with no placing (production.lua); their effects in one place,
-- scripts/modifiers.lua. Tiered lines, three levels each, a level after the one before it, dearer and slower: infantry
-- and vehicle weapons (damage dealt, per level) and armour (damage taken, per level). And each side's three uniques,
-- each the answer to a thing scouted. The Engineer's at the workshop: Sabot rounds (its AP warhead +25%), Flak vests
-- (infantry take 25% less from HE and fire), Toolkits (an engineer mends vehicles and buildings within 3 tiles, 3% a
-- second). Grubstake's at its radar mast (Landing Party's tree): Hand-loads (its bullets +20%), Scrap plating (its
-- vehicles take 25% less from bullets), Asbestos (all its units take 30% less from fire). (Set by Claude, 2026-11-28,
-- to be tuned.)
-- The percentage lines (+10% dealt or 8% less taken a level, three levels, four lines) are cut: the author, 2026-11-29,
-- on the roster consult. Upgrades are to change what a unit does and show it (Generals'); the uniques below stay until
-- those replace them.
shared.UPGRADE_LINES = {}
-- What an upgrade changes is what a unit does, and it shows (Generals' way; the roster decisions, 2026-11-29: the
-- percentage lines and the uniques that were percentages too, Sabot, Flak vests, Hand-loads, Scrap plating and
-- Asbestos, went). `kinds`: the units it marks (insignia.lua).
--   capacitors: the tesla line's lightning jumps once more (gunnery.chain).
--   toolkits: engineers mend vehicles and buildings by them (upkeep.lua).
--   horde: troopers and rocket troopers with `count` of their kind within `radius` deal `dealt` more, a mark over each
--     (China's horde bonus; upkeep.lua, modifiers.lua).
--   junk_repair: Grubstake's vehicles mend `rate` of their health a second (upkeep.lua).
--   ram_bumpers: its buggies crush infantry as tanks do (crush.lua).
shared.UPGRADE_UNIQUES = {
  engineer = {
    capacitors = {chain_jumps = 1, kinds = {["ert-tesla-tank"] = true}, cost = 1200, time = 45, icon = "electric-energy-acumulators"},
    toolkits = {mend = {radius = 3, rate = 0.03}, cost = 800, time = 30, icon = "repair-pack"},
    horde = {horde = {radius = 6, count = 5, dealt = 0.25}, kinds = {["ert-trooper"] = true, ["ert-rocket-trooper"] = true},
      cost = 1000, time = 40, icon = "military"},
  },
  grubstake = {
    junk_repair = {self_mend = 0.005, cost = 900, time = 35, icon = "toolbelt"},
    ram_bumpers = {kinds = {["ert-buggy"] = true, ["ert-slug-buggy"] = true, ["ert-quad-cannon"] = true}, cost = 800, time = 30,
      icon = "automobilism"},
  },
}
-- Where each side buys them: the Engineer's workshop, Grubstake's radar mast.
shared.UPGRADE_AT = {engineer = "ert-workshop", grubstake = "ert-radar-mast"}
-- Each becomes a sidebar item: ert-up-<faction>-<key>[-<level>], its price, its building, the level before it.
shared.UPGRADE = {}
shared.ITEM_TABS = {upgrades = true}
shared.TABS[#shared.TABS + 1] = "upgrades"
for faction, at in pairs(shared.UPGRADE_AT) do
  for key, l in pairs(shared.UPGRADE_LINES) do
    for n = 1, 3 do
      local name = "ert-up-" .. faction .. "-" .. key .. "-" .. n
      shared.PRICE[name] = {cost = l.costs[n], time = l.times[n]}
      shared.BUILD[name] = {faction = faction ~= "engineer" and faction or nil, price = name, tab = "upgrades", needs = {at},
        after = n > 1 and ("ert-up-" .. faction .. "-" .. key .. "-" .. (n - 1)) or nil, picture = "ert-up-" .. l.icon}
      shared.UPGRADE[name] = {line = key, level = n, faction = faction, class = l.class, dealt = l.dealt, taken = l.taken,
        label = {"ert.up-" .. key, n}}
    end
  end
  for key, u in pairs(shared.UPGRADE_UNIQUES[faction]) do
    local name = "ert-up-" .. faction .. "-" .. key
    shared.PRICE[name] = {cost = u.cost, time = u.time}
    shared.BUILD[name] = {faction = faction ~= "engineer" and faction or nil, price = name, tab = "upgrades", needs = {at},
      picture = "ert-up-" .. u.icon}
    shared.UPGRADE[name] = {unique = key, faction = faction, class = u.class, warheads = u.warheads, dealt = u.dealt,
      taken = u.taken, mend = u.mend, chain_jumps = u.chain_jumps, horde = u.horde, self_mend = u.self_mend, kinds = u.kinds,
      label = {"ert.up-" .. key}}
  end
end
-- The workshop (the Engineer's third tier): Landing Party's muster yard. Grubstake's radar mast opens its upgrades.
shared.PRICE.workshop = {cost = 2000, time = 60}
shared.BUILD["ert-workshop"] = {price = "workshop", tab = "structures", needs = {"ert-radar", "ert-vehicle-bay"}, draw = 8, opens = "upgrades"}
shared.STATS["ert-workshop"] = {health = 1200, armour = "structure"}
shared.SIGHT_OF["ert-workshop"] = "building"
shared.BUILD["ert-radar-mast"].opens = "upgrades"
-- The uplink (the orbital strike's, shared.POWERS.strike).
shared.PRICE.uplink = {cost = 2500, time = 60}
shared.BUILD["ert-uplink"] = {price = "uplink", tab = "structures", needs = {"ert-workshop"}, draw = 10}
shared.STATS["ert-uplink"] = {health = 1000, armour = "structure"}
shared.SIGHT_OF["ert-uplink"] = "building"
-- The roboport (the Engineer's unique building, DESIGN.md's Factions): its side's structures within ROBOPORT.radius of
-- it mend ROBOPORT.rate of their health a second, free. Slow: a base's patience, not a fight's repair. (Set by Claude,
-- 2026-11-28.)
shared.ROBOPORT = {radius = 24, rate = 0.006}
shared.PRICE.roboport = {cost = 1200, time = 45}
shared.BUILD["ert-roboport"] = {price = "roboport", tab = "structures", needs = {"ert-radar"}, draw = 5}
shared.STATS["ert-roboport"] = {health = 900, armour = "structure"}
shared.SIGHT_OF["ert-roboport"] = "building"
-- Grubstake's upgrades, in the order its AI buys them once its build order is done and 1,800 are spare (economy.lua);
-- Scrap plating first when what it sees of the enemy is mostly bullets, Asbestos first against fire.
shared.AI_UPGRADES = {grubstake = {"junk_repair", "ram_bumpers"}}
-- An item's name for the player: an upgrade's label, else its entity's (the sidebar, the cards).
function shared.item_name(name)
  local u = shared.UPGRADE[name]
  if u then return u.label end
  return prototypes.entity[name].localised_name
end
-- The grudge: the derrick it last lost is worth this much less defence to its next waves' choice, two waves running.
shared.AI.grudge = {bonus = 250, waves = 2}

-- Grubstake's uplink (the fun consult's item 1, "Grubstake's clock"; the author's go, 2026-11-29): its own orbital
-- strike, on a slower charge than the Engineer's, and public: when one is put down every enemy is warned and sees it a
-- moment (its fog keeps it), and the countdown stands on the enemy's powers row. The AI builds one from minute
-- AI.uplink.from, its order done and AI.uplink.spare banked, and strikes where it believes most of the enemy's worth
-- stands. Paused under low power, as the Engineer's: kill it, strike it or cut its power. (Set by Claude, from the
-- consult's numbers.)
shared.PRICE.gs_uplink = {cost = 2500, time = 60}
-- (Tier three: the scrapyard, Grubstake's Black Market.)
shared.BUILD["ert-gs-uplink"] = {faction = "grubstake", price = "gs_uplink", tab = "structures", needs = {"ert-radar-mast", "ert-scrapyard"}, draw = 10}
shared.STATS["ert-gs-uplink"] = {health = 1000, armour = "structure"}
shared.SIGHT_OF["ert-gs-uplink"] = "building"
shared.HIDEABLE["ert-gs-uplink"] = "building"
shared.AI_TEMPLATES.grubstake["ert-gs-uplink"] = {{-22, -12}, {-22, 12}, {-24, 0}}
-- Each uplink's charge, seconds: a side's strike charges at its fastest uplink's.
-- Each side's top weapon (the roster decisions, 2026-11-29: one a side, the orbital strike kept for Kessler-Hayashi).
-- Its building (the entity names kept from the uplinks) charges it; the strike's clock, ring and fall as before, the
-- shells its own (powers.lua by `WEAPON_OF`). The Engineer's missile silo: one nuclear missile, a long warning, a great
-- blast. Grubstake's rocket battery: a storm of nine dirty rockets, each leaving a poison cloud (GLA's SCUD Storm).
shared.POWERS.nuke = {charge = 360, ring = 10, shells = 1, spread = 0, damage = 1600, radius = 9, gap = 1}
shared.POWERS.storm = {charge = 300, ring = 6, shells = 9, spread = 9, damage = 320, radius = 3, gap = 10}
shared.WEAPON_OF = {["ert-uplink"] = "nuke", ["ert-gs-uplink"] = "storm"}
shared.UPLINKS = {["ert-uplink"] = shared.POWERS.nuke.charge, ["ert-gs-uplink"] = shared.POWERS.storm.charge}
shared.AI.uplink = {from = 10, spare = 2500, worth = 900}
-- Its third tier (AI_FACTION's tier3, the Engineer's workshop, Grubstake's scrapyard) not before minute `from`, with
-- credits spare and its order done (economy.lua). (With credits spare alone, Boom's start of 5,000 bought the 2,000
-- workshop at 1:39 to 2:02 in every game, twenty mirror games, 2026-12-04.)
shared.AI.tier3 = {from = 8}
-- A start under this many credits at its first look is lean (6,500: its first building already drawing on the 7,500):
-- a plan's lean_order where it has one (Grubstake's Boom: the bare start's 7,500 puts its bunkhouse second; the setup's
-- 5,000, "the lean game", and scenario ai's its refinery and motor pool first).
shared.AI.lean_start = 6500

-- Grubstake's mortar buggy (the fun consult's item 4, the mechanics consult's named and unbuilt; the author): it
-- outranges a turret (26 against a gun turret's 18) and lobs a shell at where its target stood, 2 s in the air; it
-- fires only after standing still `setup` seconds, and never within `min_range`. Counterplay: go round and kill it, or
-- move out from under the shell. Landing Party's Grubstake buggy with its flak module for a body (a stand-in: Landing
-- Party has no mortar buggy). The AI buys it as a building-breaker when it believes a third of the enemy's worth is in
-- defences (economy.lua), three at most. (Set by Claude, the consult's numbers; its speed 8 after the quarter's rise.)
shared.PRICE.mortar_buggy = {cost = 500, time = 20}
shared.STATS["ert-mortar-buggy"] = {health = 220, armour = "light", warhead = "he", damage = 120, splash = 2.5, cooldown = 4,
  range = 26, min_range = 8, setup = 4, flight = 2, lob = true, speed = 6.4}
shared.BUILD["ert-mortar-buggy"] = {faction = "grubstake", price = "mortar_buggy", tab = "vehicles", needs = {"ert-motor-pool", "ert-radar-mast"}}
shared.MOVER["ert-mortar-buggy"] = {kind = "car", body = "own", turn = 0.012, turret = 0.03}
shared.CLASS["ert-mortar-buggy"] = "splash"
shared.SIGHT_OF["ert-mortar-buggy"] = "unit"
shared.HIDEABLE["ert-mortar-buggy"] = "car"
shared.GROUND_ONLY["ert-mortar-buggy"] = true
shared.VOICE_OF["ert-mortar-buggy"] = "grubstake"
shared.CAMEO.pictures["ert-mortar-buggy"] = "lp-grubstake-howitzer-truck"
shared.AI.mortars = {max = 3, lean = 0.3}
-- Its building-breakers' lean against defences (economy.pick): each kind's, while it has under `max` of it.
-- (Three at most: the lean came back each time its sappers died, 37 bought in one game. At 0.15 it no longer led its
-- buys against a turret line, scenario turrets, and the match was no better.)
shared.AI.breakers = {max = 3, lean = 0.4}
-- Its buys near the cap (economy.pick): from `from` of the cap, the dearer kinds, by their price over `price`.
shared.AI.dear = {from = 0.6, price = 300}
-- Floating (military.lua): at `supply` of the cap with `bank` in hand, waves go whole and pushes go every `every`
-- minutes whatever the defence believed.
shared.AI.float = {every = 2}
-- More factories (economy.lua; the author, 2026-11-30, one of each all game): under `below` of the cap, with its income
-- of the last two minutes past what its producers' lines spend (`rate` credits a minute a line, about a line's own at
-- its mix's prices), another producer, the tab with fewer lines first, PRODUCERS.max a tab at most, one a minute at
-- most.
shared.AI.factories = {rate = {infantry = 1200, vehicles = 1000, air = 1200}, gap = 60, past = 0.8}
-- The governor's float (economy.lua; the author, a Fable consult's shape): its credits in hand, less what it holds
-- back, over what its producers' lines spend a second, in seconds of production. Floating from `on` seconds (and `bank`
-- in hand) until under `off`: the one figure its economy and its military read. (Today's floating rule read supply too,
-- and the first costly push turned it off with 18,000 still in hand.)
shared.AI.governor = {on = 90, off = 30, bank = 2000}
-- Scars (military.lua): its losses at a place believed as defence there, times `weight`, within `reach` tiles,
-- halving each `half_life` seconds.
shared.AI.scars = {weight = 1.5, reach = 25, half_life = 180}
-- Its later waves' least: its plan's wave_min, one more every `every` minutes of the game, `most` at most.
shared.AI.wave_grow = {every = 4, most = 12}
-- An army under this supply is thin: its units come before its order's reserve, its savings and its spare defences.
shared.AI.army_floor = 12
-- Alarmed (economy.lua): the enemy's believed army past `ratio` times its own and worth `least`: men before buildings.
shared.AI.alarm = {ratio = 1.5, calm = 1.2, least = 1500}

-- Favours (the author, 2026-12-03: the promotions replaced by a branching tree for all factions; Generals' generals'
-- points, the trees agreed that day). A side's kills, priced as veterancy prices them, raise its rank at each of RANKS
-- credits killed (rank 1 at the start); each rank gives a point, and a point buys one favour of its faction's tree, a
-- tier open from TIER_RANK. Bought, an active favour stands on the favours bar on its own clock (EVERY seconds), ready
-- at once; a passive one works for the rest of the game. (Numbers set by Claude, 2026-12-03.)
shared.FAVOURS = {ranks = {0, 1000, 2500, 5000, 8000}, tier_rank = {1, 3, 5},
  -- Each faction's tree, tier by tier.
  of = {engineer = {{"flyover", "supply", "repair"}, {"airlift", "emp", "smoke", "mines", "march", "gunrun"}, {"barrage", "battlefield"}},
    grubstake = {{"technical", "ambush", "moonshine"}, {"napalm", "toxin", "sabotage", "drones"}, {"drill", "cavein", "battlefield"}}},
  -- Built so far (the rest show in the tree, not for sale yet).
  built = {flyover = true, supply = true, repair = true, airlift = true, emp = true, smoke = true, mines = true, march = true,
    gunrun = true, barrage = true, battlefield = true, technical = true, ambush = true, moonshine = true, napalm = true,
    toxin = true, sabotage = true, drones = true, drill = true, cavein = true},
  -- Its icon (a placeholder from the base game until each has its own).
  icon = {flyover = "__base__/graphics/icons/radar.png", supply = "__base__/graphics/icons/wooden-chest.png",
    repair = "__base__/graphics/icons/repair-pack.png", airlift = "__base__/graphics/icons/heavy-armor.png",
    emp = "__base__/graphics/icons/discharge-defense-equipment.png", smoke = "__base__/graphics/icons/distractor-capsule.png",
    mines = "__base__/graphics/icons/land-mine.png", march = "__base__/graphics/icons/exoskeleton-equipment.png",
    gunrun = "__base__/graphics/icons/uranium-rounds-magazine.png", barrage = "__base__/graphics/icons/artillery-shell.png",
    battlefield = "__base__/graphics/icons/power-armor-mk2.png", technical = "__base__/graphics/icons/car.png",
    ambush = "__base__/graphics/icons/light-armor.png", moonshine = "__base__/graphics/icons/fluid/barreling/barrel-empty.png",
    napalm = "__base__/graphics/icons/flamethrower-ammo.png", toxin = "__base__/graphics/icons/poison-capsule.png",
    sabotage = "__base__/graphics/icons/explosives.png", drones = "__base__/graphics/icons/defender.png",
    drill = "__base__/graphics/icons/submachine-gun.png", cavein = "__base__/graphics/icons/cliff-explosives.png"},
  -- Recon flyover: a recon jet across the whole map along the line chosen, from the map's edge behind the point to the
  -- edge ahead, at SPEED tiles a second (the author, 2026-12-03); each STEP tiles of its path seen RADIUS round for
  -- LAST seconds after it passes. (BEFORE and PAST: the transports' approach and leaving round their point.)
  flyover = {every = 90, before = 40, past = 40, speed = 30, step = 8, radius = 10, last = 12},
  -- Supply drop: CRATES crates of WORTH credits fall round a point its side sees (the first unit of any side takes one).
  supply = {every = 180, crates = 3, worth = 250, lasts = 60},
  -- Field repair: its side's units and buildings within RADIUS mend SHARE of their health over OVER seconds.
  repair = {every = 180, radius = 12, share = 0.4, over = 10},
  -- Airlift: these land at a point its side sees, inside the cap, holding there.
  airlift = {every = 210, units = {{"ert-trooper", 4}, {"ert-rocket-trooper", 2}}},
  -- EMP shell: a ring for RING s, then every other side's vehicles and buildings within RADIUS shut down for LAST s
  -- (men untouched).
  emp = {every = 150, ring = 2, radius = 6, last = 12},
  -- Smoke screen: canisters land and pop, the smoke builds after DELAY s, RADIUS round a point for LAST seconds,
  -- nothing inside seen by any side but its own. (The author, 2026-12-04.)
  smoke = {every = 120, radius = 12, last = 20, delay = 1.5},
  -- Mine line: two clicks, its line's first COUNT mines GAP apart from the first click toward the second, seen by
  -- its side alone; each DAMAGE HE over RADIUS to the other sides when stepped on.
  mines = {every = 150, count = 8, gap = 2, damage = 200, radius = 3},
  -- Forced march: its units within RADIUS move SPEED times as fast for LAST seconds.
  march = {every = 120, radius = 10, speed = 1.5, last = 20},
  -- Gun run: a strip LENGTH long and WIDTH wide, shown to every side for DELAY s ("Enemy airstrike" to the others),
  -- then an attack jet comes in LEAD tiles before it and strafes it at SPEED tiles a second: AP and HE every STEP tiles
  -- over WIDTH / 2 round its line. (Since the author, 2026-12-03: 160 AP every 1.5 tiles had done about 100 to a man;
  -- now about 350 to a man or a light hull, a third of a battle tank.)
  -- (Explosive rounds, the author: a burst every tile, each over WIDTH / 2.)
  gunrun = {every = 240, length = 26, width = 4, delay = 3, speed = 30, ap = 60, he = 60, step = 1, lead = 40},
  -- Artillery barrage: a ring for RING s, then SHELLS shells of DAMAGE HE over RADIUS within SPREAD, GAP ticks apart.
  barrage = {every = 180, ring = 4, shells = 12, spread = 9, damage = 300, radius = 2.5, gap = 8},
  -- Battlefield promotion: its units within RADIUS up a rank (to the top one at most).
  battlefield = {every = 240, radius = 10},
  -- Technical: a wreck its side sees, within REACH of the click, rebuilt as BUGGY (a car's wreck) or HEAVY (a tank's,
  -- a hulk), inside the cap.
  technical = {every = 120, reach = 4, buggy = "ert-buggy", heavy = "ert-slug-buggy"},
  -- Tunnel ambush: these rise out of the ground at a point its side sees.
  -- (Each out of its own dust, RISE ticks apart; the author, 2026-12-04. Six hands and two sappers since "Grubstake
  -- feels a little underpowered right now favour wise".)
  ambush = {every = 210, units = {{"ert-shotgun-hand", 6}, {"ert-sapper", 2}}, rise = 10},
  -- Moonshine: its infantry within RADIUS deal DEALT times and take TAKEN times for LAST seconds, then move SLOW times
  -- as fast for AFTER seconds.
  moonshine = {every = 120, radius = 10, dealt = 1.3, taken = 0.75, last = 20, slow = 0.6, after = 10},
  -- Napalm drums, air-dropped (the author, 2026-12-04): a strip LENGTH long and WIDTH wide under the cursor, turned
  -- with R; a cargo plane comes in LEAD tiles before it at SPEED tiles a second and drops DRUMS along it, each a fire
  -- burning LAST seconds at DPS fire damage.
  napalm = {every = 150, length = 24, width = 5, drums = 10, last = 15, dps = 45, lead = 40, speed = 30},
  -- Toxin cloud: RADIUS round a point for LAST seconds, DPS toxin damage to every other side's units inside (its
  -- warhead's shares: men choke, hulls hardly).
  -- (Its canister lands and the cloud builds after DELAY s.)
  toxin = {every = 150, radius = 9, last = 12, dps = 35, delay = 1.5},
  -- Sabotage: an enemy building its side sees, within REACH of the click, shut down for LAST seconds (no power from
  -- it, no training or building from it while its kind's others are out too, a defence silent).
  sabotage = {every = 180, reach = 3, last = 30},
  -- Drone swarm (the author, 2026-12-04, for the dust storm, cut): COUNT of UNIT lift off round its side's headquarters
  -- and attack-move to the point, each diving on what it finds within RADIUS; any left after LAST seconds crash there.
  -- Spent either way, they do not count against the cap.
  drones = {every = 180, count = 8, unit = "ert-bomb-drone", radius = 8, last = 30},
  -- Horde drill: its infantry leave the barracks at RANK.
  drill = {rank = 1},
  -- Cave-in: a rumble for RING s to every side that sees the point, then the ground falls in RADIUS: DAMAGE to vehicles
  -- that no armour takes off (falling rock, the ground giving way: the engine's plain "explosion", which no unit of
  -- ours resists), INFANTRY to men, and vehicles stuck for STUCK seconds. (The author, 2026-12-04: its 800 HE reached a
  -- battle tank as 240, through a 5 s warning anything could drive out of.)
  cavein = {every = 240, ring = 3, radius = 9, damage = 1200, infantry = 200, stuck = 10}}
-- The active ones (on the bar with a clock), and those aimed at a point.
shared.FAVOURS.active = {flyover = true, supply = true, repair = true, airlift = true, emp = true, smoke = true, mines = true,
  march = true, gunrun = true, barrage = true, battlefield = true, technical = true, ambush = true, moonshine = true,
  napalm = true, toxin = true, sabotage = true, drones = true, cavein = true}
-- (Aimed only where its side sees: whatever does harm, and the technical's wreck. A landing, a drop or a flyover goes
-- into the dark. The author, 2026-12-05. A strip's at its middle.)
shared.FAVOURS.seen = {gunrun = true, barrage = true, napalm = true, toxin = true, cavein = true, emp = true,
  drones = true, mines = true, sabotage = true, technical = true}
-- (A signal smoke where a favour with a delay is called, LAST seconds, seen by every side that sees its point: the
-- caller's mark and the enemy's warning, C&C's and Generals' flares; the author, 2026-12-03. The landings come down as
-- their plane passes.)
-- (The planes' shadows, tools/plane_kit.py's: their span in tiles, their darkness; the transport the flyover's, the
-- airlift's and the drop's, the attack jet the gun run's.)
shared.FAVOURS.plane = {transport = {span = 15}, attack = {span = 14}, recon = {span = 12}, dark = 0.42, fade = 20,
  noise = 150}   -- (noise: ticks between its jet's passes heard)
-- (The landings' parachutes: FALL seconds from HIGH tiles up, CANOPY tiles across, gone COLLAPSE seconds after.)
shared.FAVOURS.chute = {fall = 2.4, high = 7, canopy = 2.4, collapse = 0.5, sway_speed = 0.15, collapse_speed = 0.22,
  shadow_slide = 0.6}   -- (shadow_slide: its shadow's tiles east a tile of height, the sun's)
-- (A column: a puff each 4 ticks, PUFFS to a cycle up to TOP tiles, leaning LEAN tiles east a tile of height.) Trees
-- set alight (scripts/treefire.lua; the author, 2026-12-04): a napalm drum's burst lights the trees within REACH tiles
-- of it, each after a seeded 0 to DELAY seconds; a burning man those within TOUCH of him. A tree alight burns LAST
-- seconds at DPS (the napalm's damage; a tree's 20 to 50 health gone in 3 to 8 s of it, its fire then burning out). A
-- burning man drops an ember each EMBER.every ticks (3 to 5 in his 1.5 to 2.5 s): a ground fire of LAST seconds at DPS.
-- Nothing spreads of itself. (Set by Claude, 2026-12-04.)
shared.TREEFIRE = {reach = 4.5, delay = 4, touch = 1.5, last = 12, dps = 6, ember = {every = 30, last = 4, dps = 6}}
shared.FAVOURS.signal = {last = 6, puffs = 12, top = 5, lean = 0.25, tone = {barrage = "red", napalm = "red", gunrun = "red", emp = "blue", cavein = "ochre", drones = "red",
  airlift = "green", supply = "green"}}
-- (A line's: from its start the way it runs; aimed as a strip under the cursor, turned with R in eighths.)
shared.FAVOURS.line = {gunrun = true, mines = true, napalm = true}
-- The aim (favours_ui.lua; the author, 2026-12-03): each favour's picture under the cursor while it is armed, the tone
-- and the radius of what it reaches; the strips' (the gun run's, the mine line's, the flyover's path) turned with R.
shared.FAVOURS.aim = {
  barrage = {"green", shared.FAVOURS.barrage.spread + shared.FAVOURS.barrage.radius},
  cavein = {"green", shared.FAVOURS.cavein.radius},
  toxin = {"green", shared.FAVOURS.toxin.radius}, emp = {"green", shared.FAVOURS.emp.radius},
  smoke = {"green", shared.FAVOURS.smoke.radius}, drones = {"green", shared.FAVOURS.drones.radius},
  repair = {"green", shared.FAVOURS.repair.radius}, march = {"green", shared.FAVOURS.march.radius},
  battlefield = {"green", shared.FAVOURS.battlefield.radius}, moonshine = {"green", shared.FAVOURS.moonshine.radius},
  airlift = {"green", 3}, ambush = {"green", 3}, supply = {"green", 3},
  technical = {"green", shared.FAVOURS.technical.reach}, sabotage = {"green", shared.FAVOURS.sabotage.reach}}
-- (The strips, by the length of their run: tools/aim_kit.py draws each in a square of side 1.3 its length and 4.)
shared.FAVOURS.aim_line = {gunrun = shared.FAVOURS.gunrun.length,
  mines = (shared.FAVOURS.mines.count - 1) * shared.FAVOURS.mines.gap,
  -- (The flyover's a short arrow the way it flies: its path crosses the whole map; the author, 2026-12-04.)
  flyover = 10, napalm = shared.FAVOURS.napalm.length}
shared.POWERS.barrage = shared.FAVOURS.barrage

-- Dig in (the fun consult's item 5, RA2's GI; the author's go): ALT + D with troopers or rocket troopers selected;
-- after SETUP s holding they are dug in (their own form, "-dug": RANGE more range, TAKEN of the damage, no moving); any
-- order but hold gets them up, RISE s, then the order. A crusher still kills them where they kneel. (Set by Claude.)
shared.DIG = {kinds = {["ert-trooper"] = true, ["ert-rocket-trooper"] = true}, range = 3, taken = 0.6, setup = 2, rise = 1}
for name in pairs(shared.DIG.kinds) do shared.HIDEABLE[name .. "-dug"] = "unit" end
-- A man standing (scripts/stand.lua; the author, 2026-12-03: a stopped soldier froze mid-stride): a unit has no idle
-- animation in the engine, so a man with his own standing picture (the infantry's own figures) still for STILL ticks
-- while holding is remade as <name>-stand, its run its standing picture, and back as soon as he moves or is ordered to.
-- Its fog twin as any unit's (data-final-fixes makes it only where the form exists).
-- (moved: tiles a man walks from where he stood before he is remade walking, the man jostled in a clump by his fellows
-- not: at 0.05 a held clump swapped back and forth every check, and a bomb drone sent at one lost him each time,
-- scenario air.)
shared.STAND = {suffix = "-stand", still = 30, every = 10, moved = 0.05, walked = 0.5}
-- A unit's own name from any of its forms' entities: its fog twin (-hid), standing (-stand) or dug in (-dug). (Deaths
-- were counted under the form's name, a dug-in or standing man's apart from his kind's.)
-- A cameo's picture for a side (control stage): its own colour's where there is one (the infantry's, one a team
-- colour), else the plain one, else the entity's icon.
-- (The colour nearest the one its side is drawn in, force.color: a side whose colour no mission chose (the sandbox's
-- player, the engine's orange) showed blue cameos over orange men, the author, 2026-12-04.)
function shared.cameo(name, force)
  local f = force and game.forces[force]
  local col
  if f then
    local c, bd = f.color, nil
    for n, t in pairs(shared.TEAM.colours) do
      local d = (t.r - c.r) ^ 2 + (t.g - c.g) ^ 2 + (t.b - c.b) ^ 2
      if not bd or d < bd then col, bd = n, d end
    end
  end
  if col and helpers.is_valid_sprite_path("ert-cameo-" .. name .. "-" .. col) then return "ert-cameo-" .. name .. "-" .. col end
  if helpers.is_valid_sprite_path("ert-cameo-" .. name) then return "ert-cameo-" .. name end
  return "entity/" .. name
end
function shared.base_of(name)
  return (name:gsub("%-hid$", ""):gsub("%-stand$", ""):gsub("%-dug$", ""))
end
-- And the other way (the control stage's, where prototypes is): every entity name a unit can be in, those that exist.
-- (A search by its name and its fog twin's missed a man standing or dug in: the horde bonus counted none, upkeep.lua.)
function shared.forms_of(name)
  local out = {}
  for _, f in ipairs({"", "-stand", "-dug"}) do
    for _, t in ipairs({"", "-hid"}) do
      local n = name .. f .. t
      if prototypes.entity[n] then out[#out + 1] = n end
    end
  end
  return out
end
-- (Its fog twins listed at the file's end, when every unit is: listed here, the RPG trooper's, defined further down, was
-- missed, and a standing one going into fog asked for a twin there was none of, the Studio's regress.)

-- The half-track (the fun consult's item 3; the mechanics consult's item 10, the Engineer's carrier): five infantry
-- aboard, a machine gun of its own; an engineer and four rocket troopers driven round a fight to take a motor pool.
-- Killed, its passengers get out at SURVIVE of their health. (Set by Claude, from the consult's numbers; speed 11
-- after the quarter's rise.)
shared.TRANSPORT = {carriers = {["ert-half-track"] = 5}, survive = 0.5}
-- Carriers whose passengers fire out of them, each his own weapon (RA2's IFV, Generals' Battle Bus; garrison.fire_from).
shared.TRANSPORT.fire_out = {["ert-half-track"] = true}
shared.PRICE.half_track = {cost = 600, time = 25}
shared.STATS["ert-half-track"] = {health = 350, armour = "light", warhead = "bullet", damage = 6, cooldown = 0.13, range = 12, speed = 8.8}
-- (Off the sidebar for the first release, the author, 2026-12-05. It looked like the battle tank, the vanilla tank's
-- body, and no side used it; the carrier and its code stay for the campaign.)
-- shared.BUILD["ert-half-track"] = {price = "half_track", tab = "vehicles", needs = {"ert-vehicle-bay"}}
shared.MOVER["ert-half-track"] = {kind = "car", body = "tank", turn = 0.009, turret = 0.025}
shared.CLASS["ert-half-track"] = "small_arms"
shared.SIGHT_OF["ert-half-track"] = "unit"
shared.HIDEABLE["ert-half-track"] = "car"
shared.VOICE_OF["ert-half-track"] = "crew"
shared.CAMEO.pictures["ert-half-track"] = "lp-hauler"

-- Every unit a quarter faster (the author, 2026-11-29; scenario crossing put a trooper's crossing at 75 to 109 s and a
-- tank's at 56 to 88, StarCraft II's ladder maps about 35 to 45 s): each speed above stays as balanced against the
-- others, and is scaled here, once, for the data stage and the driver alike. A car's turn scales with it, its turning
-- circle kept.
-- The crate (scripts/crates.lua; the fun consult's "after the five"): a loaded truck killed drops share of its trip's
-- pay; the first unit of a side within reach takes it; unclaimed it goes after lasts seconds. (Set by Claude, 2026-11-29.)
shared.CRATE = {share = 0.5, reach = 2, lasts = 120}
-- The flak turret (the fun consult's "after the five": "Air for the Engineer [no]. Give it flak."): Landing Party's,
-- air only (its prototype's attack_target_mask: the fliers' trigger target), a burst that hits every flier round its
-- target. A drone pair over a base: three bursts a drone. (Set by Claude, 2026-11-29.)
shared.STATS["ert-flak-turret"] = {health = 500, armour = "structure", warhead = "he", damage = 30, splash = 2.5, cooldown = 0.6, range = 24}
shared.PRICE.flak_turret = {cost = 600, time = 25}
shared.BUILD["ert-flak-turret"] = {price = "flak_turret", tab = "defenses", needs = {"ert-barracks"}}
shared.NOT_ANCHORS["ert-flak-turret"] = true
shared.SIGHT_OF["ert-flak-turret"] = "unit"
-- The tesla tank (the roster consult; the author, 2026-11-29): the Engineer's heavy, the vanilla tank's hull with a
-- tesla turret on it (Landing Party's rendered tesla reads as Kessler-Hayashi's). Lightning: a bolt at its target that
-- jumps `chain.jumps` more times to the nearest enemy within `chain.reach` of the last one hit, each jump `chain.share`
-- of the one before (gunnery.lua). Strong against infantry and light hulls, weak against heavy. Ground only, a crusher.
-- (Set by Claude.)
shared.WARHEAD.electric = {infantry = 1.00, light = 0.80, heavy = 0.40, structure = 0.50}
shared.STATS["ert-tesla-tank"] = {health = 800, armour = "heavy", warhead = "electric", damage = 45, cooldown = 1.6, range = 10, speed = 5.6,
  chain = {jumps = 3, reach = 5, share = 0.6}}
shared.PRICE.tesla_tank = {cost = 1400, time = 55}
-- (Tier three: the workshop, the Engineer's tech centre; RA2's Battle Lab.)
shared.BUILD["ert-tesla-tank"] = {price = "tesla_tank", tab = "vehicles", needs = {"ert-vehicle-bay", "ert-workshop"}}
shared.MOVER["ert-tesla-tank"] = {kind = "car", body = "tank", turn = 0.008, turret = 0.02}
shared.CLASS["ert-tesla-tank"] = "splash"
shared.SIGHT_OF["ert-tesla-tank"] = "unit"
shared.HIDEABLE["ert-tesla-tank"] = "car"
shared.GROUND_ONLY["ert-tesla-tank"] = true
shared.VOICE_OF["ert-tesla-tank"] = "crew"
shared.CRUSH.crushers["ert-tesla-tank"] = true
-- The tesla coil (the roster decisions: in place of the laser turret, which read as Kessler-Hayashi's): Space Age's
-- tesla turret, the tank's lightning at a turret's reach, its shot handed to gunnery.chain by a script trigger. Dark
-- under low power, as the laser turret was. (Set by Claude, 2026-11-29.)
shared.STATS["ert-tesla-coil"] = {health = 800, armour = "structure", warhead = "electric", damage = 70, cooldown = 2, range = 16,
  chain = {jumps = 4, reach = 6, share = 0.6},
  -- (Its crown's height over its middle, tiles: the bolt leaves from it. tools/blender/eng_tesla_coil.py prints it.)
  crown = 3.2}

-- The Engineer's air (the roster decisions: "robots from the roboport"): vanilla's combat robots as fliers, trained at
-- the roboport (it opens the air tab). The defender drone: a cheap machine gun that hits ground and air alike. The
-- destroyer drone: the heavy, a bolt of the tesla line's lightning (no jumps). Small arms bring them down; ground-only
-- weapons pass under them (the air rule). (Set by Claude, 2026-11-29.)
shared.STATS["ert-defender-drone"] = {health = 90, armour = "light", warhead = "bullet", damage = 6, cooldown = 0.33, range = 12, speed = 14}
shared.STATS["ert-destroyer-drone"] = {health = 250, armour = "light", warhead = "electric", damage = 30, cooldown = 0.8, range = 14, speed = 11}
shared.PRICE.defender_drone = {cost = 200, time = 10}
shared.PRICE.destroyer_drone = {cost = 600, time = 25}
shared.BUILD["ert-roboport"].opens = "air"
shared.BUILD["ert-defender-drone"] = {price = "defender_drone", tab = "air", needs = {"ert-roboport"}}
shared.BUILD["ert-destroyer-drone"] = {price = "destroyer_drone", tab = "air", needs = {"ert-roboport", "ert-workshop"}}
for _, n in ipairs({"ert-defender-drone", "ert-destroyer-drone"}) do
  shared.AIR[n] = true
  shared.SIGHT_OF[n] = "unit"
  shared.HIDEABLE[n] = "unit"
  shared.VOICE_OF[n] = "crew"
end
shared.CLASS["ert-defender-drone"], shared.CLASS["ert-destroyer-drone"] = "small_arms", "splash"

-- The quad cannon (the roster consult: GLA's Quad Cannon; Grubstake had no anti-air but small arms once the Engineer
-- flew robots): four barrels on a buggy, fliers first, its rounds at `ground_share` on what stands on the ground.
-- (Set by Claude, 2026-11-29.)
shared.STATS["ert-quad-cannon"] = {health = 260, armour = "light", warhead = "bullet", damage = 9, cooldown = 0.13, range = 15, speed = 9.5,
  ground_share = 0.5}
shared.PRICE.quad_cannon = {cost = 450, time = 18}
shared.BUILD["ert-quad-cannon"] = {faction = "grubstake", price = "quad_cannon", tab = "vehicles", needs = {"ert-motor-pool"}}
shared.MOVER["ert-quad-cannon"] = {kind = "car", body = "own", turn = 0.012, turret = 0.04}
shared.CLASS["ert-quad-cannon"] = "small_arms"
shared.SIGHT_OF["ert-quad-cannon"] = "unit"
shared.HIDEABLE["ert-quad-cannon"] = "car"
shared.VOICE_OF["ert-quad-cannon"] = "grubstake"
shared.CAMEO.pictures["ert-quad-cannon"] = "lp-grubstake-flak-buggy"

-- Both sides gather (the author, 2026-11-29; chosen: harvesters for both). A refinery and the harvester it comes with
-- (C&C's rule), each side its own pair: Grubstake's refinery and ore truck, the Engineer's ore smelter and harvester
-- (the vanilla tank's hull, no turret, a stand-in for a model of its own). The same round (scripts/trucks.lua), the
-- same load and pay (shared.HARVEST, shared.TRUCK). The Engineer's is the slower and tougher. (Set by Claude,
-- 2026-11-29.)
-- A field within this many tiles of a side's refinery is that refinery's (the AI's planner and its expansion alike):
-- a side's first refinery stands at its base's spot nearest its field, its trucks mining it, often 20 tiles and more
-- off. At 16 for the planner and 50 for the ore left, the two disagreed: skirmish 55's Grubstake read its mined home
-- field as unserved, wanted an outpost by it and froze its build order 6.5 minutes (DESIGN.md, Round 7).
shared.FIELD_SERVED = 50
shared.REFINERIES = {["ert-refinery"] = "ert-ore-truck", ["ert-ore-smelter"] = "ert-harvester"}
shared.STATS["ert-ore-smelter"] = {health = 1500, armour = "structure"}
shared.PRICE.ore_smelter = {cost = 1500, time = 60}
shared.BUILD["ert-ore-smelter"] = {price = "ore_smelter", tab = "structures", needs = {"ert-generator"}, draw = 3}
shared.SIGHT_OF["ert-ore-smelter"] = "building"
-- (600 and the ore truck's speed, 2026-11-30, its 800 health and heavy armour its edge: at 800 and 5.4 it earned less a
-- credit than the truck, and the Engineer earned half Grubstake's in the mirror; the author)
shared.STATS["ert-harvester"] = {health = 800, armour = "heavy", speed = 6.6}
shared.PRICE.harvester = {cost = 600, time = 30}
shared.BUILD["ert-harvester"] = {price = "harvester", tab = "vehicles", needs = {"ert-vehicle-bay", "ert-ore-smelter"}}
shared.MOVER["ert-harvester"] = {kind = "car", body = "own", turn = 0.007, turret = 0.01}
shared.HARVESTERS["ert-harvester"] = true
shared.UNARMED["ert-harvester"] = true
shared.CLASS["ert-harvester"] = "none"
shared.SIGHT_OF["ert-harvester"] = "unit"
shared.HIDEABLE["ert-harvester"] = "car"
shared.VOICE_OF["ert-harvester"] = "crew"

-- Buildings at C&C's scale (the author, 2026-11-29): footprints in tiles, wide by tall, against a tank 2.5 long. The
-- prototypes' boxes come from here (util.building); a picture made for a smaller box is scaled up to fill it until its
-- own art.
shared.FOOTPRINT = {
  ["ert-command-post"] = {9, 9}, ["ert-barracks"] = {6, 6}, ["ert-vehicle-bay"] = {8, 10}, ["ert-ore-smelter"] = {7, 7},
  ["ert-workshop"] = {7, 7}, ["ert-generator"] = {5, 5}, ["ert-radar"] = {4, 4}, ["ert-roboport"] = {6, 6}, ["ert-uplink"] = {9, 9},
  ["ert-claim-office"] = {8, 8}, ["ert-bunkhouse"] = {6, 6}, ["ert-motor-pool"] = {8, 8}, ["ert-refinery"] = {7, 7},
  ["ert-scrapyard"] = {7, 6}, ["ert-radar-mast"] = {4, 4}, ["ert-drone-shed"] = {6, 6}, ["ert-gs-uplink"] = {7, 7},
}

-- Garrisons (scripts/garrison.lua; Red Alert 2's rules, chosen by Claude, 2026-11-29, each open to the author): seats a
-- town building; each man fires his own weapon from it at his range plus `bonus`; it takes the hits and its fall sets
-- them out at `survive` of their health; a hit by a `clear` unit kills everyone inside. The AI does not garrison yet.
shared.GARRISON = {seats = {["ert-ruin-depot"] = 6, ["ert-ruin-fabricator"] = 4, ["ert-ruin-radar"] = 3}, bonus = 2, survive = 0.5,
  clear = {["ert-flame-trooper"] = true, ["ert-sapper"] = true}}
-- The towns' own buildings (tools/blender/town_*.py; mod/graphics/buildings/town/): footprints in tiles, health,
-- seats. Their doors and windows face south (the camera's side). Props without seats.
shared.TOWN_BUILDINGS = {
  saloon = {w = 6, h = 5, health = 1800, seats = 6}, saloon_damaged = {w = 6, h = 5, health = 1100, seats = 6},
  assay = {w = 5, h = 5, health = 2400, seats = 4}, warehouse = {w = 8, h = 6, health = 2200, seats = 8},
  warehouse_damaged = {w = 8, h = 6, health = 1300, seats = 8}, watertower = {w = 4, h = 4, health = 900, seats = 2},
  store = {w = 6, h = 4, health = 1400, seats = 4}, boarding = {w = 6, h = 6, health = 2000, seats = 6},
}
shared.TOWN_PROPS = {orecart = {w = 2, h = 1, health = 200}, lamp = {w = 1, h = 1, health = 80}, fence = {w = 4, h = 1, health = 120},
  barrels = {w = 1, h = 1, health = 100}}
-- The towns' sets (the author, 2026-11-29: more sets than the western town): each rendered set its file
-- mod/graphics/buildings/town_<set>.lua, its buildings in four facings named by where the door faces. The first western
-- renders, south alone, stand in for the western set until its facings come.
shared.TOWN_SET_NAMES = {"western", "oil", "mining", "city", "colony"}
-- A town's streets in the road kit, by its set (town.lua with kit): a western town's the wagon road, an oil or mining
-- town's or a colony's gravel, a city's the kerbed street.
shared.TOWN_STREET = {western = "dirt", oil = "gravel", mining = "gravel", city = "street", colony = "gravel"}
-- The city map (missions/mapgen.lua's kind "city", missions/city.lua; the author, 2026-12-04): a grid of streets round
-- the map's middle, each a road kit cell wide, its blocks `narrow` (two lots a side) or `wide` (three) by the seed
-- (`big` of them wide), a boulevard through the middle (two carriageways, a median of `median` tiles between). A block
-- a ring of `pave` tiles of pavement round its lots of `lot` tiles, an alley between them (`alley` tiles in a narrow
-- block, `alley_wide` in a wide one: past a man's gap of 2.2 with the boxes' 0.2 insets). Blocks reach about `reach`
-- tiles from the middle (a rounded square, wobbled), the `core` of that dense with the war-torn city set's buildings
-- (`core_lot` of its lots built), out to `edge` sparser (`edge_built` of its blocks built on, `edge_lot` of their lots)
-- and mixed with the oil and mining sets; within `old` of the middle the old town (cobbled streets, its square, a
-- church); none within `home_clear` of a home; a street along its rim `rim` of the time. Its streets the kit's `street`
-- (asphalt kerbed), the old town's `cobble`.
shared.CITY = {narrow = 20, wide = 32, big = 0.35, median = 4, pave = 1, lot = 8, alley = 2, alley_wide = 3, reach = 100,
  core = 0.66, edge = 0.98, edge_built = 0.85, edge_lot = 0.7, core_lot = 0.9, old = 40, home_clear = 64, parks = 2, rim = 0.6,
  street = "street", cobble = "cobble", park_kinds = {"fountain", "pond", "grove", "pavilion"}}
shared.FACINGS = {"south", "east", "north", "west"}
shared.TOWN_SETS = {}
for _, set in ipairs(shared.TOWN_SET_NAMES) do
  local ok, t = pcall(require, "graphics.buildings.town_" .. set)
  if ok and type(t) == "table" and t.buildings then shared.TOWN_SETS[set] = t end
end
if not shared.TOWN_SETS.western then shared.TOWN_SETS.western = {legacy = true, buildings = shared.TOWN_BUILDINGS, props = {}} end
-- A town building's entity: ert-town-<set>-<building>-<facing> (the stand-in's ert-town-<building>, south only).
function shared.town_entity(set, b, facing)
  if shared.TOWN_SETS[set] and shared.TOWN_SETS[set].legacy then return "ert-town-" .. b end
  return "ert-town-" .. set .. "-" .. b .. "-" .. facing
end
-- Its footprint in a facing: east and west turn it.
function shared.town_size(b, facing)
  if facing == "east" or facing == "west" then return b.h, b.w end
  return b.w, b.h
end
for set, t in pairs(shared.TOWN_SETS) do
  for k, b in pairs(t.buildings) do
    for _, f in ipairs(t.legacy and {"south"} or shared.FACINGS) do shared.GARRISON.seats[shared.town_entity(set, k, f)] = b.seats end
  end
end

-- The RPG trooper (the roster consult: GLA's core unit, Grubstake's missing anti-tank infantry): the rocket
-- trooper's rocket on a cheaper, frailer man. (Set by Claude, 2026-11-29.)
shared.STATS["ert-rpg-trooper"] = {health = 95, armour = "infantry", warhead = "ap", damage = 100, cooldown = 2.5, range = 16, speed = 4.5, projectile = true}
shared.PRICE.rpg_trooper = {cost = 250, time = 10}
shared.BUILD["ert-rpg-trooper"] = {faction = "grubstake", price = "rpg_trooper", tab = "infantry", needs = {"ert-bunkhouse"}}
shared.CLASS["ert-rpg-trooper"] = "anti_armour"
shared.SIGHT_OF["ert-rpg-trooper"] = "unit"
shared.HIDEABLE["ert-rpg-trooper"] = "unit"
shared.VOICE_OF["ert-rpg-trooper"] = "grubstake"
shared.CAMEO.pictures["ert-rpg-trooper"] = "lp-rocket-trooper"
for plan, share in pairs({economy = 0.15, rush = 0.12, wheels = 0.08}) do shared.AI_PLANS.grubstake[plan].mix["ert-rpg-trooper"] = share end

-- The battle bus (the roster consult: Generals' GLA Battle Bus): Landing Party's hauler, its bed bare, carrying five
-- who fire out of it; no gun of its own. (Set by Claude, 2026-11-29.)
shared.STATS["ert-battle-bus"] = {health = 650, armour = "light", speed = 7.5}
shared.PRICE.battle_bus = {cost = 600, time = 25}
shared.BUILD["ert-battle-bus"] = {faction = "grubstake", price = "battle_bus", tab = "vehicles", needs = {"ert-motor-pool"}}
shared.MOVER["ert-battle-bus"] = {kind = "car", body = "own", turn = 0.009, turret = 0.02}
shared.UNARMED["ert-battle-bus"] = true
shared.CLASS["ert-battle-bus"] = "none"
shared.SIGHT_OF["ert-battle-bus"] = "unit"
shared.HIDEABLE["ert-battle-bus"] = "car"
shared.VOICE_OF["ert-battle-bus"] = "grubstake"
shared.CAMEO.pictures["ert-battle-bus"] = "lp-grubstake-hauler"
shared.TRANSPORT.carriers["ert-battle-bus"] = 5
shared.TRANSPORT.fire_out["ert-battle-bus"] = true

-- The AI's answer to air (economy.lua): a fifth of the enemy it sees flying leans its mix to quad cannons.
shared.AI.anti_air = {from = 0.2, unit = "ert-quad-cannon", max = 4, lean = 0.8}

-- The AI's favours (military.lua): its buys in order (those not its side's, or above its rank, passed over), and the
-- favours it calls on a believed hot spot of the enemy's worth this much.
-- (Each other favour its own rule, military.lua: the gun run along its approach to a hot spot, mines across the way
-- from the enemy's home MINES_OUT tiles out, smoke or dust over a wave nearing its target, the flyover over the
-- enemy's home when it believes no building of theirs, the supply drop at home, the technical on a wreck it sees
-- near home, sabotage on an enemy building it sees, a generator first.)
-- (The gun run third: the Engineer's area strike at tier two since 2026-12-05, bought as Grubstake's napalm is.)
shared.AI.favours = {order = {"ambush", "airlift", "gunrun", "repair", "moonshine", "march", "technical", "napalm", "emp", "smoke",
  "toxin", "mines", "sabotage", "drones", "barrage", "cavein", "battlefield", "drill", "flyover", "supply"},
  strike = {"emp", "toxin", "drones", "barrage", "cavein"}, worth = 600, land_behind = 6,
  mines_out = 35, mines_most = 32, cover_near = 30, wreck_reach = 60}


-- The Engineer's artillery truck (the roster consult: China's Inferno Cannon, the Soviets' V3): a lobber as the mortar
-- truck, longer and heavier; it sets up before it fires and cannot fire close. Tier two, after the radar.
shared.STATS["ert-artillery-truck"] = {health = 450, armour = "light", warhead = "he", damage = 220, splash = 3.5, cooldown = 6,
  range = 36, min_range = 10, setup = 5, flight = 3, lob = true, speed = 5}
shared.PRICE.artillery_truck = {cost = 1300, time = 45}
shared.BUILD["ert-artillery-truck"] = {price = "artillery_truck", tab = "vehicles", needs = {"ert-vehicle-bay", "ert-radar"}}
shared.MOVER["ert-artillery-truck"] = {kind = "car", body = "tank", turn = 0.007, turret = 0.012}
shared.CLASS["ert-artillery-truck"] = "splash"
shared.SIGHT_OF["ert-artillery-truck"] = "unit"
shared.HIDEABLE["ert-artillery-truck"] = "car"
shared.GROUND_ONLY["ert-artillery-truck"] = true
shared.VOICE_OF["ert-artillery-truck"] = "crew"
-- The flak track (RA2's): the Engineer's mobile anti-air, fliers first and the ground at half, as the quad cannon.
shared.STATS["ert-flak-track"] = {health = 420, armour = "light", warhead = "bullet", damage = 10, cooldown = 0.13, range = 16, speed = 8.5,
  ground_share = 0.5}
shared.PRICE.flak_track = {cost = 600, time = 22}
shared.BUILD["ert-flak-track"] = {price = "flak_track", tab = "vehicles", needs = {"ert-vehicle-bay"}}
shared.MOVER["ert-flak-track"] = {kind = "car", body = "tank", turn = 0.01, turret = 0.04}
shared.CLASS["ert-flak-track"] = "small_arms"
shared.SIGHT_OF["ert-flak-track"] = "unit"
shared.HIDEABLE["ert-flak-track"] = "car"
shared.VOICE_OF["ert-flak-track"] = "crew"

-- Holes (scripts/holes.lua; GLA's): a Grubstake building destroyed leaves one; it rebuilds it free after `rebuild`
-- seconds unless destroyed first. Before the AI's own rebuild (shared.AI.rebuild_wait, 30, at full price).
shared.HOLES = {rebuild = 25, health = 300, skip = {["ert-fence"] = true, ["ert-power-shack"] = true}}

-- The AI's garrisons (military.lua): a free town building within `reach` of its home or a derrick it holds, `most` men.
shared.AI.garrison = {reach = 60, most = 6, clearers = 5, share = 0.2}

-- Each faction's pieces as its AI uses them (scripts/ai/*; the author, 2026-11-30: an Engineer AI, so a match is the AI
-- against itself and a player may one day choose a side). The layers read these and never a faction's names:
--   power: what it buys when a structure would draw past its supply; harvester: its plan's trucks; refinery: where they
--   unload, bought to expand (economy.lua) and placed by a field (planner.lua); capturer: what it
--   sends to derricks; spare: the defence it adds with credits spare once its order is done; tier3: a building bought
--   once with credits spare (nil: its order has it); top: its top weapon's building; siege: the outranging unit it
--   leans to against defences (AI.mortars); anti_air: what it leans to against air (AI.anti_air); cracks: what a held
--   push asks for against turrets, tanks or power; lead: what goes first in a push; barks: its foreman talks;
--   deployable: what it sends to deploy an outpost by an expansion's refinery (military.lua), two of its spare defence
--   then put by it (economy.lua, planner.lua).
shared.AI_FACTION = {
  grubstake = {power = "ert-power-shack", harvester = "ert-ore-truck", refinery = "ert-refinery", capturer = "ert-claim-jumper", spare = "ert-scrap-cannon",
    tier3 = "ert-scrapyard", top = "ert-gs-uplink", siege = "ert-mortar-buggy", anti_air = "ert-quad-cannon",
    cracks = {turrets = "ert-dozer", tanks = "ert-slug-buggy", power = "ert-sapper"}, lead = "ert-dozer", barks = true,
    producers = {infantry = "ert-bunkhouse", vehicles = "ert-motor-pool"},
    deployable = "ert-prospector-wagon"},
  -- (Its spare defence the gun turret, not the tesla coil: over twenty mirror games the coil destroyed 0.62 a credit,
  -- the turret 2.77, and the Engineer put 3,600 to 4,900 into coils by its derricks before minute 10, its army a third
  -- of Grubstake's then; the balance round of 2026-12-01.)
  engineer = {power = "ert-generator", harvester = "ert-harvester", refinery = "ert-ore-smelter", capturer = "ert-engineer", spare = "ert-gun-turret",
    top = "ert-uplink", tier3 = "ert-workshop", siege = "ert-artillery-truck", anti_air = "ert-flak-track",
    cracks = {turrets = "ert-artillery-truck", tanks = "ert-rocket-trooper"}, lead = "ert-battle-tank",
    producers = {infantry = "ert-barracks", vehicles = "ert-vehicle-bay"},
    deployable = "ert-command-truck"},
}
shared.AI_UPGRADES.engineer = {"horde", "toolkits", "capacitors"}
-- The Engineer's base (its template, as Grubstake's: tiles from the command post, +x toward the enemy). Generators
-- behind, the barracks and the bay to the sides, defences in front, the third tier at the back.
shared.AI_TEMPLATES.engineer = {
  -- (Round the slice's start: its generator at 0,8, barracks at 11,-8 and smelter at -12,2, the smelter kept clear for
  -- its harvesters. Generators on the smelter's sides blocked them: two loads in fifteen minutes, the first mirror match.)
  ["ert-generator"] = {{0, 8}, {-22, -9}, {-22, -3}, {-22, 3}, {-22, 9}, {-28, -9}, {-28, -3}, {-28, 3}, {-28, 9}},
  ["ert-barracks"] = {{11, -8}, {1, 15}},
  ["ert-vehicle-bay"] = {{0, -14}},
  ["ert-radar"] = {{-12, -10}},
  ["ert-gun-turret"] = {{17, -3}, {17, 4}, {13, 8}, {18, -12}, {9, 15}},
  ["ert-tesla-coil"] = {{21, -7}, {21, 7}, {12, -17}},
  ["ert-roboport"] = {{-12, -18}},
  ["ert-workshop"] = {{-12, 15}},
  ["ert-uplink"] = {{-36, 0}, {-36, 12}},
}
-- Its three openings, drawn from the seed as Grubstake's are. Boom: vehicles and its income first. Rush: a second
-- barracks and troopers, a first wave between 2 and 3.5 minutes. Armour: the bay first and tanks (its workshop for the
-- tesla tank as the others', its third tier from minute 8, 2026-12-04). (Set by Claude, 2026-11-30, to be tuned by the
-- mirror match.) Each order begins with its base from nothing, as a skirmish starts with its command truck alone (RA2's
-- start, 2026-12-05): a generator, then the smelter before the barracks (Boom, Armour: RA2's power, refinery, barracks)
-- or the barracks first (Rush). A start that lays buildings (Trucks, a skirmish's "Full base") has them counted as had,
-- and its orders read on as before.
shared.AI_PLANS.engineer = {
  economy = {
    -- (No tesla coil and no roboport in its order, 2026-12-01: 2,200 of a Boom's first five minutes on neither earning
    -- nor fighting, its army 2,000 at minute 10 against a Rush's 10,850, valley 101; its turret first, its radar after.)
    -- (No workshop in any opening's order, 2026-12-04: the slice's start counts as had, so the order reached it by
    -- 0:46 to 2:00 in every game, 2,000 of the start's 5,000 on upgrades it bought 0.1 of by minute 6, and its army
    -- was 2,750 to Grubstake's 3,675 at minute 3 on more income. It comes as its third tier, with credits spare once
    -- the order is done and from minute 8, as Grubstake's scrapyard. Twenty games with it out of Boom's and Rush's
    -- orders alone: Rush, with no workshop before minute 8, won 4 of 6; Boom 1 of 7 and Armour 1 of 6, both with it by
    -- 2:02.)
    -- (Its barracks second on the bare start, 2026-12-05: third, it stood at 1:17 and Boom held 2,600 at minute 2 with
    -- nothing to spend it on, 3 sites at minute 3 to Grubstake's Boom's 5; its engineers and their escorts come from
    -- the barracks, the derricks are most of the income.)
    order = {"ert-generator", "ert-barracks", "ert-ore-smelter", "ert-generator", "ert-vehicle-bay", "ert-gun-turret", "ert-radar",
      "ert-generator", "ert-gun-turret", "ert-generator"},
    trucks = 2,
    mix = {["ert-trooper"] = 0.3, ["ert-rocket-trooper"] = 0.2, ["ert-gun-buggy"] = 0.15, ["ert-battle-tank"] = 0.2,
      ["ert-flame-trooper"] = 0.1, ["ert-defender-drone"] = 0.05},
    scout = "ert-gun-buggy", hunter = "ert-gun-buggy",
  },
  rush = {
    order = {"ert-generator", "ert-barracks", "ert-ore-smelter", "ert-barracks", "ert-generator", "ert-gun-turret", "ert-vehicle-bay",
      "ert-generator", "ert-radar", "ert-gun-turret", "ert-generator"},
    trucks = 2, mix = {["ert-trooper"] = 0.55, ["ert-rocket-trooper"] = 0.2, ["ert-flame-trooper"] = 0.15, ["ert-gun-buggy"] = 0.1},
    scout = "ert-gun-buggy", hunter = "ert-gun-buggy", first_attack = {min = 2, max = 3.5}, wave_min = 6, escort = 1,
  },
  armour = {
    -- (Its barracks second too, as Boom's, 2026-12-05: 2,060 in hand at minute 2, 3 sites at minute 3.)
    order = {"ert-generator", "ert-barracks", "ert-ore-smelter", "ert-generator", "ert-vehicle-bay", "ert-radar", "ert-generator",
      "ert-gun-turret", "ert-generator", "ert-gun-turret"},
    trucks = 2, mix = {["ert-battle-tank"] = 0.35, ["ert-gun-buggy"] = 0.25, ["ert-rocket-trooper"] = 0.15, ["ert-trooper"] = 0.15,
      ["ert-tesla-tank"] = 0.1},
    scout = "ert-gun-buggy", hunter = "ert-gun-buggy", hunters = 3, hunt_reach = 80,
  },
}
shared.AI_DRAW.engineer = {"economy", "rush", "armour"}
-- Boom booms (the author, 2026-11-30; it was an order alone, two harvesters as every opening): four harvesters and a
-- second refinery at a field from the start, its army thinner for it. Every opening expands when the ore by its
-- refineries runs under expand_at (economy.lua).
-- Its first wave later for it, 4 to 7 minutes (the others' 3 to 5): the harvesters and the refinery come first.
for _, f in ipairs({"grubstake", "engineer"}) do
  shared.AI_PLANS[f].economy.trucks = 4
  shared.AI_PLANS[f].economy.refineries = 2
  -- (To 7 since the income's cut to two thirds: its four harvesters and second refinery came first, 6.8, scenario ai.)
  shared.AI_PLANS[f].economy.first_attack = {min = 4, max = 7}
end

-- What anchors no building (base.can_place): every defence and every refinery, read off the build list so a new defence
-- cannot be missed (each defence so far was added by hand where it was made). A refinery by a far field is a mining
-- outpost, its defences beside it, not a second base: that is a deployed command truck's (the author, 2026-11-30).
for name, b in pairs(shared.BUILD) do
  if b.tab == "defenses" or shared.REFINERIES[name] then shared.NOT_ANCHORS[name] = true end
end

-- Siege, a class of its own (2026-11-30): the sapper, the mortar buggy and the artillery truck break buildings and lose
-- in the open; as "splash" the AI's counter lean bought them against small arms, the fight they lose (Grubstake's rush,
-- 46 sappers to 52 shotgun hands in a mirror game). Nothing in shared.BEATS leans to it: they come by a plan's mix and
-- the lean against defences (AI.breakers, AI.mortars).
for _, n in ipairs({"ert-sapper", "ert-mortar-buggy", "ert-artillery-truck"}) do shared.CLASS[n] = "siege" end

-- A unit's supply (the cap's measure): infantry 1; vehicles 2, heavy-armoured 3; fliers 2; harvesters 2; a deployable
-- none (a building on its way). SUPPLY names any kind off that rule.
shared.SUPPLY = {}
function shared.supply_of(name)
  if shared.SUPPLY[name] then return shared.SUPPLY[name] end
  if shared.DEPLOYS[name] then return 0 end
  local b, st = shared.BUILD[name], shared.STATS[name]
  if not b then return 1 end
  if b.tab == "infantry" then return 1 end
  if b.tab == "air" then return 2 end
  if b.tab == "vehicles" then return (st and st.armour == "heavy") and 3 or 2 end
  return 1
end

-- A voice a faction and a class (the author, 2026-12-01): its infantry, its crews, its fliers; the engineer keeps his
-- own. Set here, last, by each unit's tab, so a unit added later finds its voice without a list to forget. The fliers
-- are machines or a man on a CB set, not a recording: the Engineer's robots chirp (tools/voice/chirps.py; the author),
-- Grubstake's bomb drones speak in their pilot's voice on a CB set (the author, of their beeps).
do
  local BY = {engineer = {infantry = "trooper", vehicles = "crew", air = "engineer-air"},
    grubstake = {infantry = "grubstake", vehicles = "grubstake-crew", air = "grubstake-air"}}
  for name, b in pairs(shared.BUILD) do
    local v = BY[b.faction or "engineer"] and BY[b.faction or "engineer"][b.tab]
    if v and name ~= "ert-engineer" then shared.VOICE_OF[name] = v end
  end
end
shared.SPEED_SCALE = 1.25
for _, st in pairs(shared.STATS) do if st.speed then st.speed = st.speed * shared.SPEED_SCALE end end
for _, m in pairs(shared.MOVER) do if m.turn then m.turn = m.turn * shared.SPEED_SCALE end end

-- The standing forms' fog twins (shared.STAND): every infantry unit's, all of them defined by now.
for name, st in pairs(shared.STATS) do
  if st.armour == "infantry" then shared.HIDEABLE[name .. shared.STAND.suffix] = "unit" end
end

return shared
