-- Pins how context.lua resolves boss_near from each boss's distance, as bosses.lua reads it.

local Harness = require("tests.helpers.context_harness")

-- Returns a harness that has just entered a mission.
local function in_mission(settings)
	local harness = Harness.new(settings)
	harness:cold_start_to_hub()
	harness:leave_hub()
	harness:enter_mission("lm_cooling", "zone_3")
	harness:clear_changes()

	return harness
end

local SPAWN = "unit_spawn"
local OGRYN = "unit_ogryn"
local DAEMONHOST = "unit_daemonhost"

local function spawn_at(distance)
	return { unit = SPAWN, breed = "chaos_spawn", distance = distance }
end

describe("context.lua boss_near", function()
	it("resolves boss_near once a boss is within 80 m, and not before", function()
		local harness = in_mission()

		harness:bosses({ spawn_at(81) })
		assert_equal(harness:current(), "explore")

		harness:bosses({ spawn_at(80) })
		assert_equal(harness:current(), "boss_near")
	end)

	it("keeps a boss near until it is farther than 120 m", function()
		local harness = in_mission()

		harness:bosses({ spawn_at(60) })
		harness:bosses({ spawn_at(100) })
		harness:bosses({ spawn_at(120) })
		assert_equal(harness:current(), "boss_near")

		harness:bosses({ spawn_at(121) })
		assert_deep_equal(harness.changes, { "boss_near", "explore" })

		-- Once let go, the boss has to come within 80 m again.
		harness:bosses({ spawn_at(100) })
		assert_equal(harness:current(), "explore")
	end)

	it("lets go of a boss the game no longer lists, as once it has died", function()
		local harness = in_mission()

		harness:bosses({ spawn_at(30) })
		harness:bosses({})

		assert_deep_equal(harness.changes, { "boss_near", "explore" })
	end)

	it("keeps a boss as it was while its distance is unknown", function()
		local harness = in_mission()

		harness:bosses({ spawn_at(30) })
		harness:bosses({ spawn_at(nil) })

		assert_equal(harness:current(), "boss_near")
	end)

	it("ranks above a horde, and below the boss's fight", function()
		local harness = in_mission()

		harness:state("music_combat", "horde_high")
		harness:bosses({ spawn_at(30) })
		assert_equal(harness:current(), "boss_near")

		harness:boss_start(harness:new_boss("chaos_spawn"))
		assert_equal(harness:current(), "boss")
	end)

	-- The game ends the window as the boss dies, a moment before the boss leaves the list of the living.
	it("goes from boss to what is going on once the boss's window closes, with no Boss Near in between", function()
		local harness = in_mission()
		local boss = harness:new_boss("chaos_spawn")
		local function read_at(distance)
			harness:bosses({ { unit = boss, breed = "chaos_spawn", distance = distance } })
		end

		read_at(30)
		harness:boss_start(boss)
		harness:boss_end(boss)
		read_at(30)
		harness:bosses({})

		assert_deep_equal(harness.changes, { "boss_near", "boss", "explore" })
	end)

	it("plays whatever ranks below while it is set to Skip", function()
		local harness = in_mission({ source_boss_near = "skip" })

		harness:state("music_combat", "horde_high")
		harness:bosses({ spawn_at(30) })

		assert_equal(harness:current(), "horde")
	end)

	it("leaves weakened monstrosities out, as the game's boss music does", function()
		local harness = in_mission()

		harness:bosses({ { unit = SPAWN, breed = "chaos_spawn", distance = 30, weakened = true } })

		assert_equal(harness:current(), "explore")
	end)

	it("counts a daemonhost only with its setting on, within 20 m, until it is farther than 60 m", function()
		local harness = in_mission()
		local function daemonhost_at(distance)
			return { unit = DAEMONHOST, breed = "chaos_daemonhost", distance = distance }
		end

		harness:bosses({ daemonhost_at(10) })
		assert_equal(harness:current(), "explore")

		harness:set_setting("daemonhost_boss_music", true)
		harness:bosses({ daemonhost_at(10) })
		assert_equal(harness:current(), "boss_near")

		harness:bosses({ daemonhost_at(60) })
		assert_equal(harness:current(), "boss_near")

		harness:bosses({ daemonhost_at(61) })
		harness:bosses({ daemonhost_at(21) })
		assert_equal(harness:current(), "explore")
	end)

	-- The game reports no boss near while a lord is alive, and Rodin Karnak's fight in Spillway is an event.
	it("leaves Rodin Karnak, a lord, out of boss_near and boss, also with Event set to Skip and every boss setting on", function()
		local harness = in_mission({ source_event = "skip", captain_boss_music = true, daemonhost_boss_music = true, weakened_boss_music = true })
		harness:state("music_objective", "kill_event_3")

		harness:bosses({ { unit = "unit_wizard", breed = "renegade_wizard", distance = 30 } })
		harness:boss_start(harness:new_boss("renegade_wizard"))

		assert_equal(harness:current(), "explore")
		assert_deep_equal(harness.changes, {})
	end)

	-- Spillway's event ends a moment before Rodin Karnak is gone.
	it("goes from event to explore, with no boss_near between, when Rodin Karnak's event ends while he is near", function()
		local harness = in_mission({ source_event = "custom" })
		local wizard = harness:new_boss("renegade_wizard")
		harness:state("music_objective", "kill_event_3")
		harness:bosses({ { unit = "unit_wizard", breed = "renegade_wizard", distance = 30 } })
		harness:boss_start(wizard)

		harness:state("music_objective", "None")
		harness:wait(9)
		harness:bosses({ { unit = "unit_wizard", breed = "renegade_wizard", distance = 30 } })
		harness:boss_end(wizard)
		harness:bosses({})

		assert_deep_equal(harness.changes, { "event", "explore" })
	end)

	it("logs Rodin Karnak near as a lord, not as a boss left out by a setting", function()
		local lines = {}
		local harness = Harness.new(nil, nil, function(line) lines[#lines + 1] = line end)
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")

		harness:bosses({ { unit = "unit_wizard", breed = "renegade_wizard", distance = 30 } })
		harness:bosses({ { unit = DAEMONHOST, breed = "chaos_mutator_daemonhost", distance = 10 } })

		local boss_lines = {}
		for _, line in ipairs(lines) do
			if line:find("^%[boss%]") then
				boss_lines[#boss_lines + 1] = line
			end
		end
		assert_deep_equal(boss_lines, {
			"[boss] renegade_wizard near, 30 m away, a lord, for which the game reports no boss while it lives",
			"[boss] chaos_mutator_daemonhost near, 10 m away, which does not count as a boss by its setting",
		})
	end)

	it("leaves out Havoc's ritual daemonhost with Boss Music for Daemonhosts off", function()
		local harness = in_mission()

		harness:bosses({ { unit = DAEMONHOST, breed = "chaos_mutator_daemonhost", distance = 10 } })
		harness:boss_start(harness:new_boss("chaos_mutator_daemonhost"))

		assert_equal(harness:current(), "explore")
		assert_deep_equal(harness.changes, {})
	end)

	it("counts Havoc's ritual daemonhost for boss_near, then boss, with Boss Music for Daemonhosts on", function()
		local harness = in_mission({ daemonhost_boss_music = true })

		harness:bosses({ { unit = DAEMONHOST, breed = "chaos_mutator_daemonhost", distance = 10 } })
		assert_equal(harness:current(), "boss_near")
		assert_equal(harness.Context.override_keys(harness.engine.mod, "boss_near")[1], "chaos_mutator_daemonhost")

		harness:boss_start(harness:new_boss("chaos_mutator_daemonhost"))
		assert_equal(harness:current(), "boss")
		assert_equal(harness.Context.override_keys(harness.engine.mod, "boss")[1], "chaos_mutator_daemonhost")
	end)

	it("counts a captain near only with Boss Music for Captains on", function()
		local harness = in_mission()
		local function twin_at(distance)
			return { unit = "unit_twin", breed = "renegade_twin_captain", distance = distance }
		end

		harness:bosses({ twin_at(30) })
		assert_equal(harness:current(), "explore")

		harness:set_setting("captain_boss_music", true)
		assert_equal(harness:current(), "boss_near")
	end)

	it("comes near at the Boss Distance, and lets go 40 m beyond it", function()
		local harness = in_mission({ boss_near_meters = 30 })

		harness:bosses({ spawn_at(31) })
		assert_equal(harness:current(), "explore")

		harness:bosses({ spawn_at(30) })
		harness:bosses({ spawn_at(70) })
		assert_equal(harness:current(), "boss_near")

		harness:bosses({ spawn_at(71) })
		assert_equal(harness:current(), "explore")
	end)

	it("lets a daemonhost come near at the Daemonhost Distance, and go 40 m beyond it", function()
		local harness = in_mission({ daemonhost_boss_music = true, daemonhost_near_meters = 50 })
		local function daemonhost_at(distance)
			return { unit = DAEMONHOST, breed = "chaos_daemonhost", distance = distance }
		end

		harness:bosses({ daemonhost_at(51) })
		assert_equal(harness:current(), "explore")

		harness:bosses({ daemonhost_at(50) })
		harness:bosses({ daemonhost_at(90) })
		assert_equal(harness:current(), "boss_near")

		harness:bosses({ daemonhost_at(91) })
		assert_equal(harness:current(), "explore")
	end)

	it("counts a weakened captain or daemonhost by its own setting alone", function()
		for breed, setting in pairs({ renegade_captain = "captain_boss_music", chaos_daemonhost = "daemonhost_boss_music" }) do
			local harness = in_mission({ [setting] = true })
			harness:bosses({ { unit = SPAWN, breed = breed, distance = 10, weakened = true } })
			assert_equal(harness:current(), "boss_near", breed)

			harness = in_mission({ weakened_boss_music = true })
			harness:bosses({ { unit = SPAWN, breed = breed, distance = 10, weakened = true } })
			assert_equal(harness:current(), "explore", breed)
		end
	end)

	it("counts a weakened monstrosity with its setting on, and follows the setting at once", function()
		local harness = in_mission()

		harness:bosses({ { unit = SPAWN, breed = "chaos_spawn", distance = 30, weakened = true } })
		assert_equal(harness:current(), "explore")

		harness:set_setting("weakened_boss_music", true)
		assert_equal(harness:current(), "boss_near")

		harness:set_setting("weakened_boss_music", false)
		assert_equal(harness:current(), "explore")
	end)

	it("names the first boss to come near in its override folders, until it is gone", function()
		local harness = in_mission()
		local ogryn = { unit = OGRYN, breed = "chaos_plague_ogryn", distance = 70 }

		harness:bosses({ spawn_at(50), ogryn })
		harness:bosses({ spawn_at(40), ogryn })
		local first = harness.Context.override_keys(harness.engine.mod, "boss_near")[1]

		harness:bosses({ ogryn })
		local after = harness.Context.override_keys(harness.engine.mod, "boss_near")[1]

		assert_equal(first, "chaos_spawn")
		assert_equal(after, "chaos_plague_ogryn")
	end)

	it("forgets every boss on a loading screen", function()
		local harness = in_mission()

		harness:bosses({ spawn_at(30) })
		harness:state("music_game_state", "loading")
		harness:state("music_game_state", "mission")

		assert_equal(harness:current(), "explore")
	end)

	it("resolves no boss_near in an Expedition, which keeps to its own situations", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("exp_wastes", "expeditions")
		harness:state("music_combat", "no_combat")

		harness:bosses({ spawn_at(30) })

		assert_equal(harness:current(), "explore")
	end)
end)
