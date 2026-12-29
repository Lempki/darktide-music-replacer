-- A fake of the engine and DMF surface the mod touches, so its modules load and run under plain LuaJIT.
-- FakeEngine.new() installs fresh globals and returns an engine object to drive the fakes and inspect what the mod did.
-- Call it at the start of every test, since the mod's modules keep their state at file level.

local FakeEngine = {}
FakeEngine.__index = FakeEngine

local MOD_NAME = "MusicReplacer"
local MISSION_TEMPLATES = "scripts/settings/mission/mission_templates"
local CIRCUMSTANCE_TEMPLATES = "scripts/settings/circumstance/circumstance_templates"
local LIVE_EVENTS = "scripts/settings/live_event/live_events"
local HAVOC = "scripts/utilities/havoc"

-- Every Wwise state group starts at this value in the game.
local DEFAULT_GROUP_STATE = "None"

-- Matches the game's WwiseGameSyncManager._set_state, which ignores a repeat of the current state.
local function new_wwise_game_sync_manager(engine)
	local Manager = {}

	function Manager._set_state(self, group_name, new_state)
		if self._wwise_state_group_states[group_name] ~= new_state then
			self._wwise_state_group_states[group_name] = new_state
			engine.send_state(group_name, new_state)
		end
	end

	-- The game calls it as a level ends. Here it only gives the mod's hook something to run after.
	function Manager.on_gameplay_shutdown() end

	local states = setmetatable({}, { __index = function() return DEFAULT_GROUP_STATE end })

	engine.wwise_game_sync = setmetatable({ _wwise_state_group_states = states, _wwise_world = {} }, { __index = Manager })

	return Manager
end

-- Each widget's default from MusicReplacer_data.lua, by setting ID, read once per engine.
local function widget_defaults(engine)
	if not engine.defaults then
		engine.defaults = {}
		local data = engine.mod:io_dofile(MOD_NAME .. "/scripts/mods/" .. MOD_NAME .. "/MusicReplacer_data")

		local function collect(widgets)
			for _, widget in ipairs(widgets or {}) do
				if widget.default_value ~= nil then
					engine.defaults[widget.setting_id] = widget.default_value
				end
				collect(widget.sub_widgets)
			end
		end
		collect(data.options.widgets)
	end
	return engine.defaults
end

