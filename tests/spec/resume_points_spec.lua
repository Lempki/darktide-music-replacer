-- Pins which songs resume_points.lua remembers, and when it forgets them.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns a freshly loaded resume_points.lua, with the setting on unless `settings` says otherwise.
local function load_resume_points(settings)
	local engine = FakeEngine.new({ settings = settings or { resume_songs = true } })
	local ResumePoints = engine:load("modules/situations/resume_points")
	ResumePoints.init(engine.mod)

	return ResumePoints
end

-- What take() returned, as the file path and the position of its place.
local function position_of(file_path, place)
	return file_path, place and place.position
end

describe("resume_points.lua", function()
	it("gives back an explore song's position once, then forgets it", function()
		local ResumePoints = load_resume_points()

		assert_equal(ResumePoints.remember("explore", "explore/a.mp3", 63.5, 200, false), 63.5)

		assert_deep_equal({ position_of(ResumePoints.take("explore", "explore")) }, { "explore/a.mp3", 63.5 })
		assert_equal(ResumePoints.take("explore", "explore"), nil)
	end)

	it("keeps explore and combat apart", function()
		local ResumePoints = load_resume_points()

		ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false)
		ResumePoints.remember("combat", "combat/b.mp3", 40, 200, false)

		assert_deep_equal({ position_of(ResumePoints.take("combat", "combat")) }, { "combat/b.mp3", 40 })
		assert_deep_equal({ position_of(ResumePoints.take("explore", "explore")) }, { "explore/a.mp3", 30 })
	end)

	it("remembers no hub, last stand, spectating, or mission end song", function()
		local ResumePoints = load_resume_points()

		for _, context_name in ipairs({ "hub", "last_stand", "spectating", "victory", "defeat" }) do
			assert_equal(ResumePoints.remember(context_name, context_name .. "/a.mp3", 30, 200, false, "explore"), nil)
			assert_equal(ResumePoints.take(context_name, context_name), nil)
		end
	end)

	it("keeps explore and combat songs through any other context", function()
		local ResumePoints = load_resume_points()
		ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false, "combat")
		ResumePoints.remember("combat", "combat/b.mp3", 40, 200, false, "explore")

		for _, context_name in ipairs({ "horde", "boss", "event", "combat", "explore" }) do
			ResumePoints.enter(context_name)
		end

		assert_deep_equal({ position_of(ResumePoints.take("explore", "explore")) }, { "explore/a.mp3", 30 })
		assert_deep_equal({ position_of(ResumePoints.take("combat", "combat")) }, { "combat/b.mp3", 40 })
	end)

	it("remembers nothing with the setting off", function()
		local ResumePoints = load_resume_points({ resume_songs = false })

		assert_equal(ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false), nil)
		assert_equal(ResumePoints.take("explore", "explore"), nil)
	end)

	it("gives a lone song's shared place only to the situations whose songs always continue", function()
		local ResumePoints = load_resume_points()
		ResumePoints.init({ get = function() return true end }, function(file_path, other_path)
			return file_path:match("[^/]+$") == other_path:match("[^/]+$")
		end)
		ResumePoints.start("explore/a.mp3", true)
		ResumePoints.remember("explore", "explore/a.mp3", 30, 200, true, "horde")

		local takes_it = {
			explore = true, combat = true, menu = true, mortis_trials_wave = true, mortis_trials_break = true,
			expedition_combat = true, expedition_safe_room = true,
		}
		for _, context in ipairs(FakeEngine.new({}):load("modules/situations/contexts").list) do
			local place = ResumePoints.shared_place(context.id, context.id .. "/a.mp3")
			assert_equal(place and place.position, takes_it[context.id] and 30 or nil, context.id)
		end
	end)

	it("does not keep a song within 10 seconds of its end, and drops the older point for that context", function()
		local ResumePoints = load_resume_points()
		ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false)

		assert_equal(ResumePoints.remember("explore", "explore/b.mp3", 191, 200, false), nil)
		assert_equal(ResumePoints.take("explore", "explore"), nil)
	end)

	it("keeps a looping song's position past the length Windows gives, which is too short for some files", function()
		local ResumePoints = load_resume_points()

		assert_equal(ResumePoints.remember("combat", "combat/only.mp3", 230, 211, true), 230)
	end)

	it("keeps a song's position past the length Windows gives, since that length is wrong and tells nothing about its end", function()
		local ResumePoints = load_resume_points()

		assert_equal(ResumePoints.remember("explore", "explore/a.mp3", 250, 212, false), 250)
		assert_equal(ResumePoints.remember("explore", "explore/a.mp3", 212, 212, false), nil)
	end)

	it("lists every song that can still continue, until it is taken or forgotten", function()
		local ResumePoints = load_resume_points()
		ResumePoints.enter("explore")
		ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false)
		ResumePoints.remember("explore", "explore/havoc/b.mp3", 40, 200, false, "explore")

		local positions = {}
		for _, song in ipairs(ResumePoints.all()) do
			positions[song.file_path] = song.position
		end
		assert_deep_equal(positions, { ["explore/a.mp3"] = 30, ["explore/havoc/b.mp3"] = 40 })

		ResumePoints.take("explore", "explore")
		assert_deep_equal(ResumePoints.all(), { { file_path = "explore/havoc/b.mp3", position = 40 } })
		ResumePoints.on_state_change("music_game_state", "loading")
		assert_deep_equal(ResumePoints.all(), {})
	end)

	it("forgets the songs whose files are gone, and keeps the others", function()
		local ResumePoints = load_resume_points()
		ResumePoints.enter("explore")
		ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false)
		ResumePoints.remember("combat", "combat/b.mp3", 40, 200, false)
		ResumePoints.remember("explore", "explore/havoc/c.mp3", 50, 200, false, "explore")

		ResumePoints.keep_only(function(file_path) return file_path == "combat/b.mp3" end)

		assert_deep_equal(ResumePoints.all(), { { file_path = "combat/b.mp3", position = 40 } })
	end)

	it("keeps a looping song's position in its last seconds, since it has no end", function()
		local ResumePoints = load_resume_points()

		assert_equal(ResumePoints.remember("combat", "combat/a.mp3", 95, 100, true), 95)
		assert_equal(ResumePoints.remember("combat", "combat/havoc/a.mp3", 95, 100, true, "combat"), 95)
	end)

	it("keeps a song of unknown duration at its position", function()
		local ResumePoints = load_resume_points()

		assert_equal(ResumePoints.remember("explore", "explore/a.mp3", 500, nil, false), 500)
	end)

	it("continues Mortis Trials' wave and break songs every time either comes back", function()
		local ResumePoints = load_resume_points()

		for round = 1, 3 do
			ResumePoints.enter("mortis_trials_wave")
			ResumePoints.take("mortis_trials_wave", "mortis_trials_wave")
			assert_equal(ResumePoints.remember("mortis_trials_wave", "mortis_trials_wave/a.mp3", 60 * round, 400, false, "mortis_trials_break"), 60 * round)

			ResumePoints.enter("mortis_trials_break")
			ResumePoints.take("mortis_trials_break", "mortis_trials_break")
			assert_equal(ResumePoints.remember("mortis_trials_break", "mortis_trials_break/b.mp3", 20 * round, 400, false, "mortis_trials_wave"), 20 * round)
		end

		ResumePoints.enter("mortis_trials_wave")
		assert_deep_equal({ position_of(ResumePoints.take("mortis_trials_wave", "mortis_trials_wave")) }, { "mortis_trials_wave/a.mp3", 180 })
		assert_deep_equal({ position_of(ResumePoints.take("mortis_trials_break", "mortis_trials_break")) }, { "mortis_trials_break/b.mp3", 60 })
	end)

	it("forgets everything at a loading screen, so the next mission starts fresh", function()
		local ResumePoints = load_resume_points()
		ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false)
		ResumePoints.remember("combat", "combat/b.mp3", 40, 200, false)

		ResumePoints.on_state_change("music_game_state", "loading")

		assert_equal(ResumePoints.take("explore", "explore"), nil)
		assert_equal(ResumePoints.take("combat", "combat"), nil)
	end)

	-- Leaving a mission can report the loading state before the context change that stops the song.
	it("remembers nothing while loading, and again once the next mission starts", function()
		local ResumePoints = load_resume_points()

		ResumePoints.on_state_change("music_game_state", "loading")
		assert_equal(ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false), nil)

		ResumePoints.on_state_change("music_game_state", "mission_intro")
		ResumePoints.on_state_change("music_game_state", "mission")
		ResumePoints.enter("explore")
		assert_equal(ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false), 30)
	end)

	-- The debounced change away from the old level can arrive after the game state has already moved past loading.
	it("keeps nothing from the old level when its change arrives after the loading screen ended", function()
		local ResumePoints = load_resume_points()

		ResumePoints.on_state_change("music_game_state", "loading")
		ResumePoints.on_state_change("music_game_state", "mission_briefing")
		ResumePoints.enter(nil)

		assert_equal(ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false, nil), nil)
		assert_equal(ResumePoints.take("explore", "explore"), nil)
	end)

	-- The loading context lasts from leaving the hub until the intro, so a song from the old level can still stop during it.
	it("keeps nothing during the loading context, which belongs to the loading screen", function()
		local ResumePoints = load_resume_points()

		ResumePoints.on_state_change("music_game_state", "loading")
		ResumePoints.enter("loading")

		assert_equal(ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false, "loading"), nil)
		assert_equal(ResumePoints.take("explore", "explore"), nil)
	end)

	-- The preparation screen interrupts a loading screen's song, and the briefing after it starts its own.
	it("keeps no Loading or Mission Briefing song, so every loading screen and briefing starts afresh", function()
		local ResumePoints = load_resume_points()
		ResumePoints.on_state_change("music_game_state", "loading")
		ResumePoints.enter("loading")

		assert_equal(ResumePoints.remember("loading", "loading/a.mp3", 30, 200, false, "mission_preparation"), nil)

		ResumePoints.enter("mission_preparation")
		ResumePoints.on_state_change("music_game_state", "loading")
		ResumePoints.enter("mission_briefing")

		assert_equal(ResumePoints.remember("mission_briefing", "mission_briefing/a.mp3", 30, 200, false, "mission_preparation"), nil)
		assert_equal(ResumePoints.take("loading", "loading"), nil)
		assert_equal(ResumePoints.take("mission_briefing", "mission_briefing"), nil)
	end)

	-- The preparation screen is reached through a loading screen, so the first menu over it comes while that loading screen is still in force.
	it("keeps the preparation screen's song through its first menu, and forgets it at the next loading screen", function()
		local ResumePoints = load_resume_points()
		ResumePoints.on_state_change("music_game_state", "loading")

		assert_equal(ResumePoints.remember("hub", "hub/a.mp3", 30, 200, false, "mission_preparation"), nil)
		ResumePoints.enter("mission_preparation")
		assert_equal(ResumePoints.remember("mission_preparation", "mission_preparation/a.mp3", 40, 200, false, "menu"), 40)
		ResumePoints.enter("menu")
		assert_deep_equal({ position_of(ResumePoints.take("mission_preparation", "mission_preparation")) }, { "mission_preparation/a.mp3", 40 })

		ResumePoints.enter("mission_preparation")
		ResumePoints.remember("mission_preparation", "mission_preparation/a.mp3", 50, 200, false, "menu")
		ResumePoints.on_state_change("music_game_state", "loading")
		assert_equal(ResumePoints.take("mission_preparation", "mission_preparation"), nil)
		assert_equal(ResumePoints.take("hub", "hub"), nil)
	end)

	it("keeps its points through a mid-mission cutscene and other state groups", function()
		local ResumePoints = load_resume_points()
		ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false)

		ResumePoints.on_state_change("music_game_state", "cinematic")
		ResumePoints.on_state_change("music_game_state", "mission")
		ResumePoints.on_state_change("music_zone", "None")

		assert_deep_equal({ position_of(ResumePoints.take("explore", "explore")) }, { "explore/a.mp3", 30 })
	end)

	it("keeps the songs of the folders a situation switched between through a menu, which is no new situation", function()
		local ResumePoints = load_resume_points()
		ResumePoints.enter("event")
		ResumePoints.remember("event", "event/operation_stage_1/a.mp3", 50, 200, false, "event")

		ResumePoints.enter("menu")
		ResumePoints.enter("event")

		assert_deep_equal({ position_of(ResumePoints.take("event", "event/operation_stage_1")) }, { "event/operation_stage_1/a.mp3", 50 })
	end)

	it("keeps each folder's song of a situation whose songs always continue, whatever plays in between, until a loading screen", function()
		local always = {
			"explore", "combat", "menu", "mortis_trials_wave", "mortis_trials_break", "expedition_combat", "expedition_safe_room",
		}
		for _, context_name in ipairs(always) do
			local ResumePoints = load_resume_points()
			local override_folder = context_name .. "/havoc"
			local function play_both_folders()
				ResumePoints.enter(context_name)
				ResumePoints.remember(context_name, context_name .. "/a.mp3", 30, 200, false, "event")
				ResumePoints.enter("event")
				ResumePoints.enter(context_name)
				assert_equal(ResumePoints.take(context_name, override_folder), nil, context_name)
				ResumePoints.remember(context_name, override_folder .. "/b.mp3", 40, 200, false, "last_stand")
				ResumePoints.enter("last_stand")
				ResumePoints.enter(context_name)
			end

			play_both_folders()
			assert_deep_equal({ position_of(ResumePoints.take(context_name, context_name)) }, { context_name .. "/a.mp3", 30 })
			assert_deep_equal({ position_of(ResumePoints.take(context_name, override_folder)) }, { override_folder .. "/b.mp3", 40 })

			play_both_folders()
			ResumePoints.on_state_change("music_game_state", "loading")
			ResumePoints.enter(context_name)
			assert_deep_equal(ResumePoints.all(), {}, context_name)
		end
	end)

	it("forgets every folder's song of a situation that starts fresh once another one comes, also from under a menu", function()
		for _, context_name in ipairs({ "last_stand", "victory", "meat_grinder" }) do
			local ResumePoints = load_resume_points()
			ResumePoints.enter(context_name)
			ResumePoints.remember(context_name, context_name .. "/a.mp3", 30, 200, false, context_name)
			ResumePoints.remember(context_name, context_name .. "/havoc/b.mp3", 40, 200, false, "menu")
			ResumePoints.enter("menu")
			assert_equal(#ResumePoints.all(), 2, context_name)

			ResumePoints.enter("explore")

			assert_deep_equal(ResumePoints.all(), {}, context_name)
		end
	end)

	it("keeps the song a menu interrupts, even in a situation that starts a fresh song on its other returns", function()
		local ResumePoints = load_resume_points()

		assert_equal(ResumePoints.remember("hub", "hub/a.mp3", 30, 200, false, "menu"), 30)

		assert_deep_equal({ position_of(ResumePoints.take("hub", "hub")) }, { "hub/a.mp3", 30 })
	end)

	describe("a song that playback lost", function()
		it("continues in its own situation, also one that starts fresh on its other returns and with Resume Songs off", function()
			for _, resume_songs in ipairs({ true, false }) do
				local ResumePoints = load_resume_points({ resume_songs = resume_songs })
				ResumePoints.enter("hub")
				ResumePoints.interrupt("hub", "hub/a.mp3", 195)
				ResumePoints.enter("menu")
				ResumePoints.enter("hub")

				assert_deep_equal({ position_of(ResumePoints.take("hub", "hub")) }, { "hub/a.mp3", 195 })
			end
		end)

		it("follows the rules of its situation once another one comes, which starts it fresh with Resume Songs off", function()
			for _, case in ipairs({
				{ context = "explore", next = "combat", resume_songs = true, continues = true },
				{ context = "explore", next = "combat", resume_songs = false, continues = false },
				{ context = "horde", next = "explore", resume_songs = true, continues = false },
				{ context = "horde", next = "boss", resume_songs = true, continues = true },
				{ context = "last_stand", next = "explore", resume_songs = true, continues = false },
			}) do
				local ResumePoints = load_resume_points({ resume_songs = case.resume_songs })
				ResumePoints.enter(case.context)
				ResumePoints.interrupt(case.context, case.context .. "/a.mp3", 30)
				ResumePoints.enter(case.next)

				assert_equal(#ResumePoints.all(), case.continues and 1 or 0, case.context .. " " .. case.next)
			end
		end)

		it("is not kept from a loading screen", function()
			local ResumePoints = load_resume_points()
			ResumePoints.enter("explore")
			ResumePoints.on_state_change("music_game_state", "loading")

			ResumePoints.interrupt("explore", "explore/a.mp3", 30)

			assert_deep_equal(ResumePoints.all(), {})
		end)
	end)

	it("forgets everything on request, as when the setting is turned off", function()
		local ResumePoints = load_resume_points()
		ResumePoints.remember("explore", "explore/a.mp3", 30, 200, false)

		ResumePoints.forget_all()

		assert_equal(ResumePoints.take("explore", "explore"), nil)
	end)

	describe("hordes, boss fights, and events", function()
		it("continues a horde song after a boss, an event, a last stand, or spectating interrupts the horde", function()
			for _, interruption in ipairs({ "boss", "event", "last_stand", "spectating" }) do
				local ResumePoints = load_resume_points()

				assert_equal(ResumePoints.remember("horde", "horde/a.mp3", 45, 200, false, interruption), 45)
				ResumePoints.enter(interruption)
				ResumePoints.enter("horde")

				assert_deep_equal({ position_of(ResumePoints.take("horde", "horde")) }, { "horde/a.mp3", 45 }, interruption)
			end
		end)

		it("does not keep a horde song when the horde ends into combat or explore", function()
			for _, next_context in ipairs({ "combat", "explore" }) do
				local ResumePoints = load_resume_points()

				assert_equal(ResumePoints.remember("horde", "horde/a.mp3", 45, 200, false, next_context), nil)
				assert_equal(ResumePoints.take("horde", "horde"), nil)
			end
		end)

		it("forgets an interrupted horde's song once the music drops to combat or explore", function()
			for _, next_context in ipairs({ "combat", "explore" }) do
				local ResumePoints = load_resume_points()
				ResumePoints.remember("horde", "horde/a.mp3", 45, 200, false, "boss")
				ResumePoints.enter("boss")

				ResumePoints.enter(next_context)

				assert_equal(ResumePoints.take("horde", "horde"), nil, next_context)
			end
		end)

		it("continues a boss song after an event, a last stand, or spectating", function()
			for _, interruption in ipairs({ "event", "last_stand", "spectating" }) do
				local ResumePoints = load_resume_points()

				assert_equal(ResumePoints.remember("boss", "boss/a.mp3", 45, 200, false, interruption), 45)
				ResumePoints.enter(interruption)
				ResumePoints.enter("boss")

				assert_deep_equal({ position_of(ResumePoints.take("boss", "boss")) }, { "boss/a.mp3", 45 }, interruption)
			end
		end)

		it("ends a boss fight's song when the music drops to a horde, combat, or explore", function()
			for _, next_context in ipairs({ "horde", "combat", "explore" }) do
				local ResumePoints = load_resume_points()
				assert_equal(ResumePoints.remember("boss", "boss/a.mp3", 45, 200, false, next_context), nil, next_context)

				ResumePoints.remember("boss", "boss/a.mp3", 45, 200, false, "event")
				ResumePoints.enter("event")
				ResumePoints.enter(next_context)

				assert_equal(ResumePoints.take("boss", "boss"), nil, next_context)
			end
		end)

		-- A boss that spawns on top of a horde and dies while the horde goes on.
		it("continues the horde song and forgets the boss song when a boss ends back into the same horde", function()
			local ResumePoints = load_resume_points()
			ResumePoints.remember("horde", "horde/a.mp3", 45, 200, false, "boss")
			ResumePoints.enter("boss")

			ResumePoints.remember("boss", "boss/b.mp3", 20, 200, false, "horde")
			ResumePoints.enter("horde")

			assert_deep_equal({ position_of(ResumePoints.take("horde", "horde")) }, { "horde/a.mp3", 45 })
			assert_equal(ResumePoints.take("boss", "boss"), nil)
		end)

		it("continues an event song after a last stand", function()
			local ResumePoints = load_resume_points()

			assert_equal(ResumePoints.remember("event", "event/a.mp3", 45, 200, false, "last_stand"), 45)
			ResumePoints.enter("last_stand")
			ResumePoints.enter("event")

			assert_deep_equal({ position_of(ResumePoints.take("event", "event")) }, { "event/a.mp3", 45 })
		end)

		it("keeps every folder's song through more urgent music, and forgets them all once the horde, boss fight, or event ends", function()
			for _, context_name in ipairs({ "horde", "boss_near", "boss", "event" }) do
				local ResumePoints = load_resume_points()
				ResumePoints.enter(context_name)
				ResumePoints.remember(context_name, context_name .. "/a.mp3", 30, 200, false, context_name)
				ResumePoints.remember(context_name, context_name .. "/havoc/b.mp3", 40, 200, false, "last_stand")

				ResumePoints.enter("last_stand")
				ResumePoints.enter(context_name)
				assert_equal(#ResumePoints.all(), 2, context_name)

				ResumePoints.enter("explore")
				assert_deep_equal(ResumePoints.all(), {}, context_name)
			end
		end)

		it("ends an event's song when the music drops to a boss, a horde, combat, or explore", function()
			for _, next_context in ipairs({ "boss", "horde", "combat", "explore" }) do
				local ResumePoints = load_resume_points()
				assert_equal(ResumePoints.remember("event", "event/a.mp3", 45, 200, false, next_context), nil, next_context)

				ResumePoints.remember("event", "event/a.mp3", 45, 200, false, "last_stand")
				ResumePoints.enter("last_stand")
				ResumePoints.enter(next_context)

				assert_equal(ResumePoints.take("event", "event"), nil, next_context)
			end
		end)
	end)
end)
