-- Pins how Event Music's settings for each kind of event decide whether an event plays Event.
-- The game marks each objective as a mid event or an end event in event_category, and an escape in music_objective.

local Harness = require("tests.helpers.context_harness")

-- Returns a harness that has just entered a mission with a zone, with `settings` set.
local function in_mission(settings)
	local harness = Harness.new(settings)
	harness:cold_start_to_hub()
	harness:leave_hub()
	harness:enter_mission("fm_cargo", "zone_3")
	harness:clear_changes()

	return harness
end

-- Starts an event as the game does, with its music_objective first and its category right after.
-- The game's objective system has the category from the start.
local function start_event(harness, objective, category)
	harness.engine:set_objective_event_type(category)
	harness:state("music_objective", objective)
	harness:state("event_category", category)
end

describe("context.lua kinds of events", function()
	it("plays Event for every kind by default", function()
		local harness = in_mission()

		start_event(harness, "fortification_event", "mid_event")
		harness:state("music_objective", "None")
		harness:state("event_category", "None")
		harness:wait(8.1)
		start_event(harness, "demolition_event", "end_event")
		harness:state("music_objective", "escape_event")
		harness:state("event_category", "None")

		assert_deep_equal(harness.changes, { "event", "explore", "event" })
	end)

	it("plays combat through a mid event that is set not to play Event", function()
		local harness = in_mission({ mid_event_music = false })
		harness:fight(true)

		start_event(harness, "fortification_event", "mid_event")

		assert_deep_equal(harness.changes, { "combat" })
	end)

	it("counts an objective the game marks as neither kind as a mid event", function()
		local harness = in_mission({ mid_event_music = false })

		harness:state("music_objective", "fortification_event")

		assert_deep_equal(harness.changes, {})
	end)

	-- The game set the category to None at Stockpile's last demolition stage while its music_objective stayed.
	it("keeps an end event's kind after the game clears its category, through the event and its hold", function()
		local harness = in_mission({ end_event_music = false })

		start_event(harness, "demolition_event", "end_event")
		harness:state("event_category", "None")
		harness:state("music_objective", "None")
		harness:wait(2)
		harness:state("music_objective", "demolition_event")

		assert_deep_equal(harness.changes, {})
	end)

	it("plays Event for the escape after an end event that is set not to play it", function()
		local harness = in_mission({ end_event_music = false })

		start_event(harness, "demolition_event", "end_event")
		harness:state("event_category", "None")
		harness:state("music_objective", "escape_event")

		assert_deep_equal(harness.changes, { "event" })
	end)

	it("plays explore through an escape that is set not to play Event", function()
		local harness = in_mission({ escape_event_music = false })

		start_event(harness, "demolition_event", "end_event")
		harness:state("event_category", "None")
		harness:state("music_objective", "escape_event")

		assert_deep_equal(harness.changes, { "event", "explore" })
	end)

	it("takes a category that arrives before the event's music_objective", function()
		local harness = in_mission({ end_event_music = false })

		harness:state("event_category", "end_event")
		harness:state("music_objective", "demolition_event")

		assert_deep_equal(harness.changes, {})
	end)

	it("lets the next event start as the game marks it, once an end event and its hold are over", function()
		local harness = in_mission({ mid_event_music = false })

		start_event(harness, "demolition_event", "end_event")
		harness:state("music_objective", "None")
		harness:state("event_category", "None")
		harness:wait(8.1)
		start_event(harness, "fortification_event", "mid_event")

		assert_deep_equal(harness.changes, { "event", "explore" })
	end)

	it("follows the setting at once when it changes during an event", function()
		local harness = in_mission()
		start_event(harness, "fortification_event", "mid_event")

		harness:set_setting("mid_event_music", false)
		assert_equal(harness:current(), "explore")

		harness:set_setting("mid_event_music", true)
		assert_equal(harness:current(), "event")
	end)

	it("plays an Operation like any other mission when Operations are set not to play Event", function()
		local harness = Harness.new({ operation_event_music = false })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("op_train")
		harness:clear_changes()

		harness:state("music_objective", "operation_stage_1")
		harness:fight(true)

		assert_equal(harness:current(), "combat")
	end)
end)
