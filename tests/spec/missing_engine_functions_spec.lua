-- Checks what the player hears once a game update has removed an engine function that the mod uses.
-- Only what needs the function stops, and nothing is thrown into the game's own calls or on every tick.

local MainHarness = require("tests.helpers.main_harness")

local SONG = { { name = "s.mp3", duration = 300 } }
local EXPLORATION_EVENT = "wwise/events/music/play_exploration_music"
local CUTSCENE_EVENT = "wwise/events/cinematics/play_cs03_music_116bpm"
local NOT_SILENCEABLE = "Vanilla, cannot be silenced"

-- Returns a harness in the hub whose game lacks `function_name` of the engine table `table_name`.
local function in_hub_without(table_name, function_name, files, settings)
	local harness = MainHarness.new({ missing = { [table_name] = function_name }, files = files, settings = settings })
	harness:cold_start_to_hub()
	harness:settle()
	return harness
end

local function trigger(event_name)
	return CLASS.WwiseWorld.trigger_resource_event({}, event_name)
end

local function count_lines(harness, prefix)
	local count = 0
	for _, line in ipairs(harness.lines) do
		count = count + (line:find(prefix, 1, true) == 1 and 1 or 0)
	end
	return count
end

describe("MusicReplacer.lua without Wwise.set_state", function()
	it("leaves the game's music playing alone, with no song over it", function()
		local harness = in_hub_without("Wwise", "set_state", { hub = SONG, explore = SONG })
		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")
		assert_equal(harness.overlay.options.snapshot().status, NOT_SILENCEABLE)

		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		assert_equal(#harness.client.plays, 0)
		assert_equal(count_lines(harness, "[suppress]"), 0)
	end)

	it("leaves the game's music playing for Silence too", function()
		local harness = in_hub_without("Wwise", "set_state", {}, { source_hub = "silence" })

		assert_equal(harness.engine:wwise_state("music_zone"), "hub")
		assert_equal(harness.overlay.options.snapshot().status, NOT_SILENCEABLE)
	end)
end)

describe("MusicReplacer.lua without WwiseWorld.stop_event", function()
	it("plays on when the game starts a music event, which gives the game its IDs and logs no stop", function()
		local harness = in_hub_without("WwiseWorld", "stop_event", { explore = SONG })
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		local playing_id, source_id = trigger(EXPLORATION_EVENT)

		assert_equal(playing_id ~= nil and source_id ~= nil, true)
		assert_equal(harness:playing(), "explore/s.mp3")
		assert_equal(count_lines(harness, "[suppress] stopped"), 0)
	end)

	it("logs no stop for a cutscene's music that runs on under a song", function()
		local harness = in_hub_without("WwiseWorld", "stop_event", { explore = SONG }, { source_explore = "game" })
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		trigger(CUTSCENE_EVENT)

		harness:set_setting("source_explore", "custom")
		harness:settle()

		assert_equal(harness:playing(), "explore/s.mp3")
		assert_equal(count_lines(harness, "[suppress] stopped"), 0)
	end)
end)

describe("MusicReplacer.lua when the game's music events cannot be stopped", function()
	for _, function_name in ipairs({ "stop_event", "trigger_resource_event" }) do
		it("plays the game's music in a cutscene set to Custom without " .. function_name, function()
			local harness = in_hub_without("WwiseWorld", function_name, { hub = SONG, cutscene = SONG }, { source_cutscene = "custom" })
			assert_equal(harness:playing(), "hub/s.mp3")

			harness:state("music_game_state", "cinematic_pot")
			assert_equal(harness.engine:wwise_state("music_game_state"), "cinematic_pot")
			harness:settle()

			assert_equal(harness:playing(), nil)
			assert_equal(harness.engine:wwise_state("music_game_state"), "cinematic_pot")
			assert_equal(harness.overlay.options.snapshot().status, NOT_SILENCEABLE)
		end)

		it("plays the game's music in a mission's intro without " .. function_name, function()
			local harness = in_hub_without("WwiseWorld", function_name, { mission_briefing = SONG, mission_intro = SONG })
			harness:leave_hub()
			harness:enter_mission_until_intro("lm_cooling", "zone_3")
			harness:state("music_game_state", "mission_intro")
			harness:settle()

			assert_equal(harness:playing(), nil)
			assert_equal(harness.engine:wwise_state("music_game_state"), "mission_intro")
		end)
	end
end)

describe("MusicReplacer.lua without the engine's volume functions", function()
	it("plays the hub's song, with Vanilla Music Volume lowered", function()
		local functions = { Application = "user_setting", Wwise = "set_parameter", WwiseWorld = "get_global_parameter" }
		for table_name, function_name in pairs(functions) do
			local harness = in_hub_without(table_name, function_name, { hub = SONG }, { vanilla_music_volume = 50 })

			assert_equal(harness:playing(), "hub/s.mp3")
			assert_equal(harness.engine:wwise_state("music_zone"), "None")
		end
	end)
end)
