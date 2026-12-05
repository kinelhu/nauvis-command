-- The keys panel (K): every key of the mod's, by what it does, in two columns; K again or its Close shuts it. The
-- player found the keys by being told them in chat; nothing in the game listed them.
local words = require("scripts.words")
local keys = {}

-- Each row a pair of locale keys, ert.keys-<id> (the key, its binding by __CONTROL__ so a rebound key reads right) and
-- ert.keys-<id>-do (what it does), in the order the player learns them.
local LIST = {
  "select", "order", "attack-move", "waypoint", "idle", "force-fire", "attack-mode", "stop", "guard", "scatter",
  "retreat", "select-kind", "stance", "patrol", "deploy", "board", "garrison", "pace", "groups", "quick",
  "side-left", "side-right", "sell-repair", "home", "alert", "keys",
}
keys.LIST = LIST

function keys.toggle(p)
  if p.gui.screen.ert_keys then p.gui.screen.ert_keys.destroy(); return false end
  local f = p.gui.screen.add{type = "frame", name = "ert_keys", caption = {"ert.keys-title"}, direction = "vertical"}
  local t = f.add{type = "table", name = "ert_keys_table", column_count = 2}
  t.style.horizontal_spacing, t.style.vertical_spacing = 16, 2
  for _, id in ipairs(LIST) do
    -- (A Grubstake player's own words where the Engineer's name its things: words.lua.)
    t.add{type = "label", name = "ert_keys_" .. id, caption = {"", "[font=default-semibold]", {words.key(p.force, "keys-" .. id)}, "[/font]"}}
    t.add{type = "label", name = "ert_keys_" .. id .. "_do", caption = {words.key(p.force, "keys-" .. id .. "-do")}}
  end
  f.add{type = "button", name = "ert_keys_close", caption = {"ert.keys-close"}}
  f.force_auto_center()
  return true
end

function keys.on_click(e)
  local el = e.element
  if el and el.valid and el.name == "ert_keys_close" then
    local p = game.get_player(e.player_index)
    if p and p.gui.screen.ert_keys then p.gui.screen.ert_keys.destroy() end
    return true
  end
  return false
end

return keys
