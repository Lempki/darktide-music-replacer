-- Tells whether you are spectating, from the game's camera, and whom the camera shows then.
-- You spectate from the moment the camera leaves your body after you die until you control your character again, or the level ends.
-- That covers watching a teammate and waiting to be rescued, when the camera shows your own character or a teammate.
-- It knows nothing about music, only reads the camera, and never logs a player's name.

local Spectating = {}

local log = function() end -- It does nothing unless Spectating.init is given a real logger.
local log_detail = function() end -- Lines only Detailed Logging writes, given as options.detail.
local reported_failures = {} -- Error text -> true, so a failure that repeats every update is logged once.

-- The unit the camera shows while you spectate, or nil while you do not.
local watched_unit = nil
-- Who that unit is, "you", "a teammate", or "a bot", or nil while you do not spectate.
local watched_who = nil
-- The seconds since spectating last started or stopped, or nil before it first started.
-- The log gives it with each change, which shows how long you spectated and how long you played in between.
local seconds_since_change = nil

-- Returns the unit the camera shows and who that is, "you", "a teammate", or "a bot", or nil while you do not spectate.
local function read_from_game()
	-- The level comes first, since asking for the local player before the network is up crashes the game, as on the title screen.
	-- That crash happens in the engine, so the pcall around this reader cannot catch it.
	local extension_manager = Managers.state and Managers.state.extension
	if not extension_manager or not extension_manager:has_system("side_system") then
		return nil
	end

	local player = Managers.player:local_player(1)
	local camera_handler = player and player.camera_handler
	-- The game's camera observes once your body is gone and while you wait to be rescued.
	-- While your body lies there, it is in a mode of its own, so the first seconds after you die are not spectating.
	if not (camera_handler and camera_handler:is_observing()) then
		return nil
	end

	-- Before your first spawn in a level the camera observes too, but follows no one.
	local unit = camera_handler:camera_follow_unit()
	local player_unit_spawn = Managers.state.player_unit_spawn
	if not (unit and player_unit_spawn and player_unit_spawn:is_player_unit(unit)) then
		return nil
	end

	local owner = player_unit_spawn:owner(unit)
	if owner == player then
		return unit, "you"
	end
	if owner:is_human_controlled() then
		return unit, "a teammate"
	end
	return unit, "a bot"
end

local read = read_from_game

local function log_change(unit, who)
	if not unit then
		log_detail(string.format("[spectate] spectating ended, after %.1fs", seconds_since_change))
	elseif not watched_unit then
		if seconds_since_change then
			log_detail(string.format("[spectate] spectating started, watching %s, %.1fs after it last ended", who, seconds_since_change))
		else
			log_detail(string.format("[spectate] spectating started, watching %s", who))
		end
	elseif who == "a teammate" and watched_who == "a teammate" then
		log_detail("[spectate] now watching another teammate")
	else
		log_detail(string.format("[spectate] now watching %s", who))
	end
end

-- Call once from the main mod file's top level.
-- `options.detail`, if given, receives the lines only Detailed Logging writes.
-- `options.read()`, if given, stands in for the game in the specs.
function Spectating.init(logger, options)
	log = logger or log
	options = options or {}
	log_detail = options.detail or log_detail
	read = options.read or read_from_game
end

-- Call every update with the seconds since the last one. Returns true while you spectate.
-- A failure to read the game is logged once for each kind, and counts as not spectating.
function Spectating.update(dt)
	local ok, unit, who = pcall(read)
	if not ok then
		local text = tostring(unit)
		if not reported_failures[text] then
			reported_failures[text] = true
			log("[spectate] could not read the camera: " .. text)
		end
		unit = nil
	end

	if seconds_since_change then
		seconds_since_change = seconds_since_change + dt
	end
	if unit == watched_unit then
		return unit ~= nil
	end

	log_change(unit, who)
	-- A switch to another player within spectating keeps the time since spectating started.
	if not (unit and watched_unit) then
		seconds_since_change = 0
	end
	watched_unit = unit
	watched_who = who
	return unit ~= nil
end

return Spectating
