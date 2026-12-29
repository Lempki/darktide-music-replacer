-- Checks that game_check.lua names what the game no longer has, tells the player once, and leaves the rest of the mod running.
-- The whole mod is loaded, so the specs cover the hooks it really installs.

local MainHarness = require("tests.helpers.main_harness")

local LEVEL_SYSTEMS = { "side_system", "dialogue_system", "mission_objective_system", "cinematic_scene_system" }

local ENGINE_FUNCTIONS = {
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

local GROUP_SYSTEM_METHODS = { "start_group_sfx", "_remove_group", "destroy" }

-- The game's group system with every method the mod hooks, but the one named `missing_method`, if given.
local function new_group_system(missing_method)
	local methods = {}
	for _, method in ipairs(GROUP_SYSTEM_METHODS) do
		methods[method] = method ~= missing_method and function() end or nil
	end
	return methods
end

-- Gives the level an extension manager with every system the mod reads but the one named `missing_system`, if given.
local function load_level(missing_system)
	rawset(Managers.state, "extension", {
		has_system = function(_, name) return name ~= missing_system end,
		system = function() return {} end,
	})
end

-- Starts a level, as load_level() describes it.
local function start_level(harness, missing_system)
	load_level(missing_system)
	harness.mod.on_game_state_changed("enter", "GameplayStateRun")
end

-- Ends the level, as the game does before it takes the level's systems and units down.
-- The player has a character by then, unless `was_left_loading` is true.
local function end_level(harness, was_left_loading)
	local player = { player_unit = not was_left_loading and "player_unit" or nil }
	rawset(Managers, "player", { local_player = function() return player end })
	harness.engine.wwise_game_sync:on_gameplay_shutdown()
end

-- The parts the log names as gone, in order.
local function missing_parts(harness)
	local parts = {}
	for _, line in ipairs(harness.lines) do
		parts[#parts + 1] = line:match("^%[check%] the game no longer has (.+), which the mod relies on$")
	end
	return parts
end

local function count_messages(harness)
	local count = 0
	for index, text in ipairs(harness.on_screen_message.shown) do
		if text == "<error_game_updated>" then
			assert_equal(harness.on_screen_message.kinds[index], "error")
			count = count + 1
		end
	end
	return count
end

describe("game_check.lua at startup", function()
	it("reports nothing while the game has everything", function()
		local harness = MainHarness.new()
		start_level(harness)

		assert_deep_equal(missing_parts(harness), {})
		assert_equal(count_messages(harness), 0)
	end)

	it("names a function that is gone and shows the message, and the rest of the mod still plays", function()
		local harness = MainHarness.new({
			missing = { WwiseStateGroupCombat = "_default_wwise_state" },
			files = { hub = { { name = "h.mp3", duration = 100 } } },
		})
		harness.engine:set_state("music_game_state", "mission")
		harness.engine:set_state("music_zone", "hub")
		harness:settle()

		assert_deep_equal(missing_parts(harness), { "WwiseStateGroupCombat._default_wwise_state" })
		assert_equal(count_messages(harness), 1)
		assert_equal(harness:playing(), "hub/h.mp3")
	end)

	it("names each engine function that is gone once, and shows the message", function()
		for _, engine_function in ipairs(ENGINE_FUNCTIONS) do
			local harness = MainHarness.new({ missing = { [engine_function.table_name] = engine_function.name } })
			start_level(harness)

			assert_deep_equal(missing_parts(harness), { engine_function.table_name .. "." .. engine_function.name })
			assert_equal(count_messages(harness), 1)
		end
	end)

	it("shows the message for a part behind a setting that is off too", function()
		local harness = MainHarness.new({ settings = { combat_hits = "off" }, missing = { AttackReportManager = "add_attack_result" } })

		assert_equal(count_messages(harness), 1)
	end)
end)

describe("game_check.lua in the first level", function()
	it("names a class that never loads there, and not before", function()
		local harness = MainHarness.new({ missing = { PlayerUnitFxExtension = true } })
		assert_deep_equal(missing_parts(harness), {})
		assert_equal(count_messages(harness), 0)

		start_level(harness)

		assert_deep_equal(missing_parts(harness), { "PlayerUnitFxExtension.trigger_exclusive_wwise_event" })
		assert_equal(count_messages(harness), 1)
	end)

	it("reports nothing about a class that has loaded by then, whose hooks work", function()
		local harness = MainHarness.new({ missing = { GroupSystem = true } })
		harness.engine:load_class("GroupSystem", new_group_system())
		start_level(harness)
		CLASS.GroupSystem.start_group_sfx({}, 12, "wwise/events/minions/play_horde_group_sfx_poxwalkers")

		assert_deep_equal(missing_parts(harness), {})
		assert_equal(count_messages(harness), 0)
		assert_equal(harness:logged("[hordes] new group 12"), true)
	end)

	it("names a function that is gone from a class that loaded late", function()
		local harness = MainHarness.new({ missing = { GroupSystem = true } })
		harness.engine:load_class("GroupSystem", new_group_system("_remove_group"))
		start_level(harness)

		assert_deep_equal(missing_parts(harness), { "GroupSystem._remove_group" })
	end)

	it("checks the music manager there when the game has not loaded it at startup", function()
		local harness = MainHarness.new({ missing = { WwiseGameSyncManager = true } })
		assert_equal(count_messages(harness), 0)

		start_level(harness)

		assert_deep_equal(missing_parts(harness), { "WwiseGameSyncManager._set_state", "WwiseGameSyncManager.on_gameplay_shutdown" })
	end)

	it("names each level system that is gone", function()
		for _, system_name in ipairs(LEVEL_SYSTEMS) do
			local harness = MainHarness.new()
			start_level(harness, system_name)

			assert_deep_equal(missing_parts(harness), { system_name })
			assert_equal(count_messages(harness), 1)
		end
	end)

	it("names every level system when the game has no extension manager", function()
		local harness = MainHarness.new()
		harness.mod.on_game_state_changed("enter", "GameplayStateRun")

		assert_deep_equal(missing_parts(harness), LEVEL_SYSTEMS)
		assert_equal(count_messages(harness), 1)
	end)

	it("waits for the state in which a level has all its systems", function()
		local harness = MainHarness.new()
		harness.mod.on_game_state_changed("enter", "GameplayStateInit")
		harness.mod.on_game_state_changed("exit", "GameplayStateRun")

		assert_deep_equal(missing_parts(harness), {})
	end)

	it("shows one message per launch, and names each part once", function()
		local harness = MainHarness.new({ missing = { AttackReportManager = "add_attack_result", PlayerUnitFxExtension = true } })
		start_level(harness, "side_system")
		start_level(harness, "side_system")

		assert_deep_equal(missing_parts(harness), {
			"AttackReportManager.add_attack_result", "PlayerUnitFxExtension.trigger_exclusive_wwise_event", "side_system",
		})
		assert_equal(count_messages(harness), 1)
	end)
end)

describe("game_check.lua and the boss events", function()
	local FAILURE = "[check] the game's boss events could not be registered: "

	local function count_failures(harness)
		local count = 0
		for _, line in ipairs(harness.lines) do
			count = count + (line:find(FAILURE, 1, true) == 1 and 1 or 0)
		end
		return count
	end

	it("tries to register them once, logs the error, shows the message, and the rest of the mod still plays", function()
		local harness = MainHarness.new({
			refused_event = "boss_encounter_start",
			files = { hub = { { name = "h.mp3", duration = 100 } } },
		})
		harness.engine:set_state("music_game_state", "mission")
		harness.engine:set_state("music_zone", "hub")
		harness:settle()

		assert_equal(harness.engine.refused_registrations, 1)
		assert_equal(count_failures(harness), 1)
		assert_equal(count_messages(harness), 1)
		assert_equal(harness:playing(), "hub/h.mp3")
	end)

	it("never registers a boss fight's start without its end", function()
		local harness = MainHarness.new({ refused_event = "boss_encounter_end" })
		harness:tick(0.1)

		assert_deep_equal(harness.engine.event_listeners, {})
	end)

	it("names the event manager in the first level when the game has none", function()
		local harness = MainHarness.new()
		rawset(Managers, "event", nil)
		harness:tick(0.1)
		start_level(harness)

		assert_deep_equal(missing_parts(harness), { "Managers.event" })
		assert_equal(count_messages(harness), 1)
	end)
end)

describe("game_check.lua as the first level ends", function()
	it("names the state it waits for when the game has renamed it, and checks the level then", function()
		local harness = MainHarness.new({ missing = { GameplayStateRun = true, PlayerUnitFxExtension = true } })
		load_level("side_system")
		harness.mod.on_game_state_changed("enter", "GameplayStateRunRenamed")
		assert_deep_equal(missing_parts(harness), {})

		end_level(harness)

		assert_deep_equal(missing_parts(harness), {
			"GameplayStateRun", "PlayerUnitFxExtension.trigger_exclusive_wwise_event", "side_system",
		})
		assert_equal(count_messages(harness), 1)
	end)

	it("names the state once per launch", function()
		local harness = MainHarness.new({ missing = { GameplayStateRun = true } })
		load_level()
		end_level(harness)
		end_level(harness)

		assert_deep_equal(missing_parts(harness), { "GameplayStateRun" })
		assert_equal(count_messages(harness), 1)
	end)

	it("passes over a level that was left during its loading, whose systems were still on their way", function()
		local harness = MainHarness.new({ missing = { GameplayStateRun = true } })
		load_level("side_system")
		end_level(harness, true)
		assert_deep_equal(missing_parts(harness), {})

		load_level()
		end_level(harness)
		assert_deep_equal(missing_parts(harness), { "GameplayStateRun" })
	end)

	-- A mod reload in a level leaves the mod without the level's start.
	it("reports nothing when the mod missed the level's start and the game has everything", function()
		local harness = MainHarness.new()
		load_level()
		end_level(harness)

		assert_deep_equal(missing_parts(harness), {})
		assert_equal(count_messages(harness), 0)
	end)

	it("reports nothing more about a level that was checked as it started", function()
		local harness = MainHarness.new()
		start_level(harness)
		load_level("side_system")
		end_level(harness)

		assert_deep_equal(missing_parts(harness), {})
	end)
end)

-- The texts of the mod's errors that DMF shows, in order.
local function dmf_errors(harness)
	local texts = {}
	for _, message in ipairs(harness.engine.messages) do
		if message.level == "error" then
			texts[#texts + 1] = message.text
		end
	end
	return texts
end

describe("MusicReplacer.lua when the game has no place for the mod's elements", function()
	it("tells the player through DMF, once for the messages and the overlay", function()
		local harness = MainHarness.new()
		assert_deep_equal(dmf_errors(harness), {})

		harness.on_screen_message.options.on_unavailable()
		harness.overlay.options.on_unavailable()

		assert_deep_equal(dmf_errors(harness), { "<error_elements_unavailable>" })
	end)
end)

describe("MusicReplacer.lua when the game's dialogue, voice chat, and camera cannot be read", function()
	it("logs each failure once, without Detailed Logging too", function()
		local harness = MainHarness.new({ real_dialogue = true })
		rawset(Managers.state, "extension", {
			has_system = function() return true end,
			system = function() return {} end,
		})
		rawset(Managers, "player", {})
		rawset(Managers, "chat", {})

		harness:tick(0.1)
		harness:tick(0.1)

		for _, prefix in ipairs({ "[dialogue] could not read the dialogue playing: ", "[voice] could not read the voice chat: ",
			"[spectate] could not read the camera: " }) do
			local count = 0
			for _, line in ipairs(harness.lines) do
				count = count + (line:find(prefix, 1, true) == 1 and 1 or 0)
			end
			assert_equal(count, 1, prefix)
			for _, line in ipairs(harness.detail_lines) do
				assert_equal(line:find(prefix, 1, true), nil)
			end
		end
	end)
end)
