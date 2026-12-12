-- Finds the player whose fight the mod follows, which is the one the camera follows.
-- That is your own character, or the teammate you watch while you are dead or wait to be rescued.
-- The game's own music follows the same player.

local WatchedPlayer = {}

-- The unit of the watched player, or nil while there is none, as on a loading screen.
-- Call only in a level, since asking for the local player before the network is up crashes the game, as on the title screen.
-- That crash happens in the engine, so no pcall catches it.
function WatchedPlayer.unit()
	local player = Managers.player and Managers.player:local_player(1)
	if not player then
		return nil
	end

	local camera_unit = player.camera_handler and player.camera_handler:camera_follow_unit()
	local player_unit_spawn = Managers.state.player_unit_spawn
	if camera_unit and player_unit_spawn and player_unit_spawn:is_player_unit(camera_unit) then
		return camera_unit
	end

	-- The camera follows no player during a cutscene.
	return player.player_unit
end

return WatchedPlayer
