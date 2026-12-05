-- The running game's rules, a skirmish's as its setup screen chose them (the menu pass, 2026-12-04; scripts/setup.lua):
-- the supply cap, whether superweapons, favours and crates are in the game, and its speed. A mission sets its own (its
-- rules, campaign.begin: Squatter's Rights has no favours) or none, and reads the defaults: shared.CAP, everything on, speed 1.
--   storage.rules = {cap, superweapons, favours, crates, speed, credits} | nil   (a game's: dropped by a reset)
local shared = require("shared")

local rules = {}

function rules.set(r) storage.rules = r end
function rules.get() return storage.rules end

-- The supply cap a side's units count against.
function rules.cap() local r = storage.rules; return (r and r.cap) or shared.CAP end
-- Whether a switch is on: "superweapons", "favours", "crates" (on unless the game's rules turned it off).
function rules.on(what) local r = storage.rules; return not (r and r[what] == false) end
-- The game's speed (1 unless the setup chose another).
function rules.speed() local r = storage.rules; return (r and r.speed) or 1 end

-- The speed set on the engine: single player only (a multiplayer game keeps the engine's).
function rules.apply_speed()
  if not game.is_multiplayer() then game.speed = rules.speed() end
end

return rules
