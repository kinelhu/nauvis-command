-- EVA's lines (C&C's voice of the base), as text at the bottom left of the screen: construction complete, unit ready,
-- insufficient funds, low power and power restored, the base under attack, a unit lost. Each kind once per its
-- cooldown, the last LINES shown, each fading after LIFE seconds, each spoken (shared.VOICE) unless another line was
-- spoken in the last GAP seconds. (The engine's alert beeps are off.)
--   storage.eva = {[force] = {lines = {{text, tick}}, last = {[kind] = tick}, low}}
local sight = require("scripts.sight")

local shared = require("shared")

local eva = {}
local GAP = 1.5
local VOICED = {}
for _, k in ipairs(shared.VOICE) do VOICED[k] = true end
-- The announcer by the side's faction (the author, 2026-12-04: Grubstake's is the foreman, its radio voice): a
-- Grubstake side reads the foreman's words for each line he has (shared.FOREMAN) and hears his voice where it is
-- rendered, EVA's sound where it is not yet. Every other side hears EVA.
local FOREMAN = {}
for _, k in ipairs(shared.FOREMAN) do FOREMAN[k] = true end
local function foreman(force, key) return FOREMAN[key] and storage.faction and storage.faction[force] == "grubstake" end
-- A line's words for a side: {"ert.foreman-<key>"} or {"ert.eva-<key>"}, with its parameters.
function eva.text(force, key, ...) return {"ert." .. (foreman(force, key) and "foreman-" or "eva-") .. key, ...} end
-- A line's sound for a side: the foreman's where rendered, else EVA's; nil for a line without a voice.
function eva.sound(force, key)
  if foreman(force, key) and helpers.is_valid_sound_path("ert-foreman-" .. key) then return "ert-foreman-" .. key end
  if VOICED[key] then return "ert-voice-" .. key end
end

