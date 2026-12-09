-- Pins how Event Hordes Keep Event keeps Event playing while an event's hordes are still after the team.
-- Warren 6-19's gauntlet is several objectives in a row, and the game clears its event music between two of them.

local Harness = require("tests.helpers.context_harness")

-- Returns a harness that has just entered a mission with a zone, with `settings` set.
local function in_mission(settings)
	local harness = Harness.new(settings)
	harness:cold_start_to_hub()
	harness:leave_hub()
	harness:enter_mission("cm_raid", "zone_6")
	harness:clear_changes()

	return harness
end

-- `count` enemies of an event's hordes after the team at `distance`, none of them after the player.
local function event_hordes_at(harness, count, distance)
	local enemies = {}
	for index = 1, count do
		enemies[index] = { distance = distance, targets_you = false, kind = "event_horde" }
	end
	harness.Context.on_enemies(harness.engine.mod, enemies)
end

describe("context.lua event hordes", function()
	it("keeps event through a gap between objectives while the event's hordes are after the team", function()
		local harness = in_mission({ event_hordes_keep_event = true })
		harness:state("music_objective", "gauntlet_event")
		event_hordes_at(harness, 2, 10)

		harness:state("music_objective", "None")
		harness:wait(19)
		harness:state("music_objective", "gauntlet_event")

		assert_deep_equal(harness.changes, { "event" })
	end)

	it("starts Event Music Hold once the event's hordes are gone", function()
		local harness = in_mission({ event_hordes_keep_event = true })
		harness:state("music_objective", "gauntlet_event")
		event_hordes_at(harness, 2, 10)
		harness:state("music_objective", "None")
		harness:wait(30)

		event_hordes_at(harness, 0, 10)
		harness:wait(7.9)
		assert_equal(harness:current(), "event")
		harness:wait(0.2)
		assert_equal(harness:current(), "explore")
	end)

	it("follows the game when off, which stops Event between the objectives", function()
		local harness = in_mission()
		harness:state("music_objective", "gauntlet_event")
		event_hordes_at(harness, 3, 10)

		harness:state("music_objective", "None")
		harness:wait(19)
		harness:state("music_objective", "gauntlet_event")

		assert_deep_equal(harness.changes, { "event", "combat", "event" })
	end)

	it("counts only the event's hordes within Event Horde Distance", function()
		local harness = in_mission({ event_hordes_keep_event = true })
		harness:state("music_objective", "gauntlet_event")
		event_hordes_at(harness, 2, 31)

		harness:state("music_objective", "None")
		harness:wait(8.1)

		assert_equal(harness:current(), "explore")
	end)

	it("counts the event's hordes beyond Combat Distance with a longer Event Horde Distance", function()
		local harness = in_mission({ event_hordes_keep_event = true, event_horde_distance_meters = 50 })
		harness:state("music_objective", "gauntlet_event")
		event_hordes_at(harness, 2, 45)

		harness:state("music_objective", "None")
		harness:wait(19)

		assert_equal(harness:current(), "event")
	end)

	it("counts only the event's hordes after you with Counts For set to Only You", function()
		local harness = in_mission({ event_hordes_keep_event = true, event_horde_counts_for = "you" })
		harness:state("music_objective", "gauntlet_event")
		event_hordes_at(harness, 2, 10)

		harness:state("music_objective", "None")
		harness:wait(8.1)

		assert_equal(harness:current(), "explore")
	end)

	it("starts no event for an event's hordes with no event before them", function()
		local harness = in_mission({ event_hordes_keep_event = true })

		event_hordes_at(harness, 5, 10)

		assert_equal(harness:current(), "combat")
	end)
end)
