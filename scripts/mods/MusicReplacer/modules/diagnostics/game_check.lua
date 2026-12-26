-- Hooks the game's functions for the mod, and notices when a game update has removed something the mod relies on.
-- Each part that is gone is named in the log, and the player gets one message for all of them.
-- The rest of the mod keeps working without it.

local WatchedPlayer = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/watched_player")
local GameEngine = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/game_engine")

local GameCheck = {}

-- The game's state that starts once a level has all its parts, and ends with the level.
GameCheck.LEVEL_STATE = "GameplayStateRun"

-- The parts of a level that the mod reads through the game's extension manager, by the game's names for them.
-- The modules that read them take a missing one for no level, so only this check tells the two apart.
local LEVEL_SYSTEMS = { "side_system", "dialogue_system", "mission_objective_system", "cinematic_scene_system" }

local mod = nil
local log = function() end -- It does nothing unless GameCheck.init is given a real logger.
local tell_player = nil -- Shows the player's message, once GameCheck.start has set it.

local late_hooks = {} -- The hooks on classes the game had not loaded yet, as { class_name, method }.
local is_level_checked = false
local reported_parts = {} -- The name of each part reported as gone -> true, since a hooked engine function is found both ways.
local is_part_missing = false
local is_player_told = false

local function tell_player_once()
	if is_part_missing and tell_player and not is_player_told then
		is_player_told = true
		tell_player()
	end
end

local function report(text)
	is_part_missing = true
	log("[check] " .. text)
end

local function report_missing(part_name)
	if reported_parts[part_name] then
		return
	end
	reported_parts[part_name] = true
	report(string.format("the game no longer has %s, which the mod relies on", part_name))
end

-- The game's class or engine table called `class_name`, or nil while the game has not loaded it.
-- It is looked up as DMF does, and read raw, since the mod loader's CLASS returns the name itself for a class it does not know.
local function find_class(class_name)
	return rawget(_G, class_name) or rawget(CLASS, class_name)
end

local function has_method(class_name, method)
	local class = find_class(class_name)
	return class ~= nil and type(class[method]) == "function"
end

-- Whether to pass a hook on to DMF, which hooks a class the game has not loaded yet once it loads.
-- Such a hook is checked in the first level instead.
local function can_hook(class_name, method)
	if not find_class(class_name) then
		late_hooks[#late_hooks + 1] = { class_name = class_name, method = method }
		return true
	end
	if not has_method(class_name, method) then
		report_missing(class_name .. "." .. method)
		return false
	end
	return true
end

-- Call once from the main mod file's top level, before any hook.
function GameCheck.init(mod_instance, logger)
	mod = mod_instance
	log = logger or log
end

-- The same as DMF's mod:hook, with the class given by its name.
function GameCheck.hook(class_name, method, handler)
	if can_hook(class_name, method) then
		mod:hook(class_name, method, handler)
	end
end

-- The same as DMF's mod:hook_safe, with the class given by its name.
function GameCheck.hook_safe(class_name, method, handler)
	if can_hook(class_name, method) then
		mod:hook_safe(class_name, method, handler)
	end
end

-- Call when the mod could not set up something in the game's code, with what failed and its error in `text`.
-- It counts as a part that is gone, so the player gets the same message.
function GameCheck.report_failure(text)
	report(text)
	tell_player_once()
end

-- Call once every hook is installed and the on-screen messages can show.
-- The engine has its functions from the start, so they are checked here.
-- `listener` is called with no arguments, at most once, when a part is gone.
function GameCheck.start(listener)
	for _, entry in ipairs(GameEngine.FUNCTIONS) do
		if not GameEngine.has(entry.name) then
			report_missing(entry.table_name .. "." .. entry.name)
		end
	end
	tell_player = listener
	tell_player_once()
end

-- Call each time a level has started, the hub included. Only the first one is checked, since the game's code stays the same after it.
-- The game adds a level's systems over several frames, so an earlier call would report systems that are still on their way.
function GameCheck.check_level()
	if is_level_checked then
		return
	end
	is_level_checked = true

	for _, hook in ipairs(late_hooks) do
		if not has_method(hook.class_name, hook.method) then
			report_missing(hook.class_name .. "." .. hook.method)
		end
	end
	-- context.lua waits for the event manager to register the boss events, so without it that never happens.
	if not Managers.event then
		report_missing("Managers.event")
	end
	local extension_manager = Managers.state.extension
	for _, system_name in ipairs(LEVEL_SYSTEMS) do
		if not (extension_manager and extension_manager:has_system(system_name)) then
			report_missing(system_name)
		end
	end
	tell_player_once()
end

-- Call each time a level ends, while the game still has its systems and units.
-- The first level is checked here when its start went by unnoticed, as when a game update has renamed the state the check waits for.
-- The game ends a level that was left during its loading too, which lacks the systems still on their way.
-- The player has no character yet in such a level, so it is passed over.
function GameCheck.on_level_end()
	if is_level_checked or not WatchedPlayer.unit() then
		return
	end
	if not find_class(GameCheck.LEVEL_STATE) then
		report_missing(GameCheck.LEVEL_STATE)
	end
	GameCheck.check_level()
end

return GameCheck
