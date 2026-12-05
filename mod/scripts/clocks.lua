-- The top weapons' clocks (the UI pass, 2026-11-29: C&C shows every side's superweapon countdown at the screen's top):
-- a strip at the top middle, a line a side whose top weapon stands, its weapon's name and its time left or READY;
-- one's own in green, an enemy's in red. Shown while the sidebar is. Each second.
local shared = require("shared")
local powers = require("scripts.powers")
local words = require("scripts.words")

local clocks = {}

local function mmss(s) return string.format("%d:%02d", math.floor(s / 60), s % 60) end

function clocks.refresh(p)
  local side = p.gui.screen.ert_side
  local f = p.gui.screen.ert_clocks
  local lines = {}
  for _, force in pairs(game.forces) do
    local w = powers.strike_wait(force.name)
    if w then
      local mine = force == p.force
      local who = mine and {"ert.clock-you"} or words.side(force)
      lines[#lines + 1] = {caption = {"ert.clock-" .. powers.kind_of(force.name), who, w == 0 and {"ert.clock-ready"} or mmss(w)},
        colour = mine and {0.55, 1, 0.55} or {1, 0.45, 0.4}, mine = mine}
    end
  end
  table.sort(lines, function(a, b) return a.mine and not b.mine end)
  if #lines == 0 or not (side and side.valid and side.visible) then
    if f then f.destroy() end
    return
  end
  if not f then
    f = p.gui.screen.add{type = "frame", name = "ert_clocks", direction = "vertical", style = "slot_window_frame"}
    f.style.padding = {4, 12, 4, 12}
  end
  if #f.children ~= #lines then
    f.clear()
    for i = 1, #lines do f.add{type = "label", name = "ert_clock_" .. i} end
  end
  for i, l in ipairs(lines) do
    local lab = f["ert_clock_" .. i]
    lab.caption = l.caption
    lab.style.font, lab.style.font_color = "default-large-bold", l.colour
  end
  local res, scale = p.display_resolution, p.display_scale
  f.location = {x = math.floor(res.width / 2 - 130 * scale), y = math.floor(8 * scale)}
end

function clocks.tick(tick)
  if tick % 60 ~= 33 then return end
  for _, p in pairs(game.connected_players) do clocks.refresh(p) end
end

return clocks