-- The red tier (the UI consult's 2.5): threats and losses, shown large at the top, spoken over a plain line; the rest
-- plain. RED's lines with a place draw a ring there for their side.
local RED = {attack = true, lost = true, low = true, massing = true, ["derrick-capture"] = true, ["derrick-lost"] = true,
  ["derrick-attack"] = true, ["engineer-attack"] = true, ["units-attack"] = true, ["structure-lost"] = true,
  ["approach-north"] = true, ["approach-south"] = true, ["approach-east"] = true, ["approach-west"] = true,
  ["enemy-uplink"] = true, ["enemy-strike"] = true}
eva.RED = RED

-- Spoken to the force's players, if the line has a voice and none spoke in the last GAP seconds; a red line is spoken
-- over a plain one (it drowned behind "Unit ready", the mechanics consult saw).
local function speak(e, force, key)
  local path = eva.sound(force, key)
  if not path then return end
  if e.spoke and game.tick - e.spoke < GAP * 60 and not (RED[key] and not e.spoke_red) then return end
  e.spoke, e.spoke_red = game.tick, RED[key] or false
  -- (What was played, a test's: the foreman's or EVA's.)
  e.heard = path
  for _, p in pairs(game.connected_players) do
    if p.force.name == force then p.play_sound{path = path} end
  end
end

local LINES, LIFE, RED_LIFE = 4, 5, 8
local COOLDOWN = {complete = 2, ready = 2, ["harvester-idle"] = 45, funds = 30, low = 5, restored = 5, attack = 25, lost = 10, massing = 60,
  ["derrick-capture"] = 8, ["derrick-captured"] = 3, ["derrick-lost"] = 5, ["pump-online"] = 2,
  ["derrick-attack"] = 20, ["engineer-attack"] = 15, ["units-attack"] = 25, ["structure-lost"] = 8, ["enemy-base"] = 1e9,
  ["new-options"] = 4, ["upgrade"] = 3, ["strike-ready"] = 5, ["approach-north"] = 40, ["approach-south"] = 40, ["approach-east"] = 40, ["approach-west"] = 40,
  ["enemy-uplink"] = 30, ["enemy-strike"] = 5, favour = 2, reinforcements = 5,
  ["favour-ready"] = 20, ["airstrike-inbound"] = 3, ["artillery-inbound"] = 3, ["recon-inbound"] = 3, ["supplies-inbound"] = 3,
  ["enemy-airstrike"] = 5, ["enemy-artillery"] = 5, ["enemy-tremor"] = 5, ["enemy-emp"] = 5, sabotaged = 10, ["drones-away"] = 3,
  ["mission-accomplished"] = 1e9, ["mission-failed"] = 1e9}
local GREEN, AMBER, REDC = "120,220,120", "255,200,80", "255,90,70"
local COLOUR = {complete = GREEN, ready = GREEN, funds = AMBER, low = REDC, restored = GREEN, attack = REDC, lost = "255,160,80",
  massing = REDC, ["derrick-capture"] = REDC, ["derrick-captured"] = GREEN, ["derrick-lost"] = "255,160,80", ["pump-online"] = GREEN,
  ["derrick-attack"] = REDC, ["engineer-attack"] = REDC, ["units-attack"] = REDC, ["structure-lost"] = "255,160,80",
  ["enemy-base"] = AMBER, ["new-options"] = GREEN, ["upgrade"] = GREEN, ["strike-ready"] = GREEN, ["approach-north"] = REDC, ["approach-south"] = REDC,
  ["approach-east"] = REDC, ["approach-west"] = REDC, ["favour-ready"] = GREEN, ["airstrike-inbound"] = GREEN,
  ["artillery-inbound"] = GREEN, ["recon-inbound"] = GREEN, ["supplies-inbound"] = GREEN, ["enemy-airstrike"] = REDC,
  ["enemy-artillery"] = REDC, ["enemy-tremor"] = REDC, ["enemy-emp"] = REDC, sabotaged = REDC, ["drones-away"] = GREEN,
  ["mission-accomplished"] = GREEN, ["mission-failed"] = REDC}

function eva.init() storage.eva = storage.eva or {} end

-- The messages kept (the UI pass, 2026-11-29: a line missed while looking away can be read again): the last HISTORY
-- of each side, its own list beside the fading `lines`.
local HISTORY = 8
local function keep(e, line)
  e.history = e.history or {}
  e.history[#e.history + 1] = line
  if #e.history > HISTORY then table.remove(e.history, 1) end
end

local function of(force)
  local e = storage.eva[force]
  if not e then e = {lines = {}, last = {}}; storage.eva[force] = e end
  return e
end

-- Whether a kind would be said now (its cooldown over): a caller that must look round before saying it asks first.
function eva.ready(force, kind)
  local e = of(force)
  return not (e.last[kind] and game.tick - e.last[kind] < (COOLDOWN[kind] or 5) * 60)
end

-- Where the last alert of a place was (SPACE takes the view there); the last line gets the place, and a red one a ring
-- on the world for its side, shrinking over 4 s.
function eva.at(force, pos)
  local e = of(force)
  e.last_at = {x = pos.x, y = pos.y}
  local l = e.lines[#e.lines]
  if l and l.tick == game.tick then
    l.pos = e.last_at
    if RED[l.kind] then
      for i = 0, 2 do
        rendering.draw_circle{color = {1, 0.25, 0.2, 0.8}, radius = 7 - i * 2, width = 3, filled = false, target = l.pos,
          surface = game.surfaces.nauvis, forces = {force}, time_to_live = 240 - i * 60, draw_on_ground = true}
      end
    end
  end
end
function eva.last_at(force) return of(force).last_at end

-- A mission's word on which of EVA's lines fit it (set by control.lua: the mission's eva_keeps): false silences one.
-- (Squatter's Rights has no base until the office is taken: "Low power" and "Favour available" over a squad of seven,
-- the author's play test, 2026-12-05.)
eva.keeps = nil
local function kept(force, kind) return not eva.keeps or eva.keeps(force, kind) end

function eva.say(force, kind, ...)
  if not kept(force, kind) then return false end
  local e = of(force)
  local t = game.tick
  if e.last[kind] and t - e.last[kind] < (COOLDOWN[kind] or 5) * 60 then return false end
  e.last[kind] = t
  e.lines[#e.lines + 1] = {text = eva.text(force, kind, ...), colour = COLOUR[kind] or AMBER, tick = t, kind = kind, red = RED[kind] or false}
  keep(e, e.lines[#e.lines])
  if #e.lines > LINES then table.remove(e.lines, 1) end
  e.said = e.said or {}
  e.said[kind] = (e.said[kind] or 0) + 1
  speak(e, force, kind)
  return true
end

-- The alert panel at the top centre (the UI consult's 2.5): red lines large, blinking their first 2 s, held RED_LIFE;
-- plain lines smaller, LIFE; a red line with a place shows SPACE's hint.
function eva.tick(tick)
  if tick % 15 ~= 9 then return end
  for _, p in pairs(game.connected_players) do
    local e = storage.eva[p.force.name]
    local f = p.gui.screen.ert_eva
    if not f then
      f = p.gui.screen.add{type = "flow", name = "ert_eva", direction = "vertical"}
      f.ignored_by_interaction = true
      f.style.horizontal_align = "center"
      f.style.width = 720
    end
    f.clear()
    -- (Red lines first, then plain, each in the order said: a threat under "Construction complete" read as the lesser.)
    local shown = {}
    for _, l in ipairs(e and e.lines or {}) do if l.red then shown[#shown + 1] = l end end
    for _, l in ipairs(e and e.lines or {}) do if not l.red then shown[#shown + 1] = l end end
    for i, l in ipairs(shown) do
      local age = tick - l.tick
      if age <= (l.red and RED_LIFE or LIFE) * 60 then
        local blink_off = l.red and age < 120 and (math.floor(age / 15) % 2 == 1)
        local text = {"", "[color=" .. (l.colour or AMBER) .. "]", l.text, "[/color]"}
        if l.red and l.pos then text = {"", text, "  [color=200,200,200][font=default-small]", {"ert.alert-space"}, "[/font][/color]"} end
        local lab = f.add{type = "label", name = "ert_eva_" .. i, caption = text, style = l.red and "ert_alert_red" or "ert_alert"}
        if blink_off then lab.style.font_color = {0, 0, 0, 0}; lab.caption = "" end
      end
    end
    local res, scale = p.display_resolution, p.display_scale
    -- (Below the top weapons' clocks when they show: 8 from the top, about 32 a line and the frame's 16.)
    local ck = p.gui.screen.ert_clocks
    local top = 70
    if ck and ck.valid then top = math.max(top, 8 + 16 + 32 * #ck.children + 10) end
    f.location = {x = math.floor((res.width - 720 * scale) / 2), y = math.floor(top * scale)}
    eva.log_panel(p, e)
  end
end

-- The messages panel: under the objectives, the last lines with their game time, the red ones red. Shown with the
-- objectives (a mission's), each refresh.
function eva.log_panel(p, e)
  local goals = p.gui.screen.ert_goals
  local f = p.gui.screen.ert_eva_log
  local h = e and e.history or {}
  if not (goals and goals.valid and goals.visible) or #h == 0 then
    if f then f.destroy() end
    return
  end
  if not f then
    f = p.gui.screen.add{type = "frame", name = "ert_eva_log", caption = {"ert.messages"}, direction = "vertical"}
    f.ignored_by_interaction = true
  end
  f.clear()
  for i = #h, 1, -1 do
    local l = h[i]
    local t = math.floor(l.tick / 60)
    f.add{type = "label", name = "ert_log_" .. i, caption = {"", string.format("[color=150,150,150]%d:%02d[/color]  ", math.floor(t / 60), t % 60),
      "[color=" .. (l.red and "255,110,90" or (l.colour or AMBER)) .. "]", l.text, "[/color]"}}.style.font = "default-small"
  end
  local scale = p.display_scale
  local gl = goals.location or {x = 12, y = 90}
  f.location = {x = gl.x, y = gl.y + math.floor((52 + 24 * #goals.children) * scale)}
end

-- Grubstake's foreman on the radio (the mechanics consult's item 3): a line to the player, in its own colour, spoken in
-- Grubstake's voice (the locale's "Grubstake:" lines: tools/voice). Each key once a minute, none within 20 s of another;
-- said only of what the player caused or can see (the callers' check).
local RADIO_GAP, RADIO_EACH = 20, 60
function eva.radio(force, key)
  local e = of(force)
  local t = game.tick
  e.radio = e.radio or {}
  if (e.radio_last and t - e.radio_last < RADIO_GAP * 60) or (e.radio[key] and t - e.radio[key] < RADIO_EACH * 60) then return false end
  e.radio_last, e.radio[key] = t, t
  e.lines[#e.lines + 1] = {text = {"ert.eva-" .. key}, colour = "230,170,90", tick = t, kind = "radio", red = false}
  keep(e, e.lines[#e.lines])
  if #e.lines > LINES then table.remove(e.lines, 1) end
  e.said = e.said or {}
  e.said[key] = (e.said[key] or 0) + 1
  speak(e, force, key)
  return true
end

-- A mission's own line (its voice): said once, when the mission says.
function eva.line(force, key, ...)
  local e = of(force)
  e.lines[#e.lines + 1] = {text = eva.text(force, key, ...), colour = "255,220,120", tick = game.tick, kind = "line", red = false}
  keep(e, e.lines[#e.lines])
  if #e.lines > LINES then table.remove(e.lines, 1) end
  e.said = e.said or {}
  e.said[key] = (e.said[key] or 0) + 1
  speak(e, force, key)
end

-- An enemy push gathering where the player can see it (the AI's telegraph, military.lua): "Enemy force massing". What
-- the player sees, never what the AI holds: its gathering point in the player's sight.
function eva.massing()
  for force, a in pairs(storage.ai or {}) do
    local p = a.push
    if p and p.state == "gather" and p.lane and a.enemy and sight.visible(a.enemy, p.lane.x, p.lane.y) then eva.say(a.enemy, "massing") end
  end
end

-- Power's turns, each second.
function eva.power(force, low)
  local e = of(force)
  -- (Silenced, its turns not kept either: a "Power restored" when the lines come back would answer nothing said.)
  if not kept(force, low and "low" or "restored") then e.low = nil; return end
  if low and not e.low then eva.say(force, "low") elseif e.low and not low then eva.say(force, "restored") end
  e.low = low
end

function eva.lines(force) local e = storage.eva[force]; return e and e.lines or {} end

return eva
