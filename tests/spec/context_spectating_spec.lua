-- Pins how context.lua resolves Spectating, while you spectate after you die or wait to be rescued.
-- Spectating is skipped by default, so most specs set it to Custom.

local Harness = require("tests.helpers.context_harness")

local CUSTOM = { source_spectating = "custom" }

-- Returns a harness that has just entered a mission with a zone, with `settings` over the defaults.
local function in_mission(settings)
	local harness = Harness.new(settings)
	harness:cold_start_to_hub()
	harness:leave_hub()
	harness:enter_mission("lm_cooling", "zone_3")
	harness:clear_changes()

	return harness
end

describe("context.lua Spectating", function()
	it("is skipped by default, so the music follows the mission as before", function()
		local harness = in_mission()

		harness:spectate(true)
		assert_deep_equal(harness.changes, {})
		assert_deep_equal(harness.Context.skipped(), { "spectating" })

		harness:fight(true)
		assert_equal(harness:current(), "combat")
	end)

	it("resolves spectating over explore, and explore again once you play again", function()
		local harness = in_mission(CUSTOM)

		harness:spectate(true)
		harness:spectate(false)

		assert_deep_equal(harness.changes, { "spectating", "explore" })
	end)

	it("resolves spectating over combat, a horde, and a boss fight", function()
		local harness = in_mission(CUSTOM)
		harness:fight(true)
		harness:state("music_combat", "horde_high")
		harness:combat({ boss_near = true })
		harness:boss_start(harness:new_boss("chaos_spawn"))
		harness:clear_changes()

		harness:spectate(true)

		assert_deep_equal(harness.changes, { "spectating" })
	end)

	it("resolves spectating over an event and a last stand, and gives them back once you play again", function()
		local harness = in_mission(CUSTOM)
		harness:state("music_objective", "kill_event_3")
		harness:spectate(true)
		harness:state("music_objective", "last_man_standing")
		assert_equal(harness:current(), "spectating")

		harness:spectate(false)
		assert_equal(harness:current(), "last_stand")
		harness:state("music_objective", "kill_event_3")

		assert_deep_equal(harness.changes, { "event", "spectating", "last_stand", "event" })
	end)

	it("gives way to defeat", function()
		local harness = in_mission(CUSTOM)
		harness:spectate(true)

		harness:end_with_defeat()

		assert_deep_equal(harness.changes, { "spectating", "defeat", "loading" })
	end)

	it("gives way to victory", function()
		local harness = in_mission(CUSTOM)
		harness:spectate(true)

		harness:state("music_game_state", "victory")

		assert_deep_equal(harness.changes, { "spectating", "victory" })
	end)

	it("resolves spectating during a Mortis Trials wave", function()
		local harness = Harness.new(CUSTOM)
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("psykhanium", "horde_mode")
		harness:state("music_objective", "horde_mode_wave")
		harness:clear_changes()

		harness:spectate(true)
		harness:spectate(false)

		assert_deep_equal(harness.changes, { "spectating", "mortis_trials_wave" })
	end)

	it("resolves spectating during an Expedition's extraction", function()
		local harness = Harness.new(CUSTOM)
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("exp_wastes", "expeditions")
		harness:state("music_combat", "extraction")
		harness:clear_changes()

		harness:spectate(true)
		harness:spectate(false)

		assert_deep_equal(harness.changes, { "spectating", "expedition_extraction" })
	end)

	it("resolves the hub in the hub", function()
		local harness = Harness.new(CUSTOM)
		harness:cold_start_to_hub()

		harness:spectate(true)

		assert_equal(harness:current(), "hub")
	end)
end)
