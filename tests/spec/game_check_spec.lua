-- Checks that game_check.lua names what the game no longer has, tells the player once, and leaves the rest of the mod running.
-- The whole mod is loaded, so the specs cover the hooks it really installs.

local MainHarness = require("tests.helpers.main_harness")

local LEVEL_SYSTEMS = { "side_system", "dialogue_system", "mission_objective_system", "cinematic_scene_system" }

local GROUP_SYSTEM_METHODS = { "start_group_sfx", "_remove_group", "destroy" }

-- The game's group system with every method the mod hooks, but the one named `missing_method`, if given.
local function new_group_system(missing_method)
	local methods = {}
	for _, method in ipairs(GROUP_SYSTEM_METHODS) do
		methods[method] = method ~= missing_method and function() end or nil
	end
	return methods
end

-- Starts a level whose extension manager has every system the mod reads but the one named `missing_system`, if given.
local function start_level(harness, missing_system)
	rawset(Managers.state, "extension", {
		has_system = function(_, name) return name ~= missing_system end,
		system = function() return {} end,
	})
	harness.mod.on_game_state_changed("enter", "GameplayStateRun")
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

	it("checks the engine's own function that the mod hooks too", function()
		local harness = MainHarness.new({ missing = { WwiseWorld = "trigger_resource_event" } })

		assert_deep_equal(missing_parts(harness), { "WwiseWorld.trigger_resource_event" })
		assert_equal(count_messages(harness), 1)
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
