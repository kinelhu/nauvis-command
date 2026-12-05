-- The hidden surface the menus draw on (the menu pass, 2026-12-04; DESIGN.md, Findings, map previews in the GUI): a
-- camera element shows a surface and the render objects on it, so a map's replica, the score page's graphs and later the
-- heatmap are drawn here and seen through cameras. Nothing is autoplaced on it; it is never played on.
--   storage.preview = {objs = {[tag] = {render objects}}, laid = {[tag] = key of what is laid}}
local shared = require("shared")
local ore = require("scripts.ore")

local preview = {}
preview.NAME = "ert-preview"
-- The replica: a tile a 4-tile point of the map, 113 points a side (the map's 450 tiles), laid at an origin.
preview.STEP, preview.N = 4, 56
-- Where each drawing lies on the surface.
preview.AT = {replica = {x = 0, y = 0}, graph = {x = 400, y = 0}}
-- (A camera element at zoom z shows about size / (32 z) times FIT tiles across, not size / (32 z): at size / (32 tiles)
-- the replica's homes sat on the picture's edge, 88 of its 118 tiles in view, the window's shots, 2026-12-04, and the
-- probe's of the proposal before them. Measured, not documented.)
preview.FIT = 0.745

function preview.surface()
  local s = game.surfaces[preview.NAME]
  if s then return s end
  s = game.create_surface(preview.NAME, {width = 1024, height = 320, default_enable_all_autoplace_controls = false,
    autoplace_settings = {entity = {treat_missing_as_default = false, settings = {}},
      decorative = {treat_missing_as_default = false, settings = {}}},
    cliff_settings = {richness = 0}})
  s.always_day = true
  s.request_to_generate_chunks({0, 0}, 16)
  s.force_generate_chunk_requests()
  return s
end

local function state()
  storage.preview = storage.preview or {objs = {}, laid = {}}
  return storage.preview
end

-- Every render object of a tag destroyed.
function preview.clear(tag)
  local st = state()
  for _, o in ipairs(st.objs[tag] or {}) do if o.valid then o.destroy() end end
  st.objs[tag] = {}
  st.laid[tag] = nil
end

-- A render object kept under its tag.
function preview.keep(tag, o)
  local st = state()
  st.objs[tag] = st.objs[tag] or {}
  st.objs[tag][#st.objs[tag] + 1] = o
  return o
end

-- A layout's ground as the replica draws it: water as it is, high ground dry, the rest grass. The city map's (mapgen's
-- city plan, L.city) its blocks concrete, its parks grass, its streets dark (lab-dark-2, asphalt's tone: refined
-- concrete beside concrete read as one grey mass): without them its replica was the plain's (the menu shots, 2026-12-04).
local function tile_of(L, x, y)
  local t = L.tile_at(x + 0.5, y + 0.5)
  if t:find("water") then return (t == "deepwater" and "deepwater") or (t == "water-shallow" and "water-shallow") or "water" end
  if t == "out-of-map" then return "out-of-map" end
  local C = L.city
  if C then
    local px, py = x + 0.5, y + 0.5
    local b = C.block_at(px, py)
    if b and b.kind and px > b.x0 and px < b.x1 and py > b.y0 and py < b.y1 then return b.kind == "park" and "grass-1" or "concrete" end
    if C.inside(px, py) then return "lab-dark-2" end
  end
  return L.high(x, y) and "dry-dirt" or "grass-2"
end

-- A map's replica laid at the replica's place: its ground, its starts in their sides' colours (player, foe), its
-- derricks gold, its other sites white, its ore fields amber. key: what it is (a seed and kind), laid again only when
-- it changes. colours: {player, foe}, shared.TEAM's names.
function preview.replica(L, key, colours)
  local st = state()
  if st.laid.replica == key and st.objs.replica and st.objs.replica[1] and st.objs.replica[1].valid then return end
  preview.clear("replica")
  local s = preview.surface()
  local o, S, N = preview.AT.replica, preview.STEP, preview.N
  local tiles = {}
  for j = -N, N do
    for i = -N, N do tiles[#tiles + 1] = {name = tile_of(L, i * S, j * S), position = {o.x + i, o.y + j}} end
  end
  s.set_tiles(tiles, true, true, true, false)
  local function at(p) return {o.x + (p.x or p[1]) / S, o.y + (p.y or p[2]) / S} end
  local function dot(p, r, c) preview.keep("replica", rendering.draw_circle{surface = s, target = at(p), radius = r, color = c, filled = true}) end
  for _, f in ipairs(ore.spots(ore.symmetric(L.ores or {}))) do
    local q = at(f)
    local h = f.size / S / 2 + 0.6
    preview.keep("replica", rendering.draw_rectangle{surface = s, left_top = {q[1] - h, q[2] - h}, right_bottom = {q[1] + h, q[2] + h},
      color = {0.95, 0.62, 0.18, 0.9}, filled = true})
  end
  for _, d in ipairs(L.derricks or {}) do dot(d, 1.3, {1, 0.85, 0.1}) end
  for _, d in ipairs(L.sites or {}) do dot(d, 1.1, {0.92, 0.92, 0.92}) end
  local T = shared.TEAM
  for side, p in pairs({player = L.home, foe = L.ai}) do
    local c = T.colours[colours and colours[side] or T.default[side == "player" and "engineer" or "grubstake"]] or T.colours.blue
    preview.keep("replica", rendering.draw_circle{surface = s, target = at(p), radius = 3.6, color = {0, 0, 0, 0.7}, filled = true})
    preview.keep("replica", rendering.draw_circle{surface = s, target = at(p), radius = 2.9, color = c, filled = true})
    preview.keep("replica", rendering.draw_text{surface = s, target = {at(p)[1], at(p)[2] - 8}, text = {side == "player" and "ert.start-you" or "ert.start-enemy"},
      color = {1, 1, 1}, scale = 6, alignment = "center", vertical_alignment = "middle"})
  end
  st.laid.replica = key
end

-- A camera on the replica, size GUI units square, the whole map in it with a margin.
function preview.camera(parent, name, size, p)
  local s = preview.surface()
  local tiles = 2 * preview.N + 6
  local c = parent.add{type = "camera", name = name, position = preview.AT.replica, surface_index = s.index,
    zoom = size * preview.FIT / (tiles * 32)}
  c.style.width, c.style.height = size, size
  return c
end

return preview
