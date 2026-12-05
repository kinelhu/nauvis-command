-- The mod's scenario: the mission screen first (the skirmish's setup screen while the campaign is hidden, shared.RELEASE,
-- the first release's); each mission is laid in place on the map the new game makes
-- (scripts/campaign.lua, scripts/missions/*).
script.on_event(defines.events.on_tick, function(e)
  if e.tick < 2 or storage.shown then return end
  local p = game.get_player(1)
  if not p then return end
  storage.shown = true
  remote.call("nauvis-command", "mission_screen", 1)
end)
