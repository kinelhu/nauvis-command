-- Each side's upgrades (shared.UPGRADE; bought by production.lua's upgrades tab, finished with no placing).
--   storage.upgrades[force] = {[item name] = true}
local shared = require("shared")

local upgrades = {}

function upgrades.init() storage.upgrades = storage.upgrades or {} end

function upgrades.has(force, name) local u = storage.upgrades[force]; return u ~= nil and u[name] == true end

-- Bought and done: the side has it from now on. Returns its record.
upgrades.on_done = nil
function upgrades.apply(force, name)
  storage.upgrades[force] = storage.upgrades[force] or {}
  storage.upgrades[force][name] = true
  if upgrades.on_done then upgrades.on_done(force, name) end
  return shared.UPGRADE[name]
end

-- Every upgrade a side has, as records.
function upgrades.of(force)
  local out = {}
  for name in pairs(storage.upgrades[force] or {}) do out[#out + 1] = shared.UPGRADE[name] end
  return out
end

-- Whether the side has a unique (Toolkits...) by its key.
function upgrades.unique(force, key)
  for _, u in ipairs(upgrades.of(force)) do if u.unique == key then return u end end
end

return upgrades
