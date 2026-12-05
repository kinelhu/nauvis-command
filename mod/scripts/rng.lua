-- Seeded randomness kept in storage (CLAUDE.md: never math.random): one stream a name, each from the mission's seed.
--   storage.rng = {seed, streams = {[name] = state}}
local rng = {}

function rng.init(seed)
  storage.rng = storage.rng or {seed = seed or 12345, streams = {}}
  if seed then storage.rng.seed = seed; storage.rng.streams = {} end
end

local function stream(name)
  local r = storage.rng
  local s = r.streams[name]
  if not s then
    s = r.seed % 2147483647
    for c in name:gmatch(".") do s = (s * 31 + c:byte()) % 2147483647 end
    if s == 0 then s = 1 end
  end
  return s
end

-- A number in [0, 1).
function rng.float(name)
  local s = (stream(name) * 48271) % 2147483647
  storage.rng.streams[name] = s
  return s / 2147483647
end

-- An integer in [a, b].
function rng.int(name, a, b) return a + math.floor(rng.float(name) * (b - a + 1)) end

return rng
