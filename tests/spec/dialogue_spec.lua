-- Checks that dialogue.lua lowers the music only for the lines it is meant for, and logs each line once.
-- Most specs stand in for the game with a reader, and those on which dialogue system is read give the game's managers instead.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module, its log lines, and a table whose `lines` the reader returns.
local function new_dialogue()
	local Dialogue = FakeEngine.new():load("modules/situations/dialogue")
	local logged = {}
	local world = { lines = {} }
	Dialogue.init(nil, {
		detail = function(line) logged[#logged + 1] = line end,
		read = function() return world.lines end,
	})
	return Dialogue, logged, world
end

-- Returns the module reading the game's managers, with `level_system` as the level's dialogue system, or nil for no level.
-- `views` are the open screens, lowest first, each with its `name` and the `system` its dialogue_system() returns.
-- The specs can change `views` later, as when a screen closes.
local function new_dialogue_in_game(level_system, views)
	local Dialogue = FakeEngine.new():load("modules/situations/dialogue")
	local logged = {}
	local function view_named(view_name)
		for _, view in ipairs(views) do
			if view.name == view_name then
				return view
			end
		end
	end
	rawset(Managers, "ui", {
		active_views = function()
			local view_names = {}
			for index, view in ipairs(views) do
				view_names[index] = view.name
			end
			return view_names
		end,
		view_instance = function(_, view_name)
			local view = view_named(view_name)
			return view and { dialogue_system = function() return view.system end }
		end,
	})
	if level_system then
		rawset(Managers.state, "extension", {
			has_system = function(_, name) return name == "dialogue_system" end,
			system = function() return level_system end,
		})
	end
	Dialogue.init(nil, { detail = function(text) logged[#logged + 1] = text end })
	return Dialogue, logged
end

-- A dialogue system that plays `lines`, with `subtitles` as its subtitle list, empty when not given.
-- It has no other method, so a call that would change the game's dialogue fails the spec.
local function dialogue_system(lines, subtitles)
	local subtitle_list = { playing_audible_localized_dialogues_array = function() return subtitles or {} end }
	return {
		playing_dialogues_array = function() return lines end,
		dialogue_system_subtitle = function() return subtitle_list end,
	}
end

-- A cutscene video's line, as the video's template gives it and the video puts it into its subtitle list.
local function video_line(subtitle)
	return { currently_playing_subtitle = subtitle, speaker_name = "explicator_a", subtitle_duration = 8.5, subtitle_start = 15.3 }
end

-- A line as the game keeps it while it plays.
local function line(category, fields)
	local entry = {
		category = category,
		speaker_name = "explicator_a",
		currently_playing_subtitle = "loc_explicator_a__hub_greeting_01",
		wwise_route = 0,
		is_audible = true,
		dialogue_timer = 3,
	}
	for key, value in pairs(fields or {}) do
		entry[key] = value
	end
	return entry
end

describe("dialogue.lua", function()
	it("lowers for vox, NPC, boss story, and cutscene lines", function()
		local Dialogue, _, world = new_dialogue()
		for _, category in ipairs({ "vox_prio_0", "npc_prio_0", "conversations_prio_0", "enemy_story_vo", "cutscene" }) do
			world.lines = { line(category) }
			assert_equal(Dialogue.update(0.1), true, category)
		end
	end)

	it("leaves the music for the operatives' reactive lines, their banter, and the enemies' shouts", function()
		local Dialogue, _, world = new_dialogue()
		for _, category in ipairs({ "player_prio_1", "player_on_demand_vo", "enemy_alerts_prio_0", "conversations_prio_1", "enemy_vo_prio_0" }) do
			world.lines = { line(category) }
			assert_equal(Dialogue.update(0.1), false, category)
		end
	end)

	it("lowers for a line with no category, as the level's own script starts an NPC's greeting", function()
		local Dialogue, _, world = new_dialogue()
		world.lines = { line(nil, { speaker_name = "adamant_officer_a", wwise_route = 19 }) }

		assert_equal(Dialogue.update(0.1), true)
	end)

	it("lowers while any of several lines is one it lowers for", function()
		local Dialogue, _, world = new_dialogue()
		world.lines = { line("player_prio_1"), line("vox_prio_0") }

		assert_equal(Dialogue.update(0.1), true)
	end)

	it("leaves the music for a line the game says is out of earshot", function()
		local Dialogue, _, world = new_dialogue()
		world.lines = { line("conversations_prio_0", { wwise_route = 19, is_audible = false }) }

		assert_equal(Dialogue.update(0.1), false)
	end)

	it("leaves the music where there is no list to read, as on a loading screen", function()
		local Dialogue, _, world = new_dialogue()
		world.lines = nil

		assert_equal(Dialogue.update(0.1), false)
	end)

	it("lowers for a line in the briefing, which has a dialogue system of its own while there is no level", function()
		local briefing_line = line(nil, { speaker_name = "sergeant_a", wwise_route = 1 })
		local Dialogue = new_dialogue_in_game(nil, { { name = "mission_intro_view", system = dialogue_system({ briefing_line }) } })

		assert_equal(Dialogue.update(0.1), true)
	end)

	it("reads an open screen's own dialogue system instead of the level's", function()
		local level_system = dialogue_system({ line("vox_prio_0") })
		local Dialogue, logged = new_dialogue_in_game(level_system, { { name = "credits_vendor_background_view", system = dialogue_system({}) } })

		assert_equal(Dialogue.update(0.1), false)
		assert_deep_equal(logged, {})
	end)

	it("lowers for the level's lines while the open screen returns the level's dialogue system", function()
		local level_system = dialogue_system({ line("vox_prio_0") })
		local Dialogue = new_dialogue_in_game(level_system, { { name = "cutscene_view", system = level_system } })

		assert_equal(Dialogue.update(0.1), true)
	end)

	it("leaves the music for the level's lines while a menu is open, since the game stops them at once", function()
		local level_system = dialogue_system({ line("conversations_prio_0") })
		local views = { { name = "cutscene_view", system = level_system }, { name = "system_view" } }
		local Dialogue, logged = new_dialogue_in_game(level_system, views)

		assert_equal(Dialogue.update(0.1), false)
		assert_deep_equal(logged, {})

		table.remove(views)
		assert_equal(Dialogue.update(0.1), true)
	end)

	it("finds a screen's own dialogue system past screens that have none or return the level's", function()
		local level_system = dialogue_system({})
		local Dialogue = new_dialogue_in_game(level_system, {
			{ name = "system_view" },
			{ name = "live_events_view", system = level_system },
			{ name = "store_view", system = dialogue_system({ line(nil) }) },
		})

		assert_equal(Dialogue.update(0.1), true)
	end)

	it("lowers for a cutscene video's line, which the video's own dialogue system has only in its subtitle list", function()
		local Dialogue, logged = new_dialogue_in_game(dialogue_system({}), {
			{ name = "video_view", system = dialogue_system({}, { video_line("loc_explicator_a__hub_intro_gun_shop_a_01") }) },
		})

		assert_equal(Dialogue.update(0.1), true)
		assert_deep_equal(logged, {
			"[dialogue] explicator_a says loc_explicator_a__hub_intro_gun_shop_a_01, category nil, route nil, heard, lowers the music",
		})
	end)

	it("leaves the music once the video's line leaves its subtitle list, and once the video closes", function()
		local subtitles = { video_line("loc_a") }
		local views = { { name = "video_view", system = dialogue_system({}, subtitles) } }
		local Dialogue = new_dialogue_in_game(nil, views)
		assert_equal(Dialogue.update(0.1), true)

		table.remove(subtitles, 1)
		assert_equal(Dialogue.update(0.1), false)

		subtitles[1] = video_line("loc_b")
		assert_equal(Dialogue.update(0.1), true)
		table.remove(views, 1)
		assert_equal(Dialogue.update(0.1), false)
	end)

	it("logs a video's line each time it enters the subtitle list, though it has no seconds left to tell its start by", function()
		local entry = video_line("loc_a")
		local subtitles = { entry }
		local Dialogue, logged = new_dialogue_in_game(nil, { { name = "video_view", system = dialogue_system({}, subtitles) } })

		Dialogue.update(0.1)
		Dialogue.update(0.1)
		assert_equal(#logged, 1)

		-- A video that plays again puts the same table from its template into the list again.
		table.remove(subtitles, 1)
		Dialogue.update(0.1)
		subtitles[1] = entry
		Dialogue.update(0.1)
		assert_equal(#logged, 2)
	end)

	it("takes a line that a screen's system has in both of its lists once", function()
		local briefing_line = line(nil, { speaker_name = "sergeant_a", wwise_route = 1 })
		local Dialogue, logged = new_dialogue_in_game(nil, {
			{ name = "mission_intro_view", system = dialogue_system({ briefing_line }, { briefing_line }) },
		})

		assert_equal(Dialogue.update(0.1), true)
		assert_equal(#logged, 1)
	end)

	it("reads no subtitle list of the level's own dialogue system", function()
		local Dialogue, logged = new_dialogue_in_game(dialogue_system({}, { video_line("loc_a") }), {})

		assert_equal(Dialogue.update(0.1), false)
		assert_deep_equal(logged, {})
	end)

	it("leaves the music with no level and no screen that has a dialogue system", function()
		local Dialogue, logged = new_dialogue_in_game(nil, { { name = "loading_view" } })

		assert_equal(Dialogue.update(0.1), false)
		assert_deep_equal(logged, {})
	end)

	it("logs each line once as it starts, and again when the speaker's next line starts", function()
		local Dialogue, logged, world = new_dialogue()
		local entry = line("npc_prio_0", { wwise_route = 40 })
		world.lines = { entry }

		Dialogue.update(0.1)
		entry.dialogue_timer = 2
		Dialogue.update(0.1)
		assert_deep_equal(logged, {
			"[dialogue] explicator_a says loc_explicator_a__hub_greeting_01, category npc_prio_0, route 40, heard, lowers the music",
		})

		-- The game reuses the speaker's table for the next line, so only its seconds left going up again tell it apart.
		entry.currently_playing_subtitle = "loc_explicator_a__hub_greeting_02"
		entry.dialogue_timer = 4
		Dialogue.update(0.1)
		assert_equal(#logged, 2)
		assert_equal(logged[2], "[dialogue] explicator_a says loc_explicator_a__hub_greeting_02, category npc_prio_0, route 40, heard, lowers the music")
	end)

	it("logs the pause since the last line it lowered for, which a loading screen starts over", function()
		local Dialogue, logged, world = new_dialogue()
		local first = line("conversations_prio_0", { currently_playing_subtitle = "loc_a" })
		world.lines = { first }
		Dialogue.update(0.1)
		world.lines = {}
		Dialogue.update(0.5)
		Dialogue.update(0.7)

		world.lines = { line("conversations_prio_0", { currently_playing_subtitle = "loc_b" }) }
		Dialogue.update(0.1)
		assert_equal(logged[2], "[dialogue] explicator_a says loc_b, category conversations_prio_0, route 0, heard, lowers the music, "
			.. "1.2s after the last such line")

		world.lines = nil
		Dialogue.update(5)
		world.lines = { line("conversations_prio_0", { currently_playing_subtitle = "loc_c" }) }
		Dialogue.update(0.1)
		assert_equal(logged[3], "[dialogue] explicator_a says loc_c, category conversations_prio_0, route 0, heard, lowers the music")
	end)

	it("logs a failure to read the game once, without Detailed Logging too, and leaves the music", function()
		local Dialogue = FakeEngine.new():load("modules/situations/dialogue")
		local logged = {}
		local detailed = {}
		Dialogue.init(function(text) logged[#logged + 1] = text end, {
			detail = function(text) detailed[#detailed + 1] = text end,
			read = function() error("no system", 0) end,
		})

		assert_equal(Dialogue.update(0.1), false)
		assert_equal(Dialogue.update(0.1), false)
		assert_deep_equal(logged, { "[dialogue] could not read the dialogue playing: no system" })
		assert_deep_equal(detailed, {})
	end)
end)
