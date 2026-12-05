-- EVA's voice: a sound a line (shared.VOICE; the files made by scripts/voice.sh).
local shared = require("shared")
-- The units' answers: a sound a kind, its lines its variations.
for kind, lines in pairs(shared.ACKS) do
  local v = {}
  for n = 1, #lines do v[n] = {filename = "__nauvis-command__/sound/ack/" .. kind .. "-" .. n .. ".wav", volume = 0.8} end
  data:extend({{type = "sound", name = "ert-ack-" .. kind, category = "alert", variations = v}})
end
-- Each other voice's set (shared.VOICE_OF): ert-ack-<voice>-<kind>.
local voices = {}
for _, v in pairs(shared.VOICE_OF) do if v ~= "trooper" then voices[v] = true end end
for voice in pairs(voices) do
  for kind, lines in pairs(shared.ACKS) do
    local v = {}
    for n = 1, #lines do v[n] = {filename = "__nauvis-command__/sound/ack/" .. voice .. "/" .. kind .. "-" .. n .. ".wav", volume = 0.8} end
    data:extend({{type = "sound", name = "ert-ack-" .. voice .. "-" .. kind, category = "alert", variations = v}})
  end
end
for _, key in ipairs(shared.VOICE) do
  data:extend({{type = "sound", name = "ert-voice-" .. key, category = "alert", volume = 0.9,
    filename = "__nauvis-command__/sound/voice/" .. key .. ".wav"}})
end
-- Grubstake's announcer, the foreman (shared.FOREMAN): a sound for each line rendered so far, as the index lists them
-- (a sound's file must exist for the game to load); the rest fall back to EVA's at run time (eva.lua).
for _, key in ipairs(require("sound.voice.foreman.rendered")) do
  data:extend({{type = "sound", name = "ert-foreman-" .. key, category = "alert", volume = 0.9,
    filename = "__nauvis-command__/sound/voice/foreman/" .. key .. ".wav"}})
end
