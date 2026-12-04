-- Reads how far from the player each enemy is that has a target, which means it is after the player's team.
-- It knows nothing about music, and only reports what the game sends to every player.
-- Enemy AI runs on the server, which sends each enemy's target to every player, so this works in someone else's game too.

local Enemies = {}

-- The game counts the enemies near a player once a second for its own music, so twice a second follows a fight as closely.
local POLL_SECONDS = 0.5

local log = function() end -- It does nothing unless Enemies.init is given a real logger.
local read_distances -- Reads the game, as set below, or stands in for it in the specs.

local poll_seconds_left = 0
local reported_failures = {} -- Error text -> true, so a failure that repeats every poll is logged once.

-- Whether the game has given `unit` a target, as it syncs it to every player.
local function has_target(unit, unit_spawner, game_session)
	local game_object_id = unit_spawner:game_object_id(unit)
	if not game_object_id or not GameSession.has_game_object_field(game_session, game_object_id, "target_unit_id") then
		return false
	end

	local target_id = GameSession.game_object_field(game_session, game_object_id, "target_unit_id")
	return target_id ~= nil and target_id ~= NetworkConstants.invalid_game_object_id
end

-- The distance from the player of every enemy with a target, or nil while the player has no unit to measure from, as on a loading screen.
local function read_distances_from_game()
	-- The level comes first, since asking for the local player before the network is up crashes the game, as on the title screen.
	-- That crash happens in the engine, so the pcall around this reader cannot catch it.
	local extension_manager = Managers.state and Managers.state.extension
	if not extension_manager or not extension_manager:has_system("side_system") then
		return nil
	end

	local player = Managers.player and Managers.player:local_player(1)
	local player_unit = player and player.player_unit
	if not player_unit then
		return nil
	end

	local side = extension_manager:system("side_system").side_by_unit[player_unit]
	local unit_spawner = Managers.state.unit_spawner
	local game_session = Managers.state.game_session and Managers.state.game_session:game_session()
	if not (side and unit_spawner and game_session) then
		return nil
	end

	local distances = {}
	-- POSITION_LOOKUP holds vectors that only stay valid within the game's own update, so the mod asks each unit for its position.
	local player_position = Unit.world_position(player_unit, 1)
	local minions = side:alive_units_by_tag("enemy", "minion")
	for index = 1, minions.size do
		local unit = minions[index]
		if has_target(unit, unit_spawner, game_session) then
			distances[#distances + 1] = Vector3.distance(Unit.world_position(unit, 1), player_position)
		end
	end

	return distances
end

read_distances = read_distances_from_game

-- Call once from the main mod file's top level.
-- `options.read()`, if given, stands in for the game in the specs.
function Enemies.init(logger, options)
	log = logger or log
	options = options or {}
	read_distances = options.read or read_distances_from_game
end

-- Call every update.
-- Returns the distances in meters of the enemies after the player's team each time it reads them, else nil.
-- It returns false while there is nothing to read, as on a loading screen.
-- A failure to read the game is logged once for each kind, and counts as nothing to read.
function Enemies.update(dt)
	poll_seconds_left = poll_seconds_left - dt
	if poll_seconds_left > 0 then
		return nil
	end
	poll_seconds_left = POLL_SECONDS

	local ok, distances = pcall(read_distances)
	if not ok then
		local text = tostring(distances)
		if not reported_failures[text] then
			reported_failures[text] = true
			log("[enemies] could not read the enemies: " .. text)
		end
		return false
	end

	return distances or false
end

return Enemies
