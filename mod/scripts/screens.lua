-- Full-screen screens (the menu pass, 2026-12-04; the UI consult's 3.5 and 3.6): the mission screen's successors, each a
-- frame over the whole window, laid out from one function on its making and on the two display events. While one is up
-- the HUD (sidebar, radar, objectives, cards, alerts, clocks) is hidden: it showed through the old dialogs, and its
-- buttons invited clicks on a game that had not begun or was over.
local screens = {}

-- The full-screen frames, each a module's: the mission screen (campaign.lua), the skirmish's setup and its loading card
-- (setup.lua), the end's banner and the score page (ending.lua).
screens.FULL = {"ert_missions", "ert_setup", "ert_loading", "ert_end", "ert_score"}
-- The HUD's elements, hidden under them.
screens.HUD = {"ert_side", "ert_radar", "ert_goals", "ert_cards", "ert_eva", "ert_eva_log", "ert_clocks", "ert_favours_bar",
  "ert_favours", "ert_keys", "ert_brief"}

function screens.covered(p)
  for _, n in ipairs(screens.FULL) do if p.gui.screen[n] then return true end end
  return false
end

-- The HUD shown or hidden for a player (shown only when no full screen is up).
function screens.hud(p)
  local show = not screens.covered(p)
  for _, n in ipairs(screens.HUD) do
    local el = p.gui.screen[n]
    if el and el.visible ~= show then el.visible = show end
  end
end

-- The window's size in GUI units (its pixels over its scale).
function screens.size(p)
  local r, s = p.display_resolution, p.display_scale
  return math.floor(r.width / s), math.floor(r.height / s)
end

-- A full-screen frame: made, placed at the corner, sized to the window; the HUD hidden under it.
function screens.open(p, name, style)
  if p.gui.screen[name] then p.gui.screen[name].destroy() end
  local f = p.gui.screen.add{type = "frame", name = name, style = style or "ert_plate", direction = "vertical"}
  screens.fit(f, p)
  screens.hud(p)
  return f
end

function screens.fit(f, p)
  local w, h = screens.size(p)
  f.location = {0, 0}
  f.style.width, f.style.height = w, h
end

function screens.close(p, name)
  if p.gui.screen[name] then p.gui.screen[name].destroy() end
  screens.hud(p)
end

-- Set by the screens' modules: their layout again for a player whose window changed (each re-makes its frame).
screens.relayout = {}
function screens.on_display_changed(e)
  local p = game.get_player(e.player_index)
  if not p then return end
  for _, n in ipairs(screens.FULL) do
    local f = p.gui.screen[n]
    if f then
      if screens.relayout[n] then screens.relayout[n](p) else screens.fit(f, p) end
    end
  end
end

-- A screen that pauses the game came up (the end's banner, the loading card ready): an event of the mod's own, raised
-- after the pause, so another mod or a test with a player (scripts/uitest.sh) can answer it; a script's on_tick stops
-- with the pause and would never see it.
screens.EVENT = script.generate_event_name()
function screens.shown(p, name)
  script.raise_event(screens.EVENT, {player_index = p.index, screen = name})
end

-- Each quarter second: the HUD kept hidden under a screen (a module that makes its element again makes it visible).
function screens.tick(tick)
  if tick % 15 ~= 3 then return end
  for _, p in pairs(game.connected_players) do if screens.covered(p) then screens.hud(p) end end
end

return screens
