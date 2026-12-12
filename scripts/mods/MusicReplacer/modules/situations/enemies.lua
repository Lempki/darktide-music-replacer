-- Reads each enemy that has a target, which means it is after the player's team.
-- For each, it reports how far it is from the player, and whether the player is its target.
-- The player is the one that watched_player.lua finds.
-- It knows nothing about music, and only reports what the game sends to every player.
-- Enemy AI runs on the server, which sends each enemy's target to every player, so this works in someone else's game too.
-- The server sends every enemy in the level, not only those near the player.

local WatchedPlayer = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/watched_player")

local Enemies = {}

-- The game counts the enemies near a player once a second for its own music, so twice a second follows a fight as closely.
local POLL_SECONDS = 0.5

local log = function() end -- It does nothing unless Enemies.init is given a real logger.
local read_enemies -- Reads the game, as set below, or stands in for it in the specs.

local poll_seconds_left = 0
local reported_failures = {} -- Error text -> true, so a failure that repeats every poll is logged once.

-- The value of the field `field` of the enemy with the game object ID `game_object_id`, as the game syncs it to every player.
-- Returns nil when the enemy has no such field.
local function field_of(game_session, game_object_id, field)
	if not GameSession.has_game_object_field(game_session, game_object_id, field) then
		return nil
	end
	return GameSession.game_object_field(game_session, game_object_id, field)
end

-- The game object ID of the player that the enemy targets, or nil while it has no target.
local function target_id_of(game_session, game_object_id)
	local target_id = field_of(game_session, game_object_id, "target_unit_id")
	if target_id == nil or target_id == NetworkConstants.invalid_game_object_id then
		return nil
	end
	return target_id
end

-- Each enemy with a target, as { distance = meters from the player, targets_you = true when the player is its target, group }.
-- `group` is the ID of the group the enemy spawned in, such as a horde's, or nil for an enemy with no group.
-- Returns nil while the player has no unit to measure from, as on a loading screen.
local function read_enemies_from_game()
	-- The level comes first, since asking for the local player before the network is up crashes the game, as on the title screen.
	-- That crash happens in the engine, so the pcall around this reader cannot catch it.
	local extension_manager = Managers.state and Managers.state.extension
	if not extension_manager or not extension_manager:has_system("side_system") then
		return nil
	end

	local player_unit = WatchedPlayer.unit()
	if not player_unit then
		return nil
	end

	local side = extension_manager:system("side_system").side_by_unit[player_unit]
	local unit_spawner = Managers.state.unit_spawner
	local game_session = Managers.state.game_session and Managers.state.game_session:game_session()
	if not (side and unit_spawner and game_session) then
		return nil
	end

	local enemies = {}
	-- POSITION_LOOKUP holds vectors that only stay valid within the game's own update, so the mod asks each unit for its position.
	local player_position = Unit.world_position(player_unit, 1)
	local minions = side:alive_units_by_tag("enemy", "minion")
	for index = 1, minions.size do
		local unit = minions[index]
		local game_object_id = unit_spawner:game_object_id(unit)
		local target_id = game_object_id and target_id_of(game_session, game_object_id)
		if target_id then
			enemies[#enemies + 1] = {
				distance = Vector3.distance(Unit.world_position(unit, 1), player_position),
				targets_you = unit_spawner:unit(target_id) == player_unit,
				group = field_of(game_session, game_object_id, "group_id"),
			}
		end
	end

	return enemies
end

read_enemies = read_enemies_from_game

-- Call once from the main mod file's top level.
-- `options.read()`, if given, stands in for the game in the specs.
function Enemies.init(logger, options)
	log = logger or log
	options = options or {}
	read_enemies = options.read or read_enemies_from_game
end

-- Call every update.
-- Returns the enemies after the player's team each time it reads them, as read_enemies_from_game describes them, else nil.
-- It returns false while there is nothing to read, as on a loading screen.
-- A failure to read the game is logged once for each kind, and counts as nothing to read.
function Enemies.update(dt)
	poll_seconds_left = poll_seconds_left - dt
	if poll_seconds_left > 0 then
		return nil
	end
	poll_seconds_left = POLL_SECONDS

	local ok, enemies = pcall(read_enemies)
	if not ok then
		local text = tostring(enemies)
		if not reported_failures[text] then
			reported_failures[text] = true
			log("[enemies] could not read the enemies: " .. text)
		end
		return false
	end

	return enemies or false
end

return Enemies
