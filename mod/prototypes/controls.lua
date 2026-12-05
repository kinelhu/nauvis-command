-- The command tool (Landing Party's lp-command-tool, copied): drag selects, shift-drag adds. Orders come from custom
-- inputs on the right button (probe 3: a mouse-button-2 input consumes the tool's own right-drag), and the keys.
data:extend({
  {type = "selection-tool", name = "ert-command-tool", icon = "__base__/graphics/icons/spidertron-remote.png",
    flags = {"only-in-cursor", "not-stackable", "spawnable"}, hidden = true, stack_size = 1, subgroup = "other",
    select = {border_color = {0.4, 1, 0.4}, cursor_box_type = "copy", mode = {"same-force", "any-entity"}},
    alt_select = {border_color = {1, 0.8, 0.3}, cursor_box_type = "copy", mode = {"same-force", "any-entity"}},
    -- (Right-drag does nothing: the orders' input takes the right button. Without these the engine's own right-drag
    -- ran, "Resources cannot be deconstructed" over ore, the author heard it.)
    reverse_select = {border_color = {0.4, 0.7, 1}, cursor_box_type = "not-allowed", mode = {"nothing"}},
    alt_reverse_select = {border_color = {1, 0.4, 0.3}, cursor_box_type = "not-allowed", mode = {"nothing"}}},
  -- Cursor feedback (the consult's item 12): while Q or G is armed the cursor holds a tool of the mode's own, its border
  -- and mouse cursor its own; its click is the order's point.
  -- (Our own pictures: the system cursors, "crosshair" and "hand", failed in the window, SDL_CreateColorCursor, smoke.sh.)
  {type = "mouse-cursor", name = "ert-cursor-attack", filename = "__nauvis-command__/graphics/cursors/attack.png", hot_pixel_x = 16, hot_pixel_y = 16},
  {type = "mouse-cursor", name = "ert-cursor-guard", filename = "__nauvis-command__/graphics/cursors/guard.png", hot_pixel_x = 16, hot_pixel_y = 16},
  {type = "selection-tool", name = "ert-attack-tool", icon = "__base__/graphics/icons/submachine-gun.png", mouse_cursor = "ert-cursor-attack",
    flags = {"only-in-cursor", "not-stackable", "spawnable"}, hidden = true, stack_size = 1, subgroup = "other",
    select = {border_color = {1, 0.25, 0.2}, cursor_box_type = "not-allowed", mode = {"nothing"}},
    alt_select = {border_color = {1, 0.25, 0.2}, cursor_box_type = "not-allowed", mode = {"nothing"}}},
  {type = "selection-tool", name = "ert-guard-tool", icon = "__base__/graphics/icons/energy-shield-equipment.png", mouse_cursor = "ert-cursor-guard",
    flags = {"only-in-cursor", "not-stackable", "spawnable"}, hidden = true, stack_size = 1, subgroup = "other",
    select = {border_color = {0.3, 0.6, 1}, cursor_box_type = "copy", mode = {"same-force", "any-entity"}},
    alt_select = {border_color = {0.3, 0.6, 1}, cursor_box_type = "copy", mode = {"same-force", "any-entity"}}},
  -- Sell's and Repair's modes (the sidebar's buttons with no building selected, C&C's): each click on a building of the
  -- player's sells or repairs it, the mode kept until Escape.
  {type = "selection-tool", name = "ert-sell-tool", icon = "__base__/graphics/icons/coin.png", mouse_cursor = "ert-cursor-guard",
    flags = {"only-in-cursor", "not-stackable", "spawnable"}, hidden = true, stack_size = 1, subgroup = "other",
    select = {border_color = {1, 0.8, 0.2}, cursor_box_type = "not-allowed", mode = {"same-force", "any-entity"}},
    alt_select = {border_color = {1, 0.8, 0.2}, cursor_box_type = "not-allowed", mode = {"same-force", "any-entity"}}},
  {type = "selection-tool", name = "ert-repair-tool", icon = "__base__/graphics/icons/repair-pack.png", mouse_cursor = "ert-cursor-guard",
    flags = {"only-in-cursor", "not-stackable", "spawnable"}, hidden = true, stack_size = 1, subgroup = "other",
    select = {border_color = {0.3, 1, 0.4}, cursor_box_type = "copy", mode = {"same-force", "any-entity"}},
    alt_select = {border_color = {0.3, 1, 0.4}, cursor_box_type = "copy", mode = {"same-force", "any-entity"}}},
  -- The strike's mode (the sidebar's Strike, a power): the next click is its point.
  {type = "selection-tool", name = "ert-strike-tool", icon = "__base__/graphics/icons/artillery-targeting-remote.png", mouse_cursor = "ert-cursor-guard",
    flags = {"only-in-cursor", "not-stackable", "spawnable"}, hidden = true, stack_size = 1, subgroup = "other",
    select = {border_color = {0.4, 0.9, 1}, cursor_box_type = "not-allowed", mode = {"nothing"}},
    alt_select = {border_color = {0.4, 0.9, 1}, cursor_box_type = "not-allowed", mode = {"nothing"}}},
  -- The patrol's mode (ALT + P): the next click is the far end of the selection's patrol.
  {type = "selection-tool", name = "ert-patrol-tool", icon = "__base__/graphics/icons/submachine-gun.png", mouse_cursor = "ert-cursor-guard",
    flags = {"only-in-cursor", "not-stackable", "spawnable"}, hidden = true, stack_size = 1, subgroup = "other",
    select = {border_color = {0.4, 0.9, 1}, cursor_box_type = "not-allowed", mode = {"nothing"}},
    alt_select = {border_color = {0.4, 0.9, 1}, cursor_box_type = "not-allowed", mode = {"nothing"}}},
  -- A wall line's tool (scripts/walls.lua): its drag previewed through the pre-selection events, laid on release.
  {type = "selection-tool", name = "ert-wall-tool", icon = "__base__/graphics/icons/wall.png", mouse_cursor = "ert-cursor-guard",
    flags = {"only-in-cursor", "not-stackable", "spawnable"}, hidden = true, stack_size = 1, subgroup = "other",
    send_pre_selection_events = true,
    select = {border_color = {0.3, 1, 0.4, 0}, cursor_box_type = "not-allowed", mode = {"nothing"}},
    alt_select = {border_color = {0.3, 1, 0.4, 0}, cursor_box_type = "not-allowed", mode = {"nothing"}}},
  {type = "custom-input", name = "ert-order", key_sequence = "mouse-button-2", consuming = "game-only"},
  -- A favour's strip turned back while it is aimed (favours_ui.lua): the game's reverse-rotate. (Forward is R, the
  -- retreat's key, which turns it while a favour is aimed: control.lua.)
  {type = "custom-input", name = "ert-aim-rotate-back", key_sequence = "", linked_game_control = "reverse-rotate"},
  {type = "custom-input", name = "ert-order-attack-move", key_sequence = "SHIFT + mouse-button-2", consuming = "game-only"},
  -- Force-fire, C&C's: the selection attacks what is under the cursor, whoever's it is (a wall, a rock, its own side).
  {type = "custom-input", name = "ert-force-fire", key_sequence = "CONTROL + mouse-button-2", consuming = "game-only"},
  -- (No key of the vanilla shortcuts' (ALT + A, B, C, D, E, F, G, L, R, T, U, Y): "game-only" does not block them, the
  -- engine's actions run while paused, and ALT + D, deploy's key till 2026-12-05, put a deconstruction planner in the
  -- cursor, the author saw. Deploy U, repair ALT + Z, the stances ALT + Q and W.)
  {type = "custom-input", name = "ert-stop", key_sequence = "ALT + S", consuming = "game-only"},
  -- The selected building sold (half its price) or its repair turned on and off (scripts/upkeep.lua).
  {type = "custom-input", name = "ert-sell", key_sequence = "ALT + X", consuming = "game-only"},
  {type = "custom-input", name = "ert-repair", key_sequence = "ALT + Z", consuming = "game-only"},
  -- C&C's keys (docs/reviews/2026-11-28-prototype-consult.md, item 6): none on W, A, S or D, which pan remote view.
  {type = "custom-input", name = "ert-attack-mode", key_sequence = "Q", consuming = "game-only"},
  {type = "custom-input", name = "ert-stop-key", key_sequence = "F", consuming = "game-only"},
  {type = "custom-input", name = "ert-guard-mode", key_sequence = "G", consuming = "game-only"},
  {type = "custom-input", name = "ert-scatter", key_sequence = "X", consuming = "game-only"},
  {type = "custom-input", name = "ert-retreat", key_sequence = "R", consuming = "game-only"},
  {type = "custom-input", name = "ert-group-pace", key_sequence = "CONTROL + G", consuming = "game-only"},
  {type = "custom-input", name = "ert-stance-aggressive", key_sequence = "ALT + Q", consuming = "game-only"},
  {type = "custom-input", name = "ert-stance-guard", key_sequence = "ALT + W", consuming = "game-only"},
  {type = "custom-input", name = "ert-stance-hold-fire", key_sequence = "ALT + H", consuming = "game-only"},
  {type = "custom-input", name = "ert-patrol", key_sequence = "ALT + P", consuming = "game-only"},
  {type = "custom-input", name = "ert-deploy", key_sequence = "U", consuming = "game-only"},
  {type = "custom-input", name = "ert-keys", key_sequence = "K", consuming = "game-only"},
  {type = "custom-input", name = "ert-key-structures", key_sequence = "Z", consuming = "game-only"},
  {type = "custom-input", name = "ert-key-defenses", key_sequence = "C", consuming = "game-only"},
  {type = "custom-input", name = "ert-key-infantry", key_sequence = "V", consuming = "game-only"},
  {type = "custom-input", name = "ert-key-vehicles", key_sequence = "B", consuming = "game-only"},
  {type = "custom-input", name = "ert-waypoint", key_sequence = "ALT + mouse-button-2", consuming = "game-only"},
  {type = "custom-input", name = "ert-select-kind", key_sequence = "T", consuming = "game-only"},
  {type = "custom-input", name = "ert-view-home", key_sequence = "H", consuming = "game-only"},
  {type = "custom-input", name = "ert-next-idle", key_sequence = "I", consuming = "game-only"},
  {type = "custom-input", name = "ert-view-alert", key_sequence = "SPACE", consuming = "game-only"},
  -- The AI's debug panel (scripts/ai/panel.lua).
  {type = "custom-input", name = "ert-debug-panel", key_sequence = "CONTROL + SHIFT + B", consuming = "game-only"},
})
-- Control groups: CONTROL + N keeps the selection as group N, N selects it again (twice quickly: the view follows it).
-- (Landing Party recalled with ALT + N, its quickbar on the digits; this game hides the quickbar.)
for n = 1, 9 do
  data:extend({
    {type = "custom-input", name = "ert-group-keep-" .. n, key_sequence = "CONTROL + " .. n, consuming = "game-only", order = "b[group]-a" .. n},
    {type = "custom-input", name = "ert-group-" .. n, key_sequence = tostring(n), consuming = "game-only", order = "b[group]-b" .. n},
  })
end
data.raw["gui-style"].default.ert_card_hp_bar = {type = "progressbar_style", parent = "health_progressbar", width = 40,
  bar_width = 5, top_padding = 0, bottom_padding = 0}
