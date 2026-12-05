-- A side's own words (2026-12-04, Grubstake playable): a locale key that names the Engineer's things (its missile, its
-- radar, its barracks) has a faction's version, <key>-<faction> in the locale, read for a player of that faction; every
-- other key is read as it is. And a side's name, by its faction, where a force's name would show.
local words = {}

-- The keys with a faction's own version, by faction (each in the locale as <key>-<faction>).
words.OWN = {grubstake = {["strike"] = true, ["strike-wait"] = true, ["strike-tooltip"] = true, ["mode-strike"] = true,
  ["strike-refused"] = true, ["radar-none-hint"] = true, ["keys-retreat-do"] = true, ["keys-deploy-do"] = true,
  ["keys-board"] = true, ["card-site-held"] = true}}

-- A force's faction (a force or its name): the Engineer's unless a mission set it (production.set_faction).
function words.faction(force)
  if type(force) ~= "string" then force = force.name end
  return storage.faction and storage.faction[force] or "engineer"
end

-- The locale key for a side: "ert.<key>-<faction>" where its faction has its own, else "ert.<key>".
function words.key(force, key)
  local f = words.faction(force)
  if words.OWN[f] and words.OWN[f][key] then return "ert." .. key .. "-" .. f end
  return "ert." .. key
end

-- A side's name as the player reads it: its faction's (a force without one set is the Engineer's).
function words.name(force) return {"ert.faction-" .. words.faction(force)} end
-- A holder's name on a card: its faction's where a mission set one, else its force's (the wild, a town's).
function words.side(force)
  if type(force) ~= "string" then force = force.name end
  if storage.faction and storage.faction[force] then return words.name(force) end
  return force
end

return words
