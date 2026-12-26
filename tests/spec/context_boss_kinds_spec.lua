-- Pins which settings each kind of boss counts by, for Boss and for Boss Near, and that a boss's name plays no part in it.

local Harness = require("tests.helpers.context_harness")

local UNIT = "unit_boss"

-- Each breed's own setting, "always" for a boss that counts without one, or "never" for one that no setting makes count.
local COUNTS_BY = {
	chaos_beast_of_nurgle = "always",
	chaos_plague_ogryn = "always",
	chaos_spawn = "always",
	chaos_ogryn_houndmaster = "always",
	chaos_daemonhost = "daemonhost_boss_music",
	chaos_daemonhost_torment = "daemonhost_boss_music",
	chaos_mutator_daemonhost = "daemonhost_boss_music",
	renegade_captain = "captain_boss_music",
	renegade_twin_captain = "captain_boss_music",
	renegade_twin_captain_two = "captain_boss_music",
	cultist_captain = "captain_boss_music",
	renegade_wizard = "never",
}

-- Bosses the game does not have, by the tags that decide how they count.
local NEW_BREEDS = {
	{ tags = { witch = true, monster = true }, counts_by = "daemonhost_boss_music" },
	{ tags = { captain = true }, counts_by = "captain_boss_music" },
	{ tags = { cultist_captain = true }, counts_by = "captain_boss_music" },
	{ tags = { monster = true }, counts_by = "always" },
	{ tags = { lord = true, monster = true }, counts_by = "never" },
}

local BOSS_SETTINGS = { "daemonhost_boss_music", "captain_boss_music" }

-- Returns a harness that has just entered a mission, with `setting_id` on when given.
local function in_mission(setting_id)
	local harness = Harness.new(setting_id and { [setting_id] = true })
	harness:cold_start_to_hub()
	harness:leave_hub()
	harness:enter_mission("lm_cooling", "zone_3")
	harness:clear_changes()

	return harness
end

-- Checks the boss with neither setting on, then with each of them alone, in its fight and near you.
local function check_counts_by(breed, counts_by, tags)
	local function check(setting_id)
		local counts = counts_by == "always" or (setting_id ~= nil and counts_by == setting_id)
		local label = string.format("%s with %s", breed, setting_id or "no setting")

		local fight = in_mission(setting_id)
		fight:boss_start(fight:new_boss(breed, { tags = tags }))
		assert_equal(fight:current(), counts and "boss" or "explore", label)

		local near = in_mission(setting_id)
		near:bosses({ { unit = UNIT, breed = breed, distance = 10, tags = tags } })
		assert_equal(near:current(), counts and "boss_near" or "explore", label)
	end

	check(nil)
	for _, setting_id in ipairs(BOSS_SETTINGS) do
		check(setting_id)
	end
end

describe("context.lua kinds of boss", function()
	it("counts each of the game's bosses by its own setting alone", function()
		for breed, counts_by in pairs(COUNTS_BY) do
			check_counts_by(breed, counts_by)
		end
	end)

	it("counts a breed the mod has never seen by its tags", function()
		for _, new_breed in ipairs(NEW_BREEDS) do
			check_counts_by("new_breed", new_breed.counts_by, new_breed.tags)
		end
	end)

	it("counts a boss without tags as any other boss", function()
		check_counts_by("new_breed", "always")
	end)

	it("goes by the tags and not the name", function()
		check_counts_by("renegade_captain", "always", { monster = true })
		check_counts_by("chaos_daemonhost", "always", { monster = true })
	end)

	it("lets only a daemonhost come near at the Daemonhost Distance, a new breed too", function()
		local harness = in_mission("daemonhost_boss_music")
		local function daemonhost_at(distance)
			return { unit = UNIT, breed = "new_breed", distance = distance, tags = { witch = true, monster = true } }
		end

		harness:bosses({ daemonhost_at(21) })
		assert_equal(harness:current(), "explore")

		harness:bosses({ daemonhost_at(20) })
		assert_equal(harness:current(), "boss_near")

		harness = in_mission("captain_boss_music")
		harness:bosses({ { unit = UNIT, breed = "new_breed", distance = 80, tags = { captain = true } } })
		assert_equal(harness:current(), "boss_near")
	end)
end)
