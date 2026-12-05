-- Data-stage helpers shared by the prototype files.
local shared = require("shared")
local util_ = {}

-- An animation's or sprite's first frame as plain sprite layers (direction tables read north, or `east` when asked).
function util_.frame0(a, out, dir)
  out = out or {}
  if type(a) ~= "table" then return out end
  if a.layers then for _, l in ipairs(a.layers) do util_.frame0(l, out, dir) end return out end
  if a.north or a[dir or "north"] then return util_.frame0(a[dir or "north"] or a.north, out, dir) end
  if a.filename then
    out[#out + 1] = {filename = a.filename, width = a.width or a.size, height = a.height or a.size, x = 0, y = 0,
      shift = a.shift, scale = a.scale, draw_as_shadow = a.draw_as_shadow, draw_as_glow = a.draw_as_glow}
  end
  return out
end

-- A building's selection box over its picture, the C&C way: the roof drawn north of the footprint is the building too
-- (the author, playing Squatter's Rights, 2026-12-04; a click on a town building's roof, 2 to 8 tiles north of its lot,
-- was a click on the ground). roof_top: the box's north edge, the picture's roof line (graphics/buildings/roofs.lua,
-- tools/roof_boxes.py) where it rises above the footprint's (`top`), else `top`. Such a building's selection_priority
-- is under a unit's (50, the engine's default): a man standing on the street before a roof is hovered and clicked
-- before it (command.lua's own lookup keeps the same order).
local okroof, ROOFS = pcall(require, "graphics.buildings.roofs")
if not okroof or type(ROOFS) ~= "table" then ROOFS = {} end
util_.ROOF_PRIORITY = 40
function util_.roof_top(key, top)
  local r = ROOFS[key]
  return (r and r < top) and r or top
end

-- A Landing Party sheet (graphics/sheets.lua) as an animation layer.
local SHEETS = require("__landing-party-graphics__.graphics.sheets")
function util_.sheet(key, file, extra, scale)
  local S = SHEETS[key]
  local l = {filename = "__landing-party-graphics__/graphics/" .. key .. "/" .. file .. ".png", width = S.width, height = S.height,
    frame_count = S.frames, line_length = S.line_length, scale = scale or 0.5,
    shift = {S.shift[1] * (scale or 0.5) / 0.5, S.shift[2] * (scale or 0.5) / 0.5}, animation_speed = 0.4}
  for k, v in pairs(extra or {}) do l[k] = v end
  return l
end

-- A script-driven building (a simple entity with a force) and an item that only places it, for the cursor ghost.
-- The buildings' own renders (tools/blender/eng_*.py, gs_*.py; mod/graphics/buildings/<side>.lua): an entity's sheet
-- by its name, its picture in place of the stand-in. (The missile silo is the uplink's entity.)
local RENDERS = {}
for _, side in ipairs({"engineer", "grubstake"}) do
  local ok, sh = pcall(require, "graphics.buildings." .. side)
  if ok and type(sh) == "table" then for k, v in pairs(sh) do RENDERS[k] = {side = side, sheet = v, key = k} end end
end
local RENDER_OF = {["ert-uplink"] = "missile-silo", ["ert-gs-uplink"] = "rocket-battery"}
-- Its render's folder, <side>/<key> (roofs.lua's key), or nil.
function util_.render_key(name)
  local r = RENDERS[RENDER_OF[name] or name:gsub("^ert%-", "")]
  return r and (r.side .. "/" .. r.key) or nil
end
function util_.render_of(name)
  local r = RENDERS[RENDER_OF[name] or name:gsub("^ert%-", "")]
  if not r then return nil end
  local B, dir = r.sheet, "__nauvis-command__/graphics/buildings/" .. r.side .. "/" .. r.key .. "/"
  local layers = {}
  -- (team: the parts that wear the owner's colour, a lit grey mask tinted at run time by its force's colour, over the
  -- body and under its glow: shared.TEAM.)
  for _, f in ipairs({"shadow", "body", "team", "glow"}) do
    local has = false
    for _, l in ipairs(B.layers or {}) do if l == f then has = true end end
    if has then
      local l = {filename = dir .. f .. ".png", width = B.width, height = B.height, frame_count = B.frames, line_length = B.line_length,
        scale = 0.5, shift = B.shift, animation_speed = 0.25}
      if f == "shadow" then l.draw_as_shadow = true end
      if f == "team" then l.apply_runtime_tint = true end
      if f == "glow" then l.draw_as_glow, l.blend_mode = true, "additive" end
      layers[#layers + 1] = l
    end
  end
  return {layers = layers}
end

-- Rubble the size of a footprint (the author, spectating forest 4242, 2026-12-01): vanilla's big remnants is one heap
-- of 3 by 3 under a 6 by 6 boarding house or an 8 by 6 warehouse. Its four heaps tiled over w by h, one a cell of about
-- 3, each scaled to its cell; four variations, the heaps' order turned in each. ert-rubble-<w>x<h>, made once a size. A
-- footprint under 4 a side keeps vanilla's.
function util_.rubble(w, h)
  w, h = math.floor(w + 0.5), math.floor(h + 0.5)
  if w < 4 and h < 4 then return "big-remnants" end
  local name = "ert-rubble-" .. w .. "x" .. h
  if data.raw.corpse[name] then return name end
  local base = data.raw.corpse["big-remnants"]
  local frames = base.animation
  local nx, ny = math.max(1, math.floor(w / 3 + 0.5)), math.max(1, math.floor(h / 3 + 0.5))
  local cw, ch = w / nx, h / ny
  local vars = {}
  for v = 0, 3 do
    local layers = {}
    for i = 0, nx - 1 do
      for j = 0, ny - 1 do
        -- (Overlapping, each a little off its cell and of its own size: on a plain grid they read as squares of one
        -- heap, the shot rubble. A fixed hash of the cell and variation: the same on every machine.)
        local hsh = ((i * 73 + j * 151 + v * 37 + w * 11 + h * 5) * 2654435761) % 4294967296
        local jx, jy, js = (hsh % 97) / 96 - 0.5, (math.floor(hsh / 97) % 89) / 88 - 0.5, (math.floor(hsh / 8633) % 83) / 82
        local f = table.deepcopy(frames[(i * 3 + j * 2 + v) % #frames + 1])
        f.scale = (f.scale or 1) * math.max(cw, ch) / 3 * (1.15 + 0.25 * js)
        f.shift = {-w / 2 + cw * (i + 0.5 + 0.3 * jx), -h / 2 + ch * (j + 0.5 + 0.3 * jy)}
        layers[#layers + 1] = f
      end
    end
    vars[#vars + 1] = {layers = layers}
  end
  local c = table.deepcopy(base)
  c.name, c.localised_name = name, {"ert.rubble"}
  c.collision_box = {{-w / 2 + 0.01, -h / 2 + 0.01}, {w / 2 - 0.01, h / 2 - 0.01}}
  c.selection_box = {{-w / 2, -h / 2}, {w / 2, h / 2}}
  c.tile_width, c.tile_height = w, h
  c.animation = vars
  data:extend({c})
  return name
end

-- A building's destroyed render (<key>-destroyed: the rubble agent's), its picture layers, or nil.
function util_.ruin_of(name)
  local key = (RENDER_OF[name] or name:gsub("^ert%-", "")) .. "-destroyed"
  local r = RENDERS[key]
  if not r then return nil end
  local B, dir = r.sheet, "__nauvis-command__/graphics/buildings/" .. r.side .. "/" .. r.key .. "/"
  local layers = {}
  for _, f in ipairs({"shadow", "body", "glow"}) do
    local has = false
    for _, l in ipairs(B.layers or {}) do if l == f then has = true end end
    if has then
      layers[#layers + 1] = {filename = dir .. f .. ".png", width = B.width, height = B.height, scale = 0.5, shift = B.shift,
        draw_as_shadow = f == "shadow" or nil, draw_as_glow = f == "glow" or nil, blend_mode = f == "glow" and "additive" or nil}
    end
  end
  return layers
end

-- A corpse of a destroyed render's layers, named `name` (made once): ten minutes on the ground, under what stands.
function util_.ruin_corpse(name, layers)
  if data.raw.corpse[name] then return name end
  local c = table.deepcopy(data.raw.corpse["big-remnants"])
  c.name, c.localised_name = name, {"ert.rubble"}
  -- (No shadow layer: a corpse lies on the remnants layer, under the game's shadow pass, so its own shadow was drawn
  -- over its body and every ruin read near black in the window, the files themselves as bright as their buildings,
  -- shots.sh rubble, 2026-12-01. A heap's own shading is in its body.)
  local lit = {}
  for _, l in ipairs(layers) do if not l.draw_as_shadow then lit[#lit + 1] = l end end
  c.animation = {layers = lit}
  c.time_before_removed = 60 * 60 * 10
  c.final_render_layer, c.ground_patch_render_layer = "remnants", nil
  data:extend({c})
  return name
end

-- A town building's destroyed render (tools/blender/town_destroyed.py; graphics/buildings/town_ruins.lua) as its corpse,
-- ert-town-<set>-<building>-rubble-<south|east>: a damaged variant falls to its building's ruin; a north facing takes the
-- south's render and a west the east's (a heap from above reads the same turned), a square footprint the south's for
-- every facing. Its footprint's rubble (util.rubble) where no render was made.
local okr, TOWN_RUINS = pcall(require, "graphics.buildings.town_ruins")
if not okr or type(TOWN_RUINS) ~= "table" then TOWN_RUINS = {} end
function util_.town_ruin(set, key, b, facing, w, h)
  local base = b.damaged_of or key
  local side = (facing == "east" or facing == "west") and "east" or "south"
  if not TOWN_RUINS[set .. "/" .. base .. "/" .. side] and b.w == b.h then side = "south" end
  local B = TOWN_RUINS[set .. "/" .. base .. "/" .. side]
  if not B then return util_.rubble(w, h) end
  local dir = "__nauvis-command__/graphics/buildings/town/" .. set .. "/" .. base .. "-destroyed/" .. side .. "/"
  local layers = {}
  for _, f in ipairs({"shadow", "body", "glow"}) do
    for _, l in ipairs(B.layers or {}) do
      if l == f then
        layers[#layers + 1] = {filename = dir .. f .. ".png", width = B.width, height = B.height, scale = 0.5, shift = B.shift,
          draw_as_shadow = f == "shadow" or nil, draw_as_glow = f == "glow" or nil, blend_mode = f == "glow" and "additive" or nil}
      end
    end
  end
  return util_.ruin_corpse("ert-town-" .. set .. "-" .. base .. "-rubble-" .. side, layers)
end

function util_.building(name, t)
  -- (Its own render where there is one: no scaling.)
  local own = util_.render_of(name)
  if own then t.animations, t.picture, t.own = own, nil, true end
  -- (Destroyed, its own rubble where it was rendered: a corpse of ten minutes; vanilla's big remnants else.)
  local ruin = util_.ruin_of(name)
  if ruin and not t.corpse then t.corpse = util_.ruin_corpse(name .. "-rubble", ruin) end
  -- (Its footprint from shared.FOOTPRINT, its picture scaled to it from the box it was drawn for.)
  local F = shared.FOOTPRINT[name]
  if F then
    local w, h = F[1], F[2]
    local old = t.selection and (t.selection[2][1] - t.selection[1][1]) or w
    t.collision = {{-w / 2 + 0.3, -h / 2 + 0.3}, {w / 2 - 0.3, h / 2 - 0.3}}
    t.selection = {{-w / 2, -h / 2}, {w / 2, h / 2}}
    -- (Its own render's roof inside the box too; the old box, the footprint's, kept for the stand-in's scaling below.)
    local rk = t.own and util_.render_key(name)
    if rk then
      local top = util_.roof_top(rk, -h / 2)
      if top < -h / 2 then t.roof, t.priority = top, util_.ROOF_PRIORITY end
    end
    local k = math.min(w, h) / old
    if not t.own and math.abs(k - 1) > 0.01 then
      local function grow(a)
        if type(a) ~= "table" then return end
        if a.layers then for _, l in ipairs(a.layers) do grow(l) end return end
        if a.filename or a.filenames or a.stripes then
          a.scale = (a.scale or 1) * k
          if a.shift then a.shift = {(a.shift[1] or a.shift.x or 0) * k, (a.shift[2] or a.shift.y or 0) * k} end
        end
      end
      grow(t.animations); grow(t.picture)
    end
  end
  local e = {type = "simple-entity-with-force", name = name, icon = t.icon,
    flags = {"placeable-player", "placeable-enemy", "not-rotatable", "not-repairable", "player-creation"},
    max_health = t.health, collision_box = t.collision,
    selection_box = t.roof and {{t.selection[1][1], t.roof}, t.selection[2]} or t.selection, selection_priority = t.priority,
    corpse = t.corpse or (t.selection and util_.rubble(t.selection[2][1] - t.selection[1][1], t.selection[2][2] - t.selection[1][2]) or "big-remnants"), dying_explosion = t.explosion or "big-explosion",
    damaged_trigger_effect = table.deepcopy(data.raw.car.car.damaged_trigger_effect),
    render_layer = "object", alert_when_damaged = false,
    animations = t.animations, picture = t.picture, map_color = t.map_color or {r = 0.3, g = 0.8, b = 0.35}}
  data:extend({e, {type = "item", name = name, icon = t.icon, hidden = true, stack_size = 1, place_result = name,
    flags = {"only-in-cursor"}, subgroup = "other"}})
  return e
end


-- The missile silo's open doors (the Engineer agent's missile-silo-open render): a sprite drawn over the silo while its
-- missile is ready (powers.lua), its doors shut again at launch.
do
  local r = RENDERS["missile-silo-open"]
  if r then
    local B, dir = r.sheet, "__nauvis-command__/graphics/buildings/engineer/missile-silo-open/"
    local layers = {}
    for _, f in ipairs({"body", "glow"}) do
      layers[#layers + 1] = {filename = dir .. f .. ".png", width = B.width, height = B.height, scale = 0.5, shift = B.shift,
        draw_as_glow = f == "glow" or nil, blend_mode = f == "glow" and "additive" or nil}
    end
    data:extend({{type = "sprite", name = "ert-silo-open", layers = layers}})
  end
end

return util_