local function new_mod(engine)
	local mod = { name = MOD_NAME }

	-- DMF keeps one hook per method for each mod, so a second install on the same method is an error here.
	-- Like DMF, it takes an object's name too, and looks it up in the globals, then among the game's classes.
	-- DMF keeps a hook on a class the game has not loaded yet, and installs it once the class loads, as load_class() does here.
	-- Only a class the engine's `missing` option leaves out can be unloaded, so a misspelled name still fails.
	function mod:hook(object, method, handler)
		if type(object) == "string" then
			local class_name = object
			object = rawget(_G, class_name) or CLASS[class_name]
			if not object and engine.missing[class_name] == true then
				engine.delayed_hooks[#engine.delayed_hooks + 1] = { class_name = class_name, method = method, handler = handler }
				return
			end
		end
		assert(type(object) == "table", "the fake mod:hook finds no object to hook")

		for _, hook in ipairs(engine.hooks) do
			if hook.object == object and hook.method == method then
				error("second hook on method " .. method, 2)
			end
		end

		local original = object[method]
		assert(type(original) == "function", "no method to hook: " .. tostring(method))

		object[method] = function(...)
			return handler(original, ...)
		end
		engine.hooks[#engine.hooks + 1] = { object = object, method = method }
	end

	-- Like DMF's, a safe hook runs after the original with the same arguments, and cannot change what the original returns.
	function mod:hook_safe(object, method, handler)
		self:hook(object, method, function(original, ...)
			local results = { original(...) }
			handler(...)
			return unpack(results)
		end)
	end

	-- DMF writes every widget's default into the settings before the mod's script runs, so a setting never set reads as its default.
	function mod:get(setting_id)
		local value = engine.settings[setting_id]
		if value == nil then
			value = widget_defaults(engine)[setting_id]
		end
		return value
	end

	-- Like DMF's, stores the value, and calls the mod's on_setting_changed when `notify_mod` is true.
	function mod:set(setting_id, value, notify_mod)
		engine.settings[setting_id] = value
		if notify_mod then
			self.on_setting_changed(setting_id)
		end
	end

	-- DMF returns the string in the game's language, formatted with any arguments.
	-- The fake marks the ID and the arguments instead, so a spec can see which was asked for.
	function mod:localize(text_id, ...)
		if select("#", ...) == 0 then
			return "<" .. text_id .. ">"
		end

		local arguments = {}
		for index = 1, select("#", ...) do
			arguments[index] = tostring(select(index, ...))
		end
		return "<" .. text_id .. ": " .. table.concat(arguments, ", ") .. ">"
	end

	function mod:get_metadata(key)
		return engine.metadata[key]
	end

	-- DMF keeps these through a mod reload. Here they last as long as the engine.
	function mod:persistent_table(name)
		engine.persistent_tables[name] = engine.persistent_tables[name] or {}
		return engine.persistent_tables[name]
	end

	-- Unlike DMF, a load error is raised, so a broken module fails its spec instead of returning nil.
	-- A module named in the engine's `modules` option is returned instead of loading the real file.
	function mod:io_dofile(path)
		local stand_in = engine.modules[path:match("([^/]+)$")]
		if stand_in then
			return stand_in
		end

		local module_path = path:gsub("^" .. MOD_NAME .. "/", "")
		local file = package.searchpath(module_path, package.path)
		assert(file, "module not found: " .. path)

		return dofile(file)
	end

	-- Like DMF, formats the message with its arguments, and replaces a message that fails to format with the formatting error.
	-- notify is DMF's toast notification, which it formats the same way.
	for _, level in ipairs({ "echo", "info", "warning", "error", "notify" }) do
		mod[level] = function(_, message, ...)
			local ok, text = pcall(string.format, tostring(message), ...)
			engine.messages[#engine.messages + 1] = { level = level, text = ok and text or "(logging) string.format: " .. text }
		end
	end

	return mod
end

local function new_event_manager(engine)
	local events = {}

	function events:register(object, event_name, method_name)
		if event_name == engine.refused_event then
			engine.refused_registrations = engine.refused_registrations + 1
			error("the event manager refuses " .. event_name)
		end
		engine.event_listeners[#engine.event_listeners + 1] = { object = object, event_name = event_name, method_name = method_name }
	end

	function events:unregister(object, event_name)
		for index = #engine.event_listeners, 1, -1 do
			local listener = engine.event_listeners[index]
			if listener.object == object and listener.event_name == event_name then
				table.remove(engine.event_listeners, index)
			end
		end
	end

	return events
end

-- Options:
-- * `settings`: the values mod:get() returns, by setting ID.
-- * `user_settings`: the values Application.user_setting() returns, by name, such as the volume sliders.
-- * `mods`: other mods get_mod() returns, by name.
-- * `lua`: the Mods.lua table, for example `{ os = fake_os }`. Empty by default.
-- * `modules`: stand-ins for the mod's own modules, by file name, which mod:io_dofile() returns instead of the real ones.
-- * `metadata`: the values mod:get_metadata() returns, such as the version.
-- * `refused_event`: an event that Managers.event raises an error for when it is registered. `refused_registrations` counts the tries.
-- * `missing`: what the game does not have, by class or engine table name.
--   It is true for a class it has not loaded, or the name of a function that is gone.
function FakeEngine.new(options)
	options = options or {}

	local engine = setmetatable({
		settings = options.settings or {},
		user_settings = options.user_settings or {},
		hooks = {},
		delayed_hooks = {},
		missing = options.missing or {},
		refused_event = options.refused_event,
		refused_registrations = 0,
		messages = {},
		event_listeners = {},
		wwise_calls = {},
		-- The game sets its Music slider's parameter from the saved slider at boot.
		wwise_parameters = { options_music_slider = (options.user_settings or {}).options_music_slider or 100 },
		parameter_calls = {},
		started_events = {},
		stopped_events = {},
		-- The game's music is the first event of a launch, so its playing ID is 1.
		playing_ids = { true },
		paused_ids = {},
		modules = options.modules or {},
		metadata = options.metadata or {},
		persistent_tables = {},
		mission_templates = {},
	}, FakeEngine)

	engine.mod = new_mod(engine)

	-- Installs a hook on the class with that name, as context.lua is given it.
	engine.hook = function(class_name, method, handler)
		engine.mod:hook(class_name, method, handler)
	end

	local mods = { [MOD_NAME] = engine.mod }
	for name, other_mod in pairs(options.mods or {}) do
		mods[name] = other_mod
	end

	get_mod = function(name)
		return mods[name]
	end

	-- The game's own way to set a state, which goes on working when `missing` takes Wwise.set_state away, as after a rename.
	engine.send_state = function(group_name, state)
		engine.wwise_calls[#engine.wwise_calls + 1] = { group_name, state }
	end

	Wwise = {
		set_state = engine.send_state,
		set_parameter = function(name, value)
			engine.parameter_calls[#engine.parameter_calls + 1] = { name, value }
			engine.wwise_parameters[name] = value
		end,
	}

	Managers = {
		state = {},
		event = new_event_manager(engine),
	}

	-- Like the engine, starting an event returns a playing ID and a source ID.
	local last_event_id = 0
	WwiseWorld = {
		trigger_resource_event = function(_, event_name)
			last_event_id = last_event_id + 1
			engine.started_events[#engine.started_events + 1] = event_name
			return last_event_id, 1000 + last_event_id
		end,
		stop_event = function(_, playing_id)
			engine.stopped_events[#engine.stopped_events + 1] = playing_id
		end,
		get_global_parameter = function(_, name)
			return engine.wwise_parameters[name]
		end,
		is_playing = function(_, playing_id)
			return engine.playing_ids[playing_id] == true
		end,
		pause_event = function(_, playing_id)
			engine.paused_ids[playing_id] = true
		end,
		resume_event = function(_, playing_id)
			engine.paused_ids[playing_id] = nil
		end,
	}

	-- The game's group system, with the methods the mod hooks.
	local GroupSystem = {
		start_group_sfx = function() end,
		_remove_group = function() end,
		destroy = function() end,
	}

	-- The game's attack report manager, with the method the mod hooks.
	local AttackReportManager = {
		add_attack_result = function() end,
	}

	-- The game's player sound extension, with the method the mod hooks.
	local PlayerUnitFxExtension = {
		trigger_exclusive_wwise_event = function() end,
	}

	-- The game's player suppression extension, with the methods the mod hooks.
	-- The server adds to its count, and a player's machine takes the count the server sends.
	local PlayerSuppressionExtension = {
		add_suppression = function(self, hit_cost) self._num_suppression_hits = self._num_suppression_hits + hit_cost end,
		rpc_player_suppressed = function(self, _, _, num_suppression_hits) self._num_suppression_hits = num_suppression_hits end,
	}

	CLASS = {
		WwiseWorld = WwiseWorld,
		GroupSystem = GroupSystem,
		AttackReportManager = AttackReportManager,
		PlayerUnitFxExtension = PlayerUnitFxExtension,
		PlayerSuppressionExtension = PlayerSuppressionExtension,
		GameplayStateRun = {},
	}

	Application = {
		user_setting = function(_, name) return engine.user_settings[name] end,
	}

	-- Mods.lua.io and Mods.lua.os are left out by default, so no spec reaches the real file system by accident.
	Mods = { lua = options.lua or {} }

	CLASS.WwiseGameSyncManager = new_wwise_game_sync_manager(engine)
	Managers.wwise_game_sync = engine.wwise_game_sync

	-- The game's combat state group class, with the methods the mod hooks.
	-- _default_wwise_state follows the game's order, boss before horde before combat, from the music parameters it is given.
	CLASS.WwiseStateGroupCombat = {
		_default_wwise_state = function(self)
			local parameters = self._music_parameter_extension
			if parameters:boss_near() then
				return "boss"
			elseif parameters:horde_near() then
				return "horde_high"
			elseif parameters:intensity_percent() > 0 then
				return "normal"
			end
			return "None"
		end,
	}

	-- The game's font definitions, with the parts fonts.lua reads, as ui_fonts_definitions.lua has them.
	package.loaded["scripts/managers/ui/ui_fonts_definitions"] = {
		base_path = "content/ui/fonts/",
		custom_font = "darktide_custom_regular",
		FontTypes = { serif = "serif", sans_serif = "sans_serif" },
		locale_specific_fonts = {
			ja = { package = "packages/ui/fonts/slug_ja", sans_serif = "noto_sans_jp_bold", serif = "noto_sans_jp_black" },
			ko = { package = "packages/ui/fonts/slug_ko", sans_serif = "noto_sans_kr_bold", serif = "noto_sans_kr_black" },
			ru = { serif = "friz_quadrata", sans_serif = "proxima_nova_bold" },
			["zh-cn"] = { package = "packages/ui/fonts/slug_zh_cn", sans_serif = "noto_sans_sc_bold", serif = "noto_sans_sc_black" },
			["zh-tw"] = {
				package = "packages/ui/fonts/slug_zh_tw",
				sans_serif = { "noto_sans_tc_bold", "noto_sans_sc_bold" },
				serif = { "noto_sans_tc_black", "noto_sans_sc_black" },
			},
		},
	}

	-- The game's mission templates by mission name, filled by set_mechanism_mission().
	package.loaded[MISSION_TEMPLATES] = engine.mission_templates

	-- Some of the game's circumstances, with the names they have in its music.
	package.loaded[CIRCUMSTANCE_TEMPLATES] = {
		default = { wwise_state = "None" },
		darkness_01 = { wwise_state = "darkness_01" },
		toxic_gas_01 = { wwise_state = "ventilation_purge_01" },
		waves_of_specials_01 = { wwise_state = "None" },
		flash_mission_01 = {},
		hub_skulls = { wwise_state = "none" },
		rotten_armor = { wwise_state = "None" },
		rotten_armor_darkness = { wwise_state = "darkness_01" },
		saints_grudge_core_gas = { wwise_state = "ventilation_purge_01" },
		mutator_havoc_enraged = { wwise_state = "None" },
		mutator_havoc_rotten_armor = { wwise_state = "None" },
	}

	-- Some of the game's live events by their IDs.
	package.loaded[LIVE_EVENTS] = { darkness = {}, rotten_armor = {}, saints = {}, saints_grudge = {} }

	-- The game's reader of a Havoc run's data, for its circumstances, which are the text's fifth field.
	package.loaded[HAVOC] = {
		parse_data = function(havoc_data)
			local circumstances = {}
			for code in havoc_data:match("^[^;]*;[^;]*;[^;]*;[^;]*;([^;]*)"):gmatch("[^:]+") do
				circumstances[#circumstances + 1] = code
			end
			return { circumstances = circumstances }
		end,
	}

	for class_name, missing in pairs(engine.missing) do
		if missing == true then
			CLASS[class_name] = nil
		else
			local owner = CLASS[class_name] or rawget(_G, class_name)
			owner[missing] = nil
		end
	end

	return engine
end

-- Loads a fresh copy of a module from scripts/mods/MusicReplacer, the way the mod itself does.
function FakeEngine:load(module_name)
	return self.mod:io_dofile(MOD_NAME .. "/scripts/mods/" .. MOD_NAME .. "/" .. module_name)
end

-- Loads a class the `missing` option left out, with `methods`, and installs the hooks that waited for it, as DMF does.
-- DMF reports a hook on a method the class lacks and leaves it out, so such a hook is dropped here.
function FakeEngine:load_class(class_name, methods)
	CLASS[class_name] = methods
	for _, hook in ipairs(self.delayed_hooks) do
		if hook.class_name == class_name and methods[hook.method] then
			self.mod:hook(class_name, hook.method, hook.handler)
		end
	end
end

-- Sets a Wwise state group the way the game does, through any hooks the mod installed.
function FakeEngine:set_state(group_name, state)
	self.wwise_game_sync:_set_state(group_name, state)
end

-- Runs one tick of the game's combat state group with `parameters`, { boss_near, horde_near, intensity }, and sets the state it picks.
-- It goes through the mod's hooks, as the game does every tick.
function FakeEngine:combat_tick(parameters)
	local extension = {
		boss_near = function() return parameters.boss_near == true end,
		horde_near = function() return parameters.horde_near == true end,
		intensity_percent = function() return parameters.intensity or 0 end,
	}
	local combat_group = { _music_parameter_extension = extension }
	local state = CLASS.WwiseStateGroupCombat._default_wwise_state(combat_group)
	self:set_state("music_combat", state)
	return state
end

-- Sets a state group without going through any hook, as the game does while DMF has the mod's hooks disabled.
function FakeEngine:set_state_unseen(group_name, state)
	self.wwise_game_sync._wwise_state_group_states[group_name] = state
	self.send_state(group_name, state)
end

-- Sets every listed group again to the value it already has, as the game does on every tick.
function FakeEngine:reassert_states(group_names)
	for _, group_name in ipairs(group_names) do
		self:set_state(group_name, self.wwise_game_sync._wwise_state_group_states[group_name])
	end
end

-- Returns the value Wwise last received for a state group, from the game or from the mod.
-- That is the value the player hears, while the game's own manager can still hold the real one.
function FakeEngine:wwise_state(group_name)
	for index = #self.wwise_calls, 1, -1 do
		local call = self.wwise_calls[index]
		if call[1] == group_name then
			return call[2]
		end
	end

	return DEFAULT_GROUP_STATE
end

-- Sets the current mission name, or removes the mission manager when the name is nil, as before a level loads.
-- `fields`, if given, are added to the mission template, for example `{ is_hub = true }`.
function FakeEngine:set_mission(name, fields)
	if name == nil then
		Managers.state.mission = nil
		return
	end

	local template = { name = name }
	for key, value in pairs(fields or {}) do
		template[key] = value
	end

	Managers.state.mission = {
		mission_name = function() return name end,
		mission = function() return template end,
	}
end

-- Sets the category the game's mission objective system gives its active objectives, "mid_event", "end_event", or nil for none.
-- It installs only that system, as the event_category group reads it.
function FakeEngine:set_objective_event_type(event_type)
	local mission_objective_system = {
		objective_event_type = function() return event_type end,
	}
	Managers.state.extension = {
		has_system = function(_, name) return name == "mission_objective_system" end,
		system = function() return mission_objective_system end,
	}
end

-- Sets the mission the game's mechanism data names, as the client learns it on the way into a mission, with its template.
-- `fields`, if given, are added to the template, as in set_mission().
-- `havoc_data`, if given, is the text the data holds for a Havoc run.
-- `circumstance_name`, if given, is the game's own name for the mission's circumstance, "default" for none.
function FakeEngine:set_mechanism_mission(name, fields, havoc_data, circumstance_name)
	local template = { name = name }
	for key, value in pairs(fields or {}) do
		template[key] = value
	end

	self.mission_templates[name] = template
	Managers.mechanism = {
		mechanism_data = function()
			return { mission_name = name, havoc_data = havoc_data, circumstance_name = circumstance_name or "default" }
		end,
	}
end

-- Fires an event to every listener registered through Managers.event, which looks up the callback by method name.
function FakeEngine:fire_event(event_name, ...)
	for _, listener in ipairs(self.event_listeners) do
		if listener.event_name == event_name then
			listener.object[listener.method_name](listener.object, ...)
		end
	end
end

return FakeEngine
