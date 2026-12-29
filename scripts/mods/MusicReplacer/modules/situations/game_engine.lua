-- The engine functions the mod uses, and the only place that reaches the engine's audio and settings tables.
-- The mod's luacheck settings leave those tables out, so using one directly in another file fails the check.
-- game_check.lua looks for every function in the list at startup, so a new one is checked with nothing else to add.
-- One that a game update has removed does nothing and returns nothing, so only what needs it stops.

local GameEngine = {}

-- Each is called as GameEngine.<name>, with the engine's own arguments.
-- The mod hooks trigger_resource_event instead of calling it.
GameEngine.FUNCTIONS = {
	{ table_name = "Application", name = "user_setting" },
	{ table_name = "Wwise", name = "set_state" },
	{ table_name = "Wwise", name = "set_parameter" },
	{ table_name = "WwiseWorld", name = "get_global_parameter" },
	{ table_name = "WwiseWorld", name = "is_playing" },
	{ table_name = "WwiseWorld", name = "pause_event" },
	{ table_name = "WwiseWorld", name = "resume_event" },
	{ table_name = "WwiseWorld", name = "stop_event" },
	{ table_name = "WwiseWorld", name = "trigger_resource_event" },
}

local table_names = {} -- Function name -> the engine table it belongs to.

-- It is looked up on every call, since another mod can hook the function and replace it at any time.
local function find_function(name)
	local engine_table = rawget(_G, table_names[name])
	local engine_function = engine_table and engine_table[name]
	return type(engine_function) == "function" and engine_function or nil
end

for _, entry in ipairs(GameEngine.FUNCTIONS) do
	table_names[entry.name] = entry.table_name
	GameEngine[entry.name] = function(...)
		local engine_function = find_function(entry.name)
		if engine_function then
			return engine_function(...)
		end
	end
end

-- True while the game still has the function called `name` in the list.
function GameEngine.has(name)
	return find_function(name) ~= nil
end

return GameEngine
