local shared = require("shared")
-- Scenery (Phase B, B2; the maps consult's item 2): Landing Party's vehicle wrecks as props, a battlefield's hulks. A
-- simple-entity each, four facings as its variations (the sheet's four frames), a collision box near its hull's, health
-- so a tank can shoot one away (a choke the attacker widens at a price). Neutral: placed by missions/sites.lua.
-- (Each sheet's size from its sheet.json, read 2026-11-28: the data stage cannot read a file.)
local G = "__landing-party-graphics__/graphics/"
local HULKS = {
  {"buggy", "grubstake/buggy/wreck", 207, 224, {0.046875, -0.0078125}, 0.8, 250},
  {"dozer", "grubstake/crawler/wreck-dozer", 254, 277, {0.1640625, -0.171875}, 1.2, 500},
  {"scorcher", "grubstake/crawler/wreck-scorcher", 253, 272, {0.109375, -0.1484375}, 1.2, 450},
  {"hauler", "grubstake/hauler/wreck", 266, 290, {0.2421875, -0.2734375}, 1.3, 500},
  {"harrier", "grubstake/harrier/wreck", 260, 366, {0.0, 0.0}, 1.1, 400},
  {"cannon", "serenity/tank/wreck-cannon", 275, 295, {0.34375, -0.3125}, 1.3, 600},
  {"prism", "serenity/tank/wreck-prism", 248, 265, {0.0859375, -0.078125}, 1.2, 550},
  {"aegis", "serenity/tank/wreck-aegis", 278, 295, {0.3046875, -0.3125}, 1.3, 600},
  {"tesla", "serenity/tank/wreck-tesla", 252, 263, {0.1015625, -0.0625}, 1.2, 550},
  {"carrier", "serenity/tank/wreck-carrier", 400, 489, {-0.7890625, -0.015625}, 2.0, 900},
}
local names = {}
for _, h in ipairs(HULKS) do
  local key, sheet, w, hgt, shift, half, hp = h[1], h[2], h[3], h[4], h[5], h[6], h[7]
  local pictures = {}
  for i = 0, 3 do
    pictures[#pictures + 1] = {filename = G .. sheet .. "/body.png", width = w, height = hgt, x = i * w, scale = 0.5, shift = shift}
  end
  local name = "ert-hulk-" .. key
  names[#names + 1] = name
  data:extend({{
    type = "simple-entity", name = name, localised_name = {"ert.hulk"},
    icon = "__base__/graphics/icons/tank.png", icon_size = 64,
    flags = {"placeable-neutral", "placeable-off-grid", "not-repairable", "not-blueprintable", "not-deconstructable"},
    max_health = hp, collision_box = {{-half, -half}, {half, half}}, selection_box = {{-half, -half}, {half, half}},
    render_layer = "object", pictures = pictures, map_color = {0.35, 0.32, 0.28},
    dying_explosion = "medium-explosion", corpse = require("prototypes.util").rubble(half * 2, half * 2),
    resistances = {{type = "fire", percent = 90}, {type = "impact", percent = 100}},
  }})
end
-- (The list for missions/sites.lua, in order: shared.lua holds no data-stage names, so the control stage reads the
-- prototypes by this prefix.)

-- The derelict town's buildings (missions/town.lua; Landing Party's Grubstake camp lots): Landing Party's Grubstake
-- buildings as props, their glow off (no one runs them), health so a tank can open a street.
do
  local u = require("prototypes.util")
  local RUINS = {
    {"depot", "grubstake/depot", 1.8, 1500}, {"fabricator", "grubstake/fabricator", 1.3, 900},
    {"generator", "grubstake/generator", 0.9, 500}, {"radar", "grubstake/radar", 1.3, 600},
  }
  for _, r in ipairs(RUINS) do
    local key, sheet, half, hp = r[1], r[2], r[3], r[4]
    local body, shadow = u.sheet(sheet, "body"), u.sheet(sheet, "shadow", {draw_as_shadow = true})
    local top = u.roof_top("lp/" .. sheet, -half)
    -- (A still picture: frame 0 of each layer.)
    for _, l in ipairs({body, shadow}) do l.frame_count, l.line_length, l.animation_speed = nil, nil, nil end
    data:extend({{
      -- (With a force: a garrison makes it its side's, scripts/garrison.lua.)
      type = "simple-entity-with-force", name = "ert-ruin-" .. key, localised_name = {"ert.ruin"}, is_military_target = true,
      icon = "__base__/graphics/icons/iron-chest.png", icon_size = 64,
      flags = {"placeable-neutral", "placeable-off-grid", "not-repairable", "not-blueprintable", "not-deconstructable"},
      max_health = hp, collision_box = {{-half, -half}, {half, half}}, selection_box = {{-half, top}, {half, half}},
      selection_priority = u.ROOF_PRIORITY,
      render_layer = "object", picture = {layers = {body, shadow}}, map_color = {0.4, 0.36, 0.3},
      dying_explosion = "medium-explosion", corpse = u.rubble(half * 2, half * 2),
      resistances = {{type = "fire", percent = 90}, {type = "impact", percent = 100}},
    }})
  end
end

-- The crate a loaded truck drops (scripts/crates.lua): the base game's wooden chest, Landing Party's crate prop. Nothing
-- collides with it: a unit drives over it to take it.
data:extend({{
  type = "simple-entity", name = "ert-crate", icon = "__base__/graphics/icons/wooden-chest.png", icon_size = 64,
  flags = {"placeable-neutral", "placeable-off-grid", "not-repairable", "not-blueprintable", "not-deconstructable", "not-on-map"},
  collision_box = {{-0.35, -0.35}, {0.35, 0.35}}, selection_box = {{-0.5, -0.5}, {0.5, 0.5}}, collision_mask = {layers = {}},
  render_layer = "object", selectable_in_game = true,
  picture = {layers = {
    {filename = "__base__/graphics/entity/wooden-chest/wooden-chest.png", width = 62, height = 72, shift = {0.0156, -0.0625}, scale = 0.5},
    {filename = "__base__/graphics/entity/wooden-chest/wooden-chest-shadow.png", width = 104, height = 40, shift = {0.3125, 0.2031}, scale = 0.5, draw_as_shadow = true},
  }},
}})

-- The towns' lamp: the base game's small lamp, unlit, as a prop. (The lamp itself, neutral and unpowered, flashed the
-- engine's "no power" sign: the author, 2026-11-29.)
do
  local lamp = data.raw.lamp["small-lamp"]
  data:extend({{
    type = "simple-entity", name = "ert-prop-lamp", localised_name = {"entity-name.small-lamp"}, icon = lamp.icon, icon_size = lamp.icon_size,
    flags = {"placeable-neutral", "placeable-off-grid", "not-repairable", "not-blueprintable", "not-deconstructable"},
    max_health = 50, collision_box = lamp.collision_box, selection_box = lamp.selection_box, render_layer = "object",
    picture = table.deepcopy(lamp.picture_off), map_color = {0.35, 0.32, 0.28},
  }})
end

-- The towns' own buildings and props (tools/blender/town_*.py, the side agent's renders; shared.TOWN_BUILDINGS): a
-- body and its shadow, one frame. Buildings have a force (a garrison makes one its side's) and are military targets;
-- props are plain simple entities a tank can shoot away.
do
  local SH = require("graphics.buildings.town")
  local function picture(key)
    local B = SH[key]
    local function layer(f)
      return {filename = "__nauvis-command__/graphics/buildings/town/" .. key .. "/" .. f .. ".png", width = B.width, height = B.height,
        scale = 0.5, shift = B.shift, draw_as_shadow = f == "shadow" or nil}
    end
    return {layers = {layer("shadow"), layer("body")}}
  end
  -- Each set's buildings in each facing (shared.TOWN_SETS; the stand-in western set: south only, its old sheets).
  for set, T in pairs(shared.TOWN_SETS) do
    for key, b in pairs(T.buildings) do
      for _, facing in ipairs(T.legacy and {"south"} or shared.FACINGS) do
        local skey = T.legacy and key or (key .. "/" .. facing)
        local B = T.legacy and SH[key] or T[skey]
        if B then
          local dir = T.legacy and ("__nauvis-command__/graphics/buildings/town/" .. key .. "/")
            or ("__nauvis-command__/graphics/buildings/town/" .. set .. "/" .. key .. "/" .. facing .. "/")
          local layers = {}
          for _, f in ipairs({"shadow", "body", "glow"}) do
            local has = T.legacy and f ~= "glow"
            for _, l in ipairs(B.layers or {}) do if l == f then has = true end end
            if has then
              layers[#layers + 1] = {filename = dir .. f .. ".png", width = B.width, height = B.height, scale = 0.5, shift = B.shift,
                draw_as_shadow = f == "shadow" or nil, draw_as_glow = f == "glow" or nil, blend_mode = f == "glow" and "additive" or nil}
            end
          end
          local w, h = shared.town_size(b, facing)
          local U = require("prototypes.util")
          local top = U.roof_top("town/" .. set .. "/" .. skey, -h / 2)
          data:extend({{
            type = "simple-entity-with-force", name = shared.town_entity(set, key, facing),
            localised_name = T.legacy and {"ert.town-" .. key} or {"ert.town-building", (key:gsub("_", " "))},
            icon = "__base__/graphics/icons/wall.png", icon_size = 64, is_military_target = true,
            flags = {"placeable-neutral", "placeable-off-grid", "not-repairable", "not-blueprintable", "not-deconstructable"},
            max_health = b.health or 1500, collision_box = {{-w / 2 + 0.2, -h / 2 + 0.2}, {w / 2 - 0.2, h / 2 - 0.2}},
            selection_box = {{-w / 2, top}, {w / 2, h / 2}}, selection_priority = U.ROOF_PRIORITY,
            render_layer = "object", picture = {layers = layers},
            map_color = {0.42, 0.37, 0.3}, dying_explosion = "big-explosion", corpse = T.legacy and U.rubble(w, h)
              or U.town_ruin(set, key, b, facing, w, h),
            resistances = {{type = "fire", percent = 50}, {type = "impact", percent = 100}},
          }})
        end
      end
    end
    -- (A set's props: plain simple entities, each facing it was rendered in.)
    if not T.legacy then
      for key, pr in pairs(T.props or {}) do
        for _, facing in ipairs(shared.FACINGS) do
          local B = T[key .. "/" .. facing]
          if B then
            local dir = "__nauvis-command__/graphics/buildings/town/" .. set .. "/" .. key .. "/" .. facing .. "/"
            local w, h = shared.town_size(pr, facing)
            data:extend({{
              type = "simple-entity", name = "ert-town-" .. set .. "-" .. key .. "-" .. facing, localised_name = {"ert.town-building", (key:gsub("_", " "))},
              icon = "__base__/graphics/icons/wooden-chest.png", icon_size = 64,
              flags = {"placeable-neutral", "placeable-off-grid", "not-repairable", "not-blueprintable", "not-deconstructable"},
              max_health = 150, collision_box = {{-w / 2 + 0.15, -h / 2 + 0.15}, {w / 2 - 0.15, h / 2 - 0.15}},
              selection_box = {{-w / 2, -h / 2}, {w / 2, h / 2}}, render_layer = "object",
              picture = {layers = {{filename = dir .. "shadow.png", width = B.width, height = B.height, scale = 0.5, shift = B.shift, draw_as_shadow = true},
                {filename = dir .. "body.png", width = B.width, height = B.height, scale = 0.5, shift = B.shift}}},
              map_color = {0.4, 0.36, 0.3}, dying_explosion = "medium-explosion", resistances = {{type = "impact", percent = 100}},
            }})
          end
        end
      end
    end
  end
  for key, b in pairs(shared.TOWN_PROPS) do
    if SH[key] then
      data:extend({{
        type = "simple-entity", name = "ert-town-" .. key, localised_name = {"ert.town-" .. key},
        icon = "__base__/graphics/icons/wooden-chest.png", icon_size = 64,
        flags = {"placeable-neutral", "placeable-off-grid", "not-repairable", "not-blueprintable", "not-deconstructable"},
        max_health = b.health, collision_box = {{-b.w / 2 + 0.15, -b.h / 2 + 0.15}, {b.w / 2 - 0.15, b.h / 2 - 0.15}},
        selection_box = {{-b.w / 2, -b.h / 2}, {b.w / 2, b.h / 2}}, render_layer = "object", picture = picture(key),
        map_color = {0.4, 0.36, 0.3}, dying_explosion = "medium-explosion",
        resistances = {{type = "impact", percent = 100}},
      }})
    end
  end
end


-- A hole (scripts/holes.lua): a destroyed Grubstake building's, of its side's, a military target.
do
  -- (The crash site's small wreck and its ground patch: a pit of scrap where the building stood.)
  local layers = {
    {filename = "__base__/graphics/entity/crash-site-spaceship/spaceship-wreck-small-2-ground.png", width = 232, height = 154,
      shift = {-14 / 32, 22 / 32}, scale = 0.5},
    {filename = "__base__/graphics/entity/crash-site-spaceship/spaceship-wreck-small-2.png", width = 146, height = 102,
      shift = {-8 / 32, 16 / 32}, scale = 0.5}}
  data:extend({{
    type = "simple-entity-with-force", name = "ert-hole", localised_name = {"ert.hole"}, icon = "__base__/graphics/icons/stone.png", icon_size = 64,
    flags = {"placeable-player", "placeable-enemy", "placeable-off-grid", "not-repairable", "not-blueprintable", "not-deconstructable"},
    is_military_target = true, max_health = shared.HOLES.health,
    collision_box = {{-0.9, -0.9}, {0.9, 0.9}}, selection_box = {{-1.2, -1.2}, {1.2, 1.2}}, render_layer = "object",
    picture = {layers = layers}, map_color = {0.45, 0.3, 0.2}, dying_explosion = "medium-explosion",
  }})
  -- (A hole of each Grubstake building that has a destroyed render, ert-hole-<name>: its own rubble while it rebuilds.)
  local uu = require("prototypes.util")
  for name, spec in pairs(shared.BUILD) do
    local ruin = spec.faction == "grubstake" and uu.ruin_of(name)
    if ruin then
      local h = table.deepcopy(data.raw["simple-entity-with-force"]["ert-hole"])
      h.name = "ert-hole-" .. name
      h.picture = {layers = ruin}
      local F = shared.FOOTPRINT[name]
      if F then h.selection_box = {{-F[1] / 2, -F[2] / 2}, {F[1] / 2, F[2] / 2}} end
      data:extend({h})
    end
  end
end
