-- The commander's view: a god body held in remote view (probe 1, window round), the factory's panels hidden, a zoom
-- limit (it also keeps the player out of the map view, where the fog is not drawn), the command tool in the cursor.
local shared = require("shared")
local fog = require("scripts.fog")

local view = {}

-- The engine's alerts off: their beep at every unit lost grows tiresome (the author, 2026-11-27); a C&C game
-- speaks its own.
local QUIET = {"entity_destroyed", "entity_under_attack", "turret_fire", "turret_out_of_ammo"}

local HIDDEN_GUI = {"show_controller_gui", "show_research_info", "show_side_menu", "show_quickbar", "show_shortcut_bar",
  "show_minimap", "show_crafting_queue", "show_tool_bar", "show_surface_list", "show_map_view_options", "show_entity_info",
  -- (The engine's entity tooltip sat at the top right, under the sidebar, the author saw; C&C has none, our cards
  -- tell.)
  "show_entity_tooltip"}

function view.init() storage.view = storage.view or {cam = {}} end

local function give_tool(p)
  if p.cursor_stack and not p.cursor_stack.valid_for_read and not p.cursor_ghost then
    p.cursor_stack.set_stack{name = "ert-command-tool"}
  end
end
view.give_tool = give_tool

local function into_remote(p, pos)
  p.set_controller{type = defines.controllers.remote, position = pos, surface = game.surfaces.nauvis}
  p.toggle_menu_leaves_remote_view = false
  p.zoom_limits = {furthest = {distance = shared.VIEW.furthest, max_distance = shared.VIEW.furthest_max}}
end

-- The commander may not mine or deconstruct: in remote view a right-click on ore ran the engine's deconstruction
-- ("Resources cannot be deconstructed", the author, 2026-11-27).
local DENIED = {"begin_mining", "begin_mining_terrain", "deconstruct", "upgrade", "craft"}
local function commander_group()
  local g = game.permissions.get_group("ert-commander")
  if not g then
    g = game.permissions.create_group("ert-commander")
    for _, a in ipairs(DENIED) do g.set_allows_action(defines.input_action[a], false) end
  end
  return g
end

function view.setup(p)
  commander_group().add_player(p)
  local body = p.character
  if p.controller_type ~= defines.controllers.god then p.set_controller{type = defines.controllers.god} end
  if body and body.valid then body.destroy() end
  into_remote(p, storage.view.cam[p.index] or shared.VIEW.start)
  local gv = p.game_view_settings
  for _, k in ipairs(HIDDEN_GUI) do gv[k] = false end
  p.game_view_settings = gv
  for _, a in ipairs(QUIET) do p.disable_alert(defines.alert_type[a]) end
  give_tool(p)
  fog.draw_for(p)
end

-- Out of remote view by any key (Tab, M: the menu toggle alone is held by toggle_menu_leaves_remote_view): back where
-- the camera was. (The event fires after the switch, when the position is the god body's: Tab once snapped the view
-- there, the author saw it.)
function view.on_controller_changed(e)
  local p = game.get_player(e.player_index)
  if p and p.controller_type ~= defines.controllers.remote then into_remote(p, storage.view.cam[p.index] or shared.VIEW.start) end
end

function view.tick()
  for _, p in pairs(game.connected_players) do
    if p.controller_type == defines.controllers.remote then
      local pos = p.position
      storage.view.cam[p.index] = {x = pos.x, y = pos.y}
    end
  end
end

-- The camera put on a spot (a mission's start: its player's base), kept as where the camera is.
function view.look(p, pos)
  into_remote(p, pos)
  p.zoom = shared.VIEW.zoom
  storage.view.cam[p.index] = {x = pos.x, y = pos.y}
end

-- (A vanilla shortcut's item (a planner, a remote, a wire: ALT + D and the like, which no custom input blocks) taken
-- out of the cursor and the command tool given back: the commander has no use for them, and one left the tool gone, the
-- author, 2026-12-05.)
function view.on_cursor_changed(e)
  local p = game.get_player(e.player_index)
  if not p then return end
  local cs = p.cursor_stack
  if cs and cs.valid_for_read and cs.name:sub(1, 4) ~= "ert-" then cs.clear() end
  give_tool(p)
end

return view
