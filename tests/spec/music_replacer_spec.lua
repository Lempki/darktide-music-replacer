-- Pins MusicReplacer.lua and situation_playback.lua, which tie the context to the library, audio client, suppression, and resume points.
-- The context, suppression, and resume logic are real. The library and the audio client are stand-ins from main_harness.lua.

local MainHarness = require("tests.helpers.main_harness")

local TWO_HUB_SONGS = { hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 } } }

-- Returns a harness that has settled in the hub, with `files` in the library.
local function in_hub(files, options)
	options = options or {}
	options.files = files or TWO_HUB_SONGS
	local harness = MainHarness.new(options)
	harness:cold_start_to_hub()
	harness:settle()
	return harness
end

-- Returns a harness that has settled into a mission's explore music, with explore and combat songs.
local function in_mission(settings)
	local harness = MainHarness.new({
		settings = settings,
		files = {
			explore = { { name = "x.mp3", duration = 300 }, { name = "y.mp3", duration = 300 } },
			combat = { { name = "c.mp3", duration = 200 }, { name = "d.mp3", duration = 200 } },
		},
	})
	harness:cold_start_to_hub()
	harness:leave_hub()
	harness:enter_mission("lm_cooling", "zone_3")
	harness:settle()
	return harness
end

-- The songs AudioClient is told to keep open, as file path -> the position they stopped at.
local function kept_open(harness)
	local positions = {}
	for _, song in ipairs(harness.client.options.resumable_songs()) do
		positions[song.file_path] = song.position
	end
	return positions
end

describe("MusicReplacer.lua context changes", function()
	it("plays a context's song once the change has settled for 0.6 seconds, fading in and fading out at its end", function()
		local harness = MainHarness.new({ files = TWO_HUB_SONGS })
		harness:cold_start_to_hub()

		harness:wait(0.5)
		assert_equal(harness:last_play(), nil)

		harness:wait(0.2)
		local play = harness:last_play()
		assert_equal(play.file_path, "hub/a.mp3")
		assert_equal(play.opts.fade_in, true)
		assert_equal(play.opts.loop, false)
		assert_equal(play.opts.duration_seconds, 200)
		assert_equal(harness.engine:wwise_state("music_zone"), "None")
	end)

	it("loops a folder's only song, with no end fade", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } })

		assert_equal(harness:last_play().opts.loop, true)
		assert_equal(harness:last_play().opts.duration_seconds, nil)
	end)

	it("does not restart the song for a state that flickers and returns within the debounce", function()
		local harness = in_mission({ combat_hold_seconds = 0 })
		local plays = #harness.client.plays

		harness:fight(true)
		harness:wait(0.2)
		harness:fight(false)
		harness:wait(2)

		assert_equal(#harness.client.plays, plays)
	end)

	-- With both holds at 0, a fight's combat state drops out for a moment every half second or so.
	-- The pending change then commits whichever context is pending once 3 seconds have passed.
	it("still switches to combat within about 3 seconds while a fight keeps flickering", function()
		local harness = in_mission({ combat_hold_seconds = 0 })

		for _ = 1, 5 do
			harness:fight(true)
			harness:wait(0.5)
			harness:fight(false)
			harness:wait(0.2)
		end

		local played_combat = false
		for _, play in ipairs(harness.client.plays) do
			played_combat = played_combat or play.file_path:find("^combat/") ~= nil
		end
		assert_equal(played_combat, true)
	end)

	it("leaves the game's music alone for a context with no songs", function()
		local harness = MainHarness.new({ files = TWO_HUB_SONGS })
		harness:cold_start_to_hub()
		harness:settle()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		assert_equal(harness:playing(), nil)
		assert_equal(harness:logged("[playback] explore: no file available, playing the game's music"), true)

		harness:state("music_combat", "normal")
		assert_equal(harness.engine:wwise_state("music_combat"), "normal")
	end)
end)

describe("MusicReplacer.lua songs that end", function()
	it("moves on to the next song when one plays to its end", function()
		local harness = in_hub()

		for _ = 1, 5 do
			harness:finish_song(190, false)
		end

		assert_equal(#harness.client.plays, 6)
		assert_equal(harness:last_play().opts.fade_in, false)
		assert_equal(harness:playing() ~= nil, true)
	end)

	it("gives up on a context once none of its songs would play, and hands the music back to the game", function()
		local harness = in_hub()

		for _ = 1, 2 do
			harness:finish_song(0, true)
		end

		assert_equal(#harness.client.plays, 2)
		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")
		assert_equal(harness:logged("playing the game's music until the game restarts or the folders are rescanned"), true)
	end)

	it("plays a folder's good songs on when others fail, and picks no failed one again until the folders are rescanned", function()
		local good, bad = "hub/good.mp3", {}
		local files = { { name = "good.mp3", duration = 300 } }
		for index = 1, 4 do
			files[#files + 1] = { name = "bad" .. index .. ".mp3", duration = 300 }
			bad["hub/bad" .. index .. ".mp3"] = true
		end
		local harness = in_hub({ hub = files }, { settings = { shuffle = false } })

		local failures = 0
		for _ = 1, 12 do
			if bad[harness:playing()] then
				failures = failures + 1
				harness:finish_song(0, true)
			else
				assert_equal(harness:playing(), good)
				harness:finish_song(300, false)
			end
		end
		assert_equal(failures, 4)
		assert_equal(harness:playing(), good)

		harness.mod.rescan_audio()
		harness:tick(0.1)
		harness:finish_song(300, false)
		assert_equal(harness:playing(), "hub/bad1.mp3")
	end)

	it("gives up on a folder whose songs end too soon only when that happens 3 times in a row, however the songs between them ended", function()
		local harness = in_hub()
		for _ = 1, 2 do
			harness:finish_song(0.1, false)
		end

		harness.client.elapsed = 10
		harness:tick(0.1)
		harness.mod.next_song()
		harness:finish_song(0.1, false)

		assert_equal(harness:playing() ~= nil, true)
	end)

	it("does not count a short song that played through, by its decoder's length while the library has none", function()
		local harness = in_hub({ hub = { { name = "short.mp3" }, { name = "other.mp3" } } })

		for _ = 1, 3 do
			harness:finish_song(2, false, 2)
		end

		assert_equal(#harness.client.plays, 4)
		assert_equal(harness:playing() ~= nil, true)
	end)

	it("lets loudness measuring try every song that could not be measured again on a rescan", function()
		local harness = in_hub()

		harness.mod.rescan_audio()

		assert_equal(harness.loudness.failures_forgotten, 1)
	end)

	it("tries a context again after a rescan, once it gave up", function()
		local harness = in_hub()
		for _ = 1, 2 do
			harness:finish_song(0, true)
		end

		harness.mod.rescan_audio()
		harness:tick(0.1)

		assert_equal(#harness.client.plays, 3)
		assert_equal(harness:playing() ~= nil, true)
	end)

	it("counts songs of unknown length that end at once, so they cannot reopen every frame", function()
		local harness = in_hub({ hub = { { name = "a.mp3" }, { name = "b.mp3" } } })

		for _ = 1, 3 do
			harness:finish_song(0.1, false)
		end

		assert_equal(harness:playing(), nil)
		assert_equal(#harness.client.plays, 3)
	end)

	it("does not count a short song that played through at twice its speed, by the real time it took", function()
		local songs = { hub = { { name = "a.mp3", duration = 4 }, { name = "b.mp3", duration = 4 } } }
		local harness = in_hub(songs, { settings = { use_speed_0 = true, playback_speed_0 = 200 } })

		-- A 4-second song at 200% plays for 2 real seconds, and its first update comes a frame after it started.
		for _ = 1, 5 do
			harness:finish_song(1.98, false)
		end

		assert_equal(#harness.client.plays, 6)
		assert_equal(harness:playing() ~= nil, true)
	end)

	it("does not count short songs that play through", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 2 }, { name = "b.mp3", duration = 2 } } })

		for _ = 1, 5 do
			harness:finish_song(2, false)
		end

		assert_equal(#harness.client.plays, 6)
		assert_equal(harness:playing() ~= nil, true)
	end)
end)

describe("MusicReplacer.lua resume points", function()
	it("resumes the explore song where it stopped once combat is over", function()
		local harness = in_mission()
		local explore_song = harness:playing()
		harness.client.position = 42

		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing():find("^combat/") ~= nil, true)

		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:playing(), explore_song)
		assert_equal(harness:last_play().opts.start_position, 42)
	end)

	it("forgets where songs stopped when Resume Songs is turned off", function()
		local harness = in_mission()
		harness.client.position = 42
		harness:fight(true)
		harness:settle()

		harness:set_setting("resume_songs", false)
		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:last_play().opts.start_position, nil)
	end)
end)

describe("MusicReplacer.lua songs kept open", function()
	local function in_fight_after_explore(settings)
		local harness = in_mission(settings)
		harness.client.position = 42
		harness:fight(true)
		harness:settle()
		return harness
	end

	it("keeps an interrupted song open for as long as its situation can come back, and lets go of it once it plays", function()
		local harness = in_fight_after_explore()
		harness:wait(600)
		assert_deep_equal(kept_open(harness), { ["explore/x.mp3"] = 42 })

		harness:fight(false)
		harness:wait(8)
		harness:settle()
		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(kept_open(harness)["explore/x.mp3"], nil)
	end)

	it("lets go of every song at a loading screen", function()
		local harness = in_fight_after_explore()

		harness:state("music_game_state", "loading")

		assert_deep_equal(kept_open(harness), {})
	end)

	-- DMF disables the hooks while the mod is off, so the game's music states do not show the loading screen then.
	it("lets go of every song at a loading screen with the mod turned off too, and keeps them until then", function()
		local harness = in_fight_after_explore()
		harness.client.position = 20
		harness.mod.on_disabled(false)
		harness:wait(600)
		harness.mod.on_game_state_changed("exit", "StateLoading")
		harness.mod.on_game_state_changed("enter", "StateGameplay")
		assert_deep_equal(kept_open(harness), { ["explore/x.mp3"] = 42, ["combat/c.mp3"] = 20 })

		harness.mod.on_game_state_changed("enter", "StateLoading")

		assert_deep_equal(kept_open(harness), {})
	end)

	it("lets go of a song whose file a rescan finds gone or replaced, and keeps it through any other rescan", function()
		local explore_files = {
			gone = { { name = "y.mp3", duration = 300 } },
			replaced = { { name = "x.mp3", duration = 300, size = 2 }, { name = "y.mp3", duration = 300 } },
			added = { { name = "x.mp3", duration = 300 }, { name = "y.mp3", duration = 300 }, { name = "z.mp3", duration = 300 } },
		}
		for change, files in pairs(explore_files) do
			local harness = in_mission()
			harness.mod.rescan_audio()
			harness.client.position = 42
			harness:fight(true)
			harness:settle()

			harness.library.files.explore = files
			harness.mod.rescan_audio()
			harness:tick(0.1)

			assert_deep_equal(kept_open(harness), change == "added" and { ["explore/x.mp3"] = 42 } or {}, change)
		end
	end)

	it("lets go of every song once Resume Songs is turned off", function()
		local harness = in_fight_after_explore()

		harness:set_setting("resume_songs", false)

		assert_deep_equal(kept_open(harness), {})
	end)

	it("keeps a paused song open until it resumes, with Resume Songs off and its file gone too", function()
		local harness = in_mission({ resume_songs = false })
		harness.client.position = 42
		harness.mod.pause_song()
		harness.library.files.explore = { { name = "y.mp3", duration = 300 } }
		harness.mod.rescan_audio()
		harness:wait(600)
		assert_deep_equal(kept_open(harness), { ["explore/x.mp3"] = 42 })

		harness.mod.pause_song()

		assert_equal(harness:last_play().opts.start_position, 42)
		assert_deep_equal(kept_open(harness), {})
	end)

	it("lets go of a paused song that Remove from Rotation takes out", function()
		local harness = in_mission()
		harness.client.position = 42
		harness.mod.pause_song()

		harness.mod.remove_song()
		harness.mod.remove_song()

		assert_deep_equal(kept_open(harness), {})
	end)

	it("continues a song that stopped past the length Windows gives, and not one within 10 seconds of its real end", function()
		-- Where the song stopped in one that Windows gives 300 seconds, the length it is found to have, and whether it continues.
		local cases = {
			{ position = 350, length = 300, continues = true },
			{ position = 299, length = 303, continues = false },
			{ position = 350, length = 353, continues = false },
		}
		for _, case in ipairs(cases) do
			local harness = in_mission()
			harness.client.position, harness.client.song_length = case.position, case.length

			harness:fight(true)
			harness:settle()

			assert_equal(kept_open(harness)["explore/x.mp3"], case.continues and case.position or nil)
		end
	end)
end)

describe("MusicReplacer.lua a song that situations share", function()
	local function song(name)
		return { name = name .. ".mp3", duration = 300 }
	end

	-- Explore and Combat hold the same lone song, and Horde another one, unless `files` says otherwise.
	local function in_mission_sharing(files, settings)
		local all_files = { explore = { song("a") }, combat = { song("a") }, horde = { song("h") } }
		for folder, songs in pairs(files or {}) do
			all_files[folder] = songs
		end
		local harness = MainHarness.new({ files = all_files, settings = settings })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		return harness
	end

	-- Each of these moves on to a situation once the song playing now is `position` seconds in.
	local function to_combat(harness, position)
		harness.client.position = position
		harness:state("music_combat", "normal")
		harness:fight(true)
		harness:wait(20)
	end

	local function to_horde(harness, position)
		harness.client.position = position
		harness:state("music_combat", "horde_low")
		harness:settle()
	end

	local function to_explore(harness, position)
		harness.client.position = position
		harness:fight(false)
		harness:state("music_combat", "normal")
		harness:wait(20)
	end

	-- The song playing now, where it was started from, and the path its open stream is kept under.
	local function assert_resumed(harness, file_path, position, parked_path)
		local opts = harness:last_play().opts
		assert_deep_equal({ harness:playing(), opts.start_position, opts.parked_path }, { file_path, position, parked_path })
	end

	it("continues where the last of them stopped it, in the one stream that is kept open", function()
		local harness = in_mission_sharing()
		to_combat(harness, 10)
		assert_equal(harness.client.retargets, 1)
		to_horde(harness, 50)
		assert_deep_equal(harness.client.options.resumable_songs(), { { file_path = "combat/a.mp3", position = 50, is_lone = true } })

		to_explore(harness, 5)
		assert_resumed(harness, "explore/a.mp3", 50, "combat/a.mp3")
		assert_equal(harness:logged("[resume] explore: explore/a.mp3 is the same song as combat/a.mp3, so it continues where that stopped"), true)
		assert_deep_equal(harness.client.options.resumable_songs(), {})

		to_horde(harness, 80)
		to_combat(harness, 5)
		assert_resumed(harness, "combat/a.mp3", 80, "explore/a.mp3")
	end)

	it("continues in a situation that plays it for the first time, when that situation's songs always continue", function()
		local harness = in_mission_sharing({ menu = { song("a") } })
		to_horde(harness, 10)
		to_combat(harness, 5)
		assert_resumed(harness, "combat/a.mp3", 10, "explore/a.mp3")

		to_horde(harness, 60)
		harness:state("options", "ingame_menu")
		harness:settle()
		assert_resumed(harness, "menu/a.mp3", 60, "combat/a.mp3")

		harness.client.position = 75
		harness:state("options", "None")
		harness:settle()
		assert_equal(harness:playing(), "horde/h.mp3")
		to_explore(harness, 5)
		assert_resumed(harness, "explore/a.mp3", 75, "menu/a.mp3")
	end)

	it("starts over in a new horde, which the situations that share the song then follow", function()
		local harness = in_mission_sharing({ combat = { song("c") }, horde = { song("a") } })
		to_horde(harness, 10)
		to_combat(harness, 60)
		assert_equal(harness:playing(), "combat/c.mp3")

		to_horde(harness, 5)
		assert_resumed(harness, "horde/a.mp3", nil, nil)
		to_combat(harness, 20)
		to_explore(harness, 5)
		assert_resumed(harness, "explore/a.mp3", 20, "horde/a.mp3")
	end)

	it("keeps a place in each folder when one of the folders holds other songs too", function()
		local explore_and_combat = {
			{ explore = { song("a"), song("b") }, combat = { song("a"), song("b") } },
			{ explore = { song("a") }, combat = { song("a"), song("b") } },
		}
		for _, files in ipairs(explore_and_combat) do
			local harness = in_mission_sharing(files)
			to_combat(harness, 10)
			local combat_song = harness:playing()
			to_horde(harness, 50)
			assert_deep_equal(kept_open(harness), { ["explore/a.mp3"] = 10, [combat_song] = 50 })

			to_explore(harness, 5)
			assert_resumed(harness, "explore/a.mp3", 10, "explore/a.mp3")
		end
	end)

	it("starts over near its end in the next situation too, and the others follow", function()
		local harness = in_mission_sharing()
		to_combat(harness, 10)
		to_horde(harness, 299)
		to_explore(harness, 5)
		assert_equal(harness:last_play().opts.start_position, nil)

		to_horde(harness, 20)
		to_combat(harness, 5)
		assert_resumed(harness, "combat/a.mp3", 20, "explore/a.mp3")
	end)

	it("continues across an override folder and a switch between the folders of one situation", function()
		local harness = in_mission_sharing({
			["explore/lm_cooling"] = { song("a") },
			["event/fortification_event"] = { song("a") },
			["event/escape_event"] = { song("e") },
		})
		harness.client.position = 10
		harness:state("music_objective", "fortification_event")
		harness:settle()
		assert_equal(harness:playing(), "event/fortification_event/a.mp3")

		harness.client.position = 50
		harness:state("music_objective", "escape_event")
		harness:wait(0.6)
		assert_equal(harness:playing(), "event/escape_event/e.mp3")
		harness:state("music_objective", "None")
		harness:wait(20)
		assert_resumed(harness, "explore/lm_cooling/a.mp3", 50, "event/fortification_event/a.mp3")
	end)

	it("continues Boss Near's song where Boss took it, from a folder with several songs too, and not once it ended there", function()
		for _, ends_in_boss in ipairs({ false, true }) do
			local harness = in_mission_sharing({ boss = { song("a"), song("b") }, event = { song("e") } })
			local far_boss = { { unit = "spawn", breed = "chaos_spawn", distance = 60 } }
			harness:bosses(far_boss)
			harness:settle()
			assert_equal(harness:playing(), "boss/a.mp3")

			harness.client.position = 10
			local boss = harness:new_boss("chaos_spawn")
			harness:boss_start(boss)
			harness:settle()
			if ends_in_boss then
				harness:finish_song(300)
				assert_equal(harness:playing(), "boss/b.mp3")
			end
			harness.client.position = 50
			harness:state("music_objective", "kill_event")
			harness:settle()
			assert_equal(harness:playing(), "event/e.mp3")

			harness:boss_end(boss)
			harness:bosses(far_boss)
			harness:state("music_objective", "None")
			harness:wait(20)
			if ends_in_boss then
				assert_equal(harness:last_play().opts.start_position, nil)
			else
				assert_resumed(harness, "boss/a.mp3", 50, "boss/a.mp3")
			end
		end
	end)

	it("continues where it was paused, in its own situation and in the next one", function()
		local harness = in_mission_sharing()
		to_combat(harness, 10)
		harness.client.position = 50
		harness.mod.pause_song()
		harness.mod.pause_song()
		assert_equal(harness:last_play().opts.start_position, 50)

		harness.client.position = 70
		harness.mod.pause_song()
		assert_deep_equal(kept_open(harness), { ["combat/a.mp3"] = 70 })
		to_explore(harness, 5)
		harness.mod.pause_song()
		assert_resumed(harness, "explore/a.mp3", 70, "combat/a.mp3")
	end)

	it("starts over once Let Songs Finish has played it to its end", function()
		local harness = in_mission_sharing({}, { let_songs_finish = true })
		to_combat(harness, 10)
		to_explore(harness, 50)
		assert_equal(harness:playing(), "combat/a.mp3")

		harness:finish_song(300)

		assert_resumed(harness, "explore/a.mp3", nil, nil)
	end)

	it("continues in the next situation after the one playing it is set to Vanilla or Silence, also while it is paused", function()
		for _, source in ipairs({ "game", "silence" }) do
			for _, is_paused in ipairs({ false, true }) do
				local harness = in_mission_sharing()
				to_combat(harness, 10)
				harness.client.position = 50
				if is_paused then
					harness.mod.pause_song()
				end
				harness:set_setting("source_combat", source)
				assert_equal(harness:playing(), nil)

				to_explore(harness, 0)
				if is_paused then
					harness.mod.pause_song()
				end
				assert_resumed(harness, "explore/a.mp3", 50, "combat/a.mp3")
			end
		end
	end)

	it("continues after a Vanilla or Silence marker played, and markers share nothing", function()
		for _, marker in ipairs({ "vanilla", "silence" }) do
			local harness = in_mission_sharing({ horde = { { name = marker } }, event = { { name = marker } } })
			to_combat(harness, 10)
			to_horde(harness, 50)
			harness:state("music_objective", "kill_event")
			harness:settle()
			assert_equal(harness:playing(), nil)
			harness:state("music_objective", "None")

			to_explore(harness, 0)
			assert_resumed(harness, "explore/a.mp3", 50, "combat/a.mp3")
		end
	end)

	it("continues once the audio output comes back, in its own situation and in the next one", function()
		for _, moves_on in ipairs({ false, true }) do
			local harness = in_mission_sharing()
			to_combat(harness, 10)
			harness.client.position = 50
			harness:tick(0.1)
			harness.client.available = false
			harness.client.current = nil
			harness:tick(0.1)
			if moves_on then
				to_explore(harness, 0)
			end

			harness.client.available = true
			harness:tick(0.1)

			assert_resumed(harness, moves_on and "explore/a.mp3" or "combat/a.mp3", 50, "combat/a.mp3")
		end
	end)

	it("continues in the other situations after Remove from Rotation takes it out of one", function()
		for _, is_paused in ipairs({ false, true }) do
			local harness = in_mission_sharing()
			to_combat(harness, 10)
			harness.client.position = 50
			if is_paused then
				harness.mod.pause_song()
			end
			harness.mod.remove_song()
			harness.mod.remove_song()
			assert_equal(harness:playing(), nil)

			to_explore(harness, 0)
			if is_paused then
				harness.mod.pause_song()
			end
			assert_resumed(harness, "explore/a.mp3", 50, "combat/a.mp3")
		end
	end)

	-- The song that Explore remembers is still in its folder, so it continues, and only Explore's next song is on its own.
	it("still continues where it stopped after another song joins one of the folders", function()
		local harness = in_mission_sharing()
		harness.mod.rescan_audio()
		to_combat(harness, 10)
		to_horde(harness, 50)
		harness.library.files.explore = { song("a"), song("b") }
		harness.mod.rescan_audio()
		harness:tick(0.1)

		to_explore(harness, 5)
		assert_resumed(harness, "explore/a.mp3", 50, "combat/a.mp3")
		assert_deep_equal(kept_open(harness), {})
		to_horde(harness, 80)
		to_combat(harness, 5)
		assert_resumed(harness, "combat/a.mp3", 80, "explore/a.mp3")

		to_horde(harness, 90)
		to_explore(harness, 5)
		harness:finish_song(300)
		assert_equal(harness:playing(), "explore/b.mp3")
		to_horde(harness, 30)
		to_combat(harness, 5)
		assert_equal(harness:last_play().opts.start_position, nil)
		to_horde(harness, 40)
		assert_deep_equal(kept_open(harness), { ["explore/b.mp3"] = 30, ["combat/a.mp3"] = 40 })
	end)

	it("starts over with Resume Songs off, and after a loading screen", function()
		local harness = in_mission_sharing({}, { resume_songs = false })
		to_combat(harness, 10)
		to_horde(harness, 50)
		to_explore(harness, 5)
		assert_resumed(harness, "explore/a.mp3", nil, nil)

		harness = in_mission_sharing()
		to_combat(harness, 10)
		to_horde(harness, 50)
		harness:state("music_game_state", "loading")
		assert_deep_equal(kept_open(harness), {})
	end)
end)

describe("MusicReplacer.lua rescans", function()
	it("keeps the song that is playing", function()
		local harness = in_hub()
		local plays = #harness.client.plays

		harness.mod.rescan_audio()
		harness:tick(0.1)

		assert_equal(#harness.client.plays, plays)
	end)

	it("starts a song at once for a context that had none", function()
		local harness = in_hub({ hub = {} })
		assert_equal(harness:playing(), nil)

		harness.library.files.hub = { { name = "new.mp3", duration = 200 } }
		harness.mod.rescan_audio()
		harness:tick(0.1)

		assert_equal(harness:playing(), "hub/new.mp3")
	end)
end)

describe("MusicReplacer.lua music per situation", function()
	it("leaves a context set to Vanilla to the game, even with songs in its folder", function()
		local harness = in_hub(nil, { settings = { source_hub = "game" } })

		assert_equal(harness:last_play(), nil)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")
		assert_equal(harness:logged("[playback] hub: set to the game's music"), true)
	end)

	it("silences a context set to Silence, playing nothing", function()
		local harness = in_hub(nil, { settings = { source_hub = "silence" } })

		assert_equal(harness:last_play(), nil)
		assert_equal(harness.engine:wwise_state("music_zone"), "None")
	end)

	it("fades a song out over Fade Length into Silence, and quickly into the game's music", function()
		local harness = in_hub()
		harness:set_setting("source_hub", "silence")
		assert_equal(harness.client.stop_seconds, 2)

		harness:set_setting("source_hub", "custom")
		harness:set_setting("source_hub", "game")
		assert_equal(harness.client.stop_seconds, nil)
	end)

	it("fades a song out into Silence over the situation's own Fade Length", function()
		local harness = in_hub(nil, { settings = { own_fade_hub = true, fade_seconds_hub = 6 } })
		harness:set_setting("source_hub", "silence")

		assert_equal(harness.client.stop_seconds, 6)
	end)

	it("follows a changed setting for the context playing now at once", function()
		local harness = in_hub()

		harness:set_setting("source_hub", "game")
		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")

		harness:set_setting("source_hub", "custom")
		assert_equal(harness:playing() ~= nil, true)
		assert_equal(harness.engine:wwise_state("music_zone"), "None")
	end)

	-- Walks from the hub into the Meat Grinder, with `settings` over the defaults and `files` in the library.
	local function in_meat_grinder(settings, files)
		local harness = MainHarness.new({ settings = settings, files = files })
		harness:cold_start_to_hub()
		harness:state("music_zone", "None")
		harness:state("music_game_state", "loading")
		harness:mission(nil)
		harness:wait(3)
		harness:mission("tg_shooting_range")
		harness:state("music_game_state", "mission")
		harness:wait(4)
		return harness
	end

	local MEAT_GRINDER_FILES = {
		meat_grinder = { { name = "m.mp3", duration = 300 } },
		event = { { name = "e.mp3", duration = 300 } },
		mission_briefing = { { name = "b.mp3", duration = 300 } },
		explore = { { name = "x.mp3", duration = 300 } },
		combat = { { name = "c.mp3", duration = 200 } },
	}

	-- Players try loadouts there for long stretches, so the dummies' fights must not switch the song.
	it("plays the Meat Grinder folder once chosen, keeps it through the dummies' fights, and silences it again at once", function()
		local harness = in_meat_grinder({ source_meat_grinder = "silence" }, MEAT_GRINDER_FILES)
		assert_equal(harness:playing(), nil)

		harness:set_setting("source_meat_grinder", "custom")
		assert_equal(harness:playing(), "meat_grinder/m.mp3")

		harness:fight(true)
		harness:state("music_combat", "boss")
		harness:wait(10)
		assert_equal(harness:playing(), "meat_grinder/m.mp3")

		harness:set_setting("source_meat_grinder", "silence")
		assert_equal(harness:playing(), nil)
		assert_equal(harness:logged("[playback] meat_grinder: set to silence"), true)
	end)

	-- A setting change is the player's own, so neither the short wait nor a loading screen's longer one applies.
	it("plays the situation One Situation picks, and switches at once to another, a loading screen's included", function()
		local harness = in_meat_grinder({ source_meat_grinder = "situation", meat_grinder_situation = "event" }, MEAT_GRINDER_FILES)
		assert_equal(harness:playing(), "event/e.mp3")

		harness:set_setting("meat_grinder_situation", "mission_briefing")
		assert_equal(harness:playing(), "mission_briefing/b.mp3")

		harness:set_setting("meat_grinder_situation", "explore")
		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("switches at once to the mission situations when Like a Mission is picked", function()
		local harness = in_meat_grinder({ source_meat_grinder = "custom" }, MEAT_GRINDER_FILES)
		assert_equal(harness:playing(), "meat_grinder/m.mp3")

		harness:set_setting("source_meat_grinder", "mission")

		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("plays the Meat Grinder once when Like a Mission gives way to Silence", function()
		local harness = in_meat_grinder({ source_meat_grinder = "mission" }, MEAT_GRINDER_FILES)

		harness:set_setting("source_meat_grinder", "silence")

		local silence_lines = 0
		for _, line in ipairs(harness.lines) do
			if line:find("[playback] meat_grinder: set to silence", 1, true) then
				silence_lines = silence_lines + 1
			end
		end
		assert_equal(silence_lines, 1)
	end)

	it("plays One Situation's pick by that situation's own choice in Music per Situation", function()
		local harness = in_meat_grinder({ source_meat_grinder = "situation", meat_grinder_situation = "event", source_event = "game" }, MEAT_GRINDER_FILES)

		assert_equal(harness:playing(), nil)
		assert_equal(harness:logged("[playback] event: set to the game's music"), true)
	end)
end)

describe("MusicReplacer.lua menus", function()
	it("plays the title screen's songs over the game's menu music, and leaves an empty character select to the game", function()
		local harness = MainHarness.new({ files = { title_screen = { { name = "t.mp3", duration = 200 } } } })

		harness:state("music_game_state", "title")
		harness:settle()
		assert_equal(harness:playing(), "title_screen/t.mp3")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")

		harness:state("music_game_state", "main_menu")
		harness:settle()
		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_game_state"), "main_menu")
	end)
end)

describe("MusicReplacer.lua situation volume", function()
	it("plays a situation's songs at its own Volume, and follows a change of it at once", function()
		local harness = MainHarness.new({
			files = { hub = { { name = "h.mp3", duration = 300 } } },
			settings = { volume_hub = 40 },
		})
		harness:cold_start_to_hub()
		harness:settle()

		assert_equal(harness:last_play().opts.share, 0.4)

		harness:set_setting("volume_hub", 70)
		assert_equal(harness.client.share, 0.7)

		harness:set_setting("volume_explore", 10)
		assert_equal(harness.client.share, 0.7)
	end)
end)

describe("MusicReplacer.lua situation fade length", function()
	it("crossfades into a situation and fades its songs' ends by its own Fade Length while Own Fade Length is on", function()
		local harness = in_hub(nil, { settings = { own_fade_hub = true, fade_seconds_hub = 6 } })

		assert_equal(harness:last_play().opts.fade_seconds, 6)
		assert_equal(harness:last_play().opts.end_fade_seconds, 6)
	end)

	it("leaves the fades to the Playback setting while Own Fade Length is off", function()
		local harness = in_hub(nil, { settings = { own_fade_hub = false, fade_seconds_hub = 6 } })

		assert_equal(harness:last_play().opts.fade_seconds, nil)
		assert_equal(harness:last_play().opts.end_fade_seconds, nil)
	end)

	it("fades the end of the song playing now by a Fade Length changed while it plays", function()
		local harness = in_hub(nil, { settings = { own_fade_hub = false, fade_seconds_hub = 6 } })

		harness:set_setting("own_fade_hub", true)
		assert_equal(harness.client.current.opts.end_fade_seconds, 6)

		harness:set_setting("fade_seconds_hub", 9)
		assert_equal(harness.client.current.opts.end_fade_seconds, 9)

		harness:set_setting("fade_seconds_explore", 3)
		assert_equal(harness.client.current.opts.end_fade_seconds, 9)

		harness:set_setting("own_fade_hub", false)
		assert_equal(harness.client.current.opts.end_fade_seconds, nil)
	end)
end)

describe("MusicReplacer.lua cutscenes", function()
	it("keeps the game's music in a cutscene by default, even with songs in its folder", function()
		local harness = MainHarness.new({ files = {
			hub = { { name = "h.mp3", duration = 300 } },
			cutscene = { { name = "c.mp3", duration = 300 } },
		} })
		harness:cold_start_to_hub()
		harness:settle()

		harness:state("music_game_state", "cinematic_pot")
		harness:settle()

		assert_equal(harness.mod:get("source_cutscene"), "game")
		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_game_state"), "cinematic_pot")
	end)

	it("plays the cutscene folder and silences the game's cutscene music with Custom", function()
		local harness = MainHarness.new({
			files = { cutscene = { { name = "c.mp3", duration = 300 } } },
			settings = { source_cutscene = "custom" },
		})
		harness:cold_start_to_hub()
		harness:settle()

		harness:state("music_game_state", "cinematic_pot")
		harness:settle()

		assert_equal(harness:playing(), "cutscene/c.mp3")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
	end)
end)

describe("MusicReplacer.lua the same lone song in two folders", function()
	-- Returns a harness that plays the title screen's song, with `character_select` as character select's files.
	local function on_title_screen(character_select)
		local harness = MainHarness.new({ files = { title_screen = { { name = "a.mp3", duration = 200 } }, character_select = character_select } })
		harness:state("music_game_state", "title")
		harness:settle()
		return harness
	end

	it("keeps playing it into the next context instead of starting it over", function()
		local harness = on_title_screen({ { name = "a.mp3", duration = 200 } })

		harness:state("music_game_state", "main_menu")
		harness:settle()

		assert_equal(#harness.client.plays, 1)
		assert_equal(harness:playing(), "character_select/a.mp3")
		assert_equal(harness:logged("[playback] character_select: continuing character_select/a.mp3, the same song as title_screen/a.mp3"), true)
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
	end)

	it("counts a failure of the continued song against the context it continued into", function()
		local harness = on_title_screen({ { name = "a.mp3", duration = 200 } })
		harness:state("music_game_state", "main_menu")
		harness:settle()

		harness:finish_song(0, true)

		assert_equal(harness:last_play().file_path, "character_select/a.mp3")
	end)

	it("starts over for a different file of the same name, or a folder with more than that song", function()
		local resized = on_title_screen({ { name = "a.mp3", duration = 200, size = 2 } })
		resized:state("music_game_state", "main_menu")
		resized:settle()
		assert_equal(#resized.client.plays, 2)

		local several = on_title_screen({ { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 200 } })
		several:state("music_game_state", "main_menu")
		several:settle()
		assert_equal(#several.client.plays, 2)
	end)
end)

describe("MusicReplacer.lua music events from the game", function()
	local EXPLORATION_EVENT = "wwise/events/music/play_exploration_music"

	it("stops the game's exploration music event at once while a custom song plays, and returns the game's IDs", function()
		local harness = in_mission()

		local playing_id, source_id = CLASS.WwiseWorld.trigger_resource_event({}, EXPLORATION_EVENT)

		assert_deep_equal(harness.engine.started_events, { EXPLORATION_EVENT })
		assert_deep_equal(harness.engine.stopped_events, { playing_id })
		assert_equal(source_id ~= nil, true)
	end)

	it("lets cutscene music play, and stops it once a custom song takes over", function()
		local harness = in_mission({ source_explore = "game" })
		local playing_id = CLASS.WwiseWorld.trigger_resource_event({}, "wwise/events/cinematics/play_cs03_music_116bpm")
		assert_deep_equal(harness.engine.stopped_events, {})

		harness:set_setting("source_explore", "custom")
		harness:settle()

		assert_deep_equal(harness.engine.stopped_events, { playing_id })
	end)

	-- A story mission's score screen leads through its debrief cutscene into the hub, with no loading screen in between.
	it("forgets a level's cutscene music once the level ends, even with no loading screen after it", function()
		local harness = MainHarness.new({
			files = { explore = { { name = "x.mp3", duration = 300 } }, hub = TWO_HUB_SONGS.hub },
		})
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		CLASS.WwiseWorld.trigger_resource_event({}, "wwise/events/cinematics/play_cs03_music_116bpm")

		harness:state("music_game_state", "victory")
		harness:wait(8)
		harness:state("music_game_state", "mission")
		harness:state("music_zone", "None")
		harness:state("music_game_state", "game_score_win")
		harness:wait(56)
		harness.engine.wwise_game_sync:on_gameplay_shutdown()
		harness:mission(nil)
		harness:debrief_cutscene_to_hub()
		harness:settle()

		assert_equal(harness:playing():match("^hub/") ~= nil, true)
		assert_deep_equal(harness.engine.stopped_events, {})
	end)

	-- DMF disables the mod's hooks while it is off, so the level the cutscene music belonged to can end unseen.
	it("forgets cutscene music when the mod is turned off", function()
		local harness = in_mission({ source_explore = "game" })
		CLASS.WwiseWorld.trigger_resource_event({}, "wwise/events/cinematics/play_cs03_music_116bpm")

		harness.mod.on_disabled(false)
		harness.mod.on_enabled(false)
		harness.engine:reassert_states({ "music_game_state", "music_zone", "music_combat", "music_objective" })
		harness:set_setting("source_explore", "custom")
		harness:settle()

		assert_equal(harness:playing() ~= nil, true)
		assert_deep_equal(harness.engine.stopped_events, {})
	end)

	it("lets the event play while the game's music plays", function()
		local harness = in_mission({ source_explore = "game" })

		local playing_id = CLASS.WwiseWorld.trigger_resource_event({}, EXPLORATION_EVENT)

		assert_equal(playing_id ~= nil, true)
		assert_deep_equal(harness.engine.stopped_events, {})
	end)
end)

describe("MusicReplacer.lua volume", function()
	it("sets the Custom Music Volume at startup and follows its changes", function()
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 } })
		assert_equal(harness.client.volume, 0.8)

		harness:set_setting("custom_music_volume", 30)
		assert_equal(harness.client.volume, 0.3)
	end)

	it("lowers the music to the Lowered Volume while a menu is open, and raises it once the menu closes", function()
		local harness = in_hub(nil, { settings = { lowered_volume = 40 } })
		assert_equal(harness.client.lowered_target, 1)

		harness:state("options", "ingame_menu")
		harness:tick(0.1)
		assert_equal(harness.client.lowered_target, 0.4)

		harness:state("options", "None")
		harness:wait(0.6)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("keeps the music lowered while moving from one menu to another", function()
		local harness = in_hub(nil, { settings = { lowered_volume = 40 } })
		harness:state("options", "vendor_menu")
		harness:tick(0.1)

		harness:state("options", "None")
		harness:wait(0.3)
		assert_equal(harness.client.lowered_target, 0.4)

		harness:state("options", "ingame_menu")
		harness:wait(1)
		assert_equal(harness.client.lowered_target, 0.4)
	end)

	it("leaves the music at full volume in a menu with Lower for Menus off", function()
		local harness = in_hub(nil, { settings = { lowered_volume = 40, lower_for_menus = false } })

		harness:state("options", "ingame_menu")
		harness:tick(0.1)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("still lowers the music for dialogue in a menu with Lower for Menus off", function()
		local harness = in_hub(nil, { settings = { lowered_volume = 40, lower_for_menus = false, lower_for_dialogue = true } })
		harness:state("options", "ingame_menu")
		harness:tick(0.1)

		harness:dialogue(true, 0.1)
		assert_equal(harness.client.lowered_target, 0.4)
		assert_equal(harness.overlay.options.snapshot().lowered_reason, "dialogue")
	end)

	it("raises the music once Lower for Menus is turned off while a menu is open", function()
		local harness = in_hub(nil, { settings = { lowered_volume = 40 } })
		harness:state("options", "ingame_menu")
		harness:tick(0.1)

		harness:set_setting("lower_for_menus", false)
		harness:wait(0.6)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("lowers the music to the Lowered Volume while someone speaks with Lower for Dialogue on, through the pauses between lines", function()
		local harness = in_hub(nil, { settings = { lowered_volume = 40, lower_for_dialogue = true } })

		harness:dialogue(true, 0.1)
		assert_equal(harness.client.lowered_target, 0.4)

		harness:dialogue(false, 1.9)
		assert_equal(harness.client.lowered_target, 0.4)

		harness:dialogue(false, 0.2)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("leaves the music at full volume for dialogue with Lower for Dialogue off, as it is by default", function()
		local harness = in_hub(nil, { settings = { lowered_volume = 40 } })

		harness:dialogue(true, 0.1)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("keeps the music lowered for a menu that stays open after the dialogue ends", function()
		local harness = in_hub(nil, { settings = { lowered_volume = 40, lower_for_dialogue = true } })
		harness:dialogue(true, 0.1)
		harness:state("options", "ingame_menu")
		harness:tick(0.1)

		harness:dialogue(false, 2)
		assert_equal(harness.client.lowered_target, 0.4)
	end)

	it("tells the overlay why the music is lowered, the menu over dialogue, and keeps the last reason while the music fades back up", function()
		local harness = in_hub(nil, { settings = { lowered_volume = 40, lower_for_dialogue = true } })
		local function reason()
			return harness.overlay.options.snapshot().lowered_reason
		end
		assert_equal(reason(), nil)

		harness:dialogue(true, 0.1)
		assert_equal(reason(), "dialogue")

		harness:state("options", "ingame_menu")
		harness:dialogue(true, 0.1)
		assert_equal(reason(), "menu")

		harness:state("options", "None")
		harness:dialogue(true, 0.6)
		assert_equal(reason(), "dialogue")

		harness:dialogue(false, 2.1)
		assert_equal(harness.client.lowered_target, 1)
		assert_equal(reason(), nil)

		-- The stand-in for the audio client reports its target as the level, so this stands in for the fade back up.
		harness.client.lowered_target = 0.7
		assert_equal(reason(), "dialogue")
	end)
end)

describe("MusicReplacer.lua voice chat", function()
	-- Returns the harness in the hub with another player in voice chat, and a function that has them speak or not and ticks once.
	local function in_voice_chat(settings, files)
		settings.lowered_volume = 40
		local harness = in_hub(files, { settings = settings })
		local friend = { is_speaking = false, is_muted_for_me = false, is_current_user = false }
		rawset(Managers, "chat", {
			connected_voip_channels = function() return { party = { participants = { friend = friend } } } end,
		})
		return harness, function(is_speaking, seconds)
			friend.is_speaking = is_speaking
			harness:tick(seconds)
		end
	end

	it("logs another player speaking, and leaves the music at full volume with Lower for Voice Chat off, as it is by default", function()
		local harness, speak = in_voice_chat({ lower_for_dialogue = true })

		speak(true, 0.1)
		assert_equal(harness.lines[#harness.lines], "[voice] another player speaks")
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("lowers the music while another player speaks, and for four seconds after by default", function()
		local harness, speak = in_voice_chat({ lower_for_voice_chat = true })
		speak(false, 0.1)
		assert_equal(harness.client.lowered_target, 1)

		speak(true, 0.1)
		assert_equal(harness.client.lowered_target, 0.4)

		speak(false, 3.9)
		assert_equal(harness.client.lowered_target, 0.4)

		speak(false, 0.2)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("starts the hold over each time another player speaks", function()
		local harness, speak = in_voice_chat({ lower_for_voice_chat = true, voice_chat_hold_seconds = 3 })
		speak(true, 0.1)
		speak(false, 2.9)
		speak(true, 0.1)

		speak(false, 2.9)
		assert_equal(harness.client.lowered_target, 0.4)
	end)

	it("lowers the music only while another player speaks with Voice Chat Hold at 0", function()
		local harness, speak = in_voice_chat({ lower_for_voice_chat = true, voice_chat_hold_seconds = 0 })

		speak(true, 0.1)
		assert_equal(harness.client.lowered_target, 0.4)

		speak(false, 0.1)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("follows a changed Voice Chat Hold during a hold, shorter and longer", function()
		local harness, speak = in_voice_chat({ lower_for_voice_chat = true })
		speak(true, 0.1)
		speak(false, 3)

		harness:set_setting("voice_chat_hold_seconds", 6)
		speak(false, 2)
		assert_equal(harness.client.lowered_target, 0.4)

		harness:set_setting("voice_chat_hold_seconds", 2)
		speak(false, 0.1)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("does not lower the music again when Voice Chat Hold is made longer after a hold", function()
		local harness, speak = in_voice_chat({ lower_for_voice_chat = true })
		speak(true, 0.1)
		speak(false, 5)

		harness:set_setting("voice_chat_hold_seconds", 10)
		speak(false, 0.1)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("keeps the rest of the hold when Lower for Voice Chat is turned off, as Lower for Dialogue does", function()
		local harness, speak = in_voice_chat({ lower_for_voice_chat = true })
		speak(true, 0.1)

		harness:set_setting("lower_for_voice_chat", false)
		speak(true, 3.9)
		assert_equal(harness.client.lowered_target, 0.4)

		speak(true, 0.2)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("leaves dialogue's two seconds as they are", function()
		local harness = in_voice_chat({ lower_for_voice_chat = true, lower_for_dialogue = true, voice_chat_hold_seconds = 10 })
		harness:dialogue(true, 0.1)

		harness:dialogue(false, 2.1)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("lowers to the same volume while a menu, dialogue, and voice chat overlap, and stays lowered until the last is over", function()
		local harness, speak = in_voice_chat({ lower_for_voice_chat = true, lower_for_dialogue = true, voice_chat_hold_seconds = 3 })
		harness:state("options", "ingame_menu")
		harness:dialogue(true, 0.1)
		speak(true, 0.1)
		assert_equal(harness.client.lowered_target, 0.4)

		harness:state("options", "None")
		harness:dialogue(false, 2.5)
		assert_equal(harness.client.lowered_target, 0.4)

		speak(false, 2.9)
		assert_equal(harness.client.lowered_target, 0.4)

		speak(false, 0.2)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("lowers Menu's own songs too", function()
		local harness, speak = in_voice_chat({ lower_for_voice_chat = true },
			{ hub = TWO_HUB_SONGS.hub, menu = { { name = "m.mp3", duration = 240 } } })
		harness:state("options", "ingame_menu")
		harness:wait(1)
		assert_equal(harness.client.lowered_target, 1)

		speak(true, 0.1)
		assert_equal(harness.client.lowered_target, 0.4)
	end)

	it("tells the overlay why the music is lowered, the menu first, then dialogue, then voice chat", function()
		local harness, speak = in_voice_chat({ lower_for_voice_chat = true, lower_for_dialogue = true })
		local function reason()
			return harness.overlay.options.snapshot().lowered_reason
		end

		speak(true, 0.1)
		assert_equal(reason(), "voice_chat")

		harness:dialogue(true, 0.1)
		assert_equal(reason(), "dialogue")

		harness:state("options", "ingame_menu")
		harness:tick(0.1)
		assert_equal(reason(), "menu")

		harness:state("options", "None")
		harness:tick(0.6)
		assert_equal(reason(), "dialogue")

		harness:dialogue(false, 2.1)
		assert_equal(reason(), "voice_chat")
	end)
end)

describe("MusicReplacer.lua vanilla music volume", function()
	local function music_parameter(harness)
		return harness.engine.wwise_parameters.options_music_slider
	end

	it("holds the game's music at the Vanilla Music Volume while it plays, and while your songs or silence play over it", function()
		local harness = in_hub(nil, { settings = { vanilla_music_volume = 50 } })
		assert_equal(harness:playing() ~= nil, true)
		assert_equal(music_parameter(harness), 50)

		harness:set_setting("source_hub", "game")
		harness:tick(0)
		assert_equal(music_parameter(harness), 50)

		harness:set_setting("source_hub", "silence")
		harness:tick(0)
		assert_equal(music_parameter(harness), 50)
	end)

	it("lowers the game's music for a Vanilla marker and for an empty folder", function()
		local marker = in_hub({ hub = { { name = "vanilla" } } }, { settings = { vanilla_music_volume = 40 } })
		assert_equal(music_parameter(marker), 40)

		local empty = in_hub({}, { settings = { vanilla_music_volume = 40 } })
		assert_equal(music_parameter(empty), 40)
	end)

	it("follows a change of the Vanilla Music Volume at once", function()
		local harness = in_hub(nil, { settings = { source_hub = "game" } })
		assert_equal(music_parameter(harness), 100)

		harness:set_setting("vanilla_music_volume", 25)
		harness:tick(0)
		assert_equal(music_parameter(harness), 25)
	end)

	it("sets the game's music back to the slider's level when turned off, and lowers it again when turned back on", function()
		local harness = in_hub(nil, { settings = { vanilla_music_volume = 50, source_hub = "game" } })
		assert_equal(music_parameter(harness), 50)

		harness.mod.on_disabled(false)
		assert_equal(music_parameter(harness), 100)
		harness:tick(0)
		assert_equal(music_parameter(harness), 100)

		harness.mod.on_enabled(false)
		harness:tick(0)
		assert_equal(music_parameter(harness), 50)
	end)

	it("sets the game's music back to the slider's level on a mod reload", function()
		local harness = in_hub(nil, { settings = { vanilla_music_volume = 50, source_hub = "game" } })
		assert_equal(music_parameter(harness), 50)

		harness.mod.on_unload(false)
		assert_equal(music_parameter(harness), 100)
	end)
end)

describe("MusicReplacer.lua spectating", function()
	-- Stands in for the game's camera, which follows a teammate while you spectate.
	-- Returns a function that starts or stops spectating and ticks once.
	local function with_camera(harness)
		local is_spectating = false
		local teammate_unit = { name = "teammate" }
		local teammate = { is_human_controlled = function() return true end }
		local you = {
			camera_handler = {
				is_observing = function() return is_spectating end,
				camera_follow_unit = function() return teammate_unit end,
			},
		}
		rawset(Managers.state, "extension", { has_system = function(_, name) return name == "side_system" end })
		rawset(Managers.state, "player_unit_spawn", {
			is_player_unit = function(_, unit) return unit == teammate_unit end,
			owner = function() return teammate end,
		})
		rawset(Managers, "player", { local_player = function() return you end })
		return function(spectating)
			is_spectating = spectating
			harness:tick(0)
		end
	end

	-- No state group carries Spectating, so whatever the game plays goes on until the song takes over.
	it("leaves the game's event music playing until Spectating's song starts", function()
		local harness = MainHarness.new({
			files = { spectating = { { name = "s.mp3", duration = 200 } } },
			settings = { source_spectating = "custom", source_event = "game" },
		})
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:state("music_objective", "kill_event")
		harness:wait(5)
		local spectate = with_camera(harness)

		spectate(true)
		harness:wait(0.3)
		assert_equal(harness.engine:wwise_state("music_objective"), "kill_event")

		harness:settle()
		assert_equal(harness:playing(), "spectating/s.mp3")
		assert_equal(harness.engine:wwise_state("music_objective"), "None")
	end)

	-- A mission's explore music, with songs in `spectating` too.
	local function in_mission_with_spectating_songs(settings)
		local harness = MainHarness.new({
			settings = settings,
			files = {
				explore = { { name = "x.mp3", duration = 300 }, { name = "y.mp3", duration = 300 } },
				spectating = { { name = "s.mp3", duration = 200 }, { name = "t.mp3", duration = 200 } },
				defeat = { { name = "d.mp3", duration = 200 } },
			},
		})
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		return harness
	end

	it("logs that you spectate a teammate, and leaves the music as it is while Spectating is skipped by default", function()
		local harness = in_mission_with_spectating_songs()
		local plays = #harness.client.plays
		local spectate = with_camera(harness)

		spectate(true)
		assert_equal(harness.lines[#harness.lines], "[spectate] spectating started, watching a teammate")
		harness:settle()
		assert_equal(#harness.client.plays, plays)
	end)

	it("plays Spectating's songs with Custom, at once even with Let Songs Finish on", function()
		local harness = in_mission_with_spectating_songs({ source_spectating = "custom", let_songs_finish = true })
		local spectate = with_camera(harness)

		spectate(true)
		harness:settle()

		assert_equal(harness:playing():find("^spectating/") ~= nil, true)
	end)

	it("hands the music back to the mission at once once you play again, even with Let Songs Finish on", function()
		local harness = in_mission_with_spectating_songs({ source_spectating = "custom", let_songs_finish = true })
		local explore_song = harness:playing()
		local spectate = with_camera(harness)
		spectate(true)
		harness:settle()
		assert_equal(harness:playing():find("^spectating/") ~= nil, true)

		spectate(false)
		harness:settle()

		assert_equal(harness:playing(), explore_song)
		assert_equal(harness.overlay.options.snapshot().after_song, nil)
	end)

	it("gives way to Defeat at once, even with Let Songs Finish on", function()
		local harness = in_mission_with_spectating_songs({ source_spectating = "custom", let_songs_finish = true })
		local spectate = with_camera(harness)
		spectate(true)
		harness:settle()

		harness:state("music_game_state", "defeat")
		harness:settle()

		assert_equal(harness:playing(), "defeat/d.mp3")
	end)

	it("starts a new Spectating song each time, and resumes the explore song after", function()
		local harness = in_mission_with_spectating_songs({ source_spectating = "custom" })
		local explore_song = harness:playing()
		local spectate = with_camera(harness)

		harness.client.position = 42
		spectate(true)
		harness:settle()
		local first_song = harness:playing()
		harness.client.position = 60
		spectate(false)
		harness:settle()
		assert_equal(harness:playing(), explore_song)
		assert_equal(harness:last_play().opts.start_position, 42)

		spectate(true)
		harness:settle()
		assert_equal(harness:playing():find("^spectating/") ~= nil, true)
		assert_equal(harness:playing() ~= first_song, true)
		assert_equal(harness:last_play().opts.start_position, nil)
	end)
end)

describe("MusicReplacer.lua the Menu situation", function()
	local HUB_AND_MENU = { hub = TWO_HUB_SONGS.hub, menu = { { name = "m.mp3", duration = 240 } } }

	-- Opens `view_names` in the game's UI, lowest first, each declaring the menu state given for it.
	local function open_views(views)
		local settings = {}
		local view_names = {}
		for _, view in ipairs(views) do
			settings[view[1]] = { wwise_states = { options = view[2] } }
			view_names[#view_names + 1] = view[1]
		end
		package.loaded["scripts/ui/views/views"] = settings
		rawset(Managers, "ui", { active_views = function() return view_names end })
	end

	it("plays a vendor's own folder inside menu, while the other menus leave the hub's song playing", function()
		local harness = in_hub({ hub = TWO_HUB_SONGS.hub, ["menu/crafting_view"] = { { name = "hadron.mp3", duration = 240 } } })
		local hub_song = harness:playing()

		open_views({ { "system_view", "ingame_menu" } })
		harness:state("options", "ingame_menu")
		harness:settle()
		assert_equal(harness:playing(), hub_song)

		open_views({ { "crafting_view", "vendor_menu" } })
		harness:state("options", "vendor_menu")
		harness:settle()
		assert_equal(harness:playing(), "menu/crafting_view/hadron.mp3")
		assert_equal(harness.overlay.options.snapshot().folder, "menu/crafting_view")
	end)

	it("plays Menu's songs again after a rescan in the open menu, once they had failed", function()
		local harness = in_hub(HUB_AND_MENU)
		harness:state("options", "ingame_menu")
		harness:settle()
		harness:finish_song(0, true)
		harness:settle()
		assert_equal(harness:playing():find("^hub/") ~= nil, true)

		harness.mod.rescan_audio()
		harness:tick(0)
		harness:settle()

		assert_equal(harness:playing(), "menu/m.mp3")
	end)

	it("follows Menu's new choice when it changes right after Menu's last song failed", function()
		for source, status in pairs({ silence = "Silence", game = "Vanilla" }) do
			local harness = in_hub(HUB_AND_MENU)
			harness:state("options", "ingame_menu")
			harness:settle()
			harness:finish_song(0, true)
			harness:tick(0.1)

			harness:set_setting("source_menu", source)
			harness:settle()

			local snapshot = harness.overlay.options.snapshot()
			assert_equal(snapshot.context, "menu")
			assert_equal(snapshot.status, status)
			assert_equal(harness:playing(), nil)
		end
	end)

	it("makes a vendor's folder with Make Override Folder while the hub's song plays on", function()
		local harness = in_hub({ hub = TWO_HUB_SONGS.hub })
		local hub_song = harness:playing()
		open_views({ { "crafting_view", "vendor_menu" } })
		harness:state("options", "vendor_menu")
		harness:settle()

		harness.mod.make_override_folder()

		assert_deep_equal(harness.library.files["menu/crafting_view"], {})
		assert_equal(harness:playing(), hub_song)

		harness.mod.make_override_folder()
		harness.mod.make_override_folder()

		assert_equal(harness.library.files["menu/crafting_view"], nil)
		assert_deep_equal(harness.library.files["menu/hub"], {})
	end)

	it("keeps the hub's song lowered until a vendor's own songs take over from it", function()
		local harness = in_hub({ hub = TWO_HUB_SONGS.hub, ["menu/crafting_view"] = { { name = "hadron.mp3", duration = 240 } } },
			{ settings = { lowered_volume = 40 } })
		local hub_song = harness:playing()
		open_views({ { "system_view", "ingame_menu" } })
		harness:state("options", "ingame_menu")
		harness:settle()
		assert_equal(harness.client.lowered_target, 0.4)

		open_views({ { "crafting_view", "vendor_menu" } })
		harness:state("options", "vendor_menu")
		harness:wait(0.55)
		assert_equal(harness:playing(), hub_song)
		assert_equal(harness.client.lowered_target, 0.4)

		harness:settle()
		assert_equal(harness:playing(), "menu/crafting_view/hadron.mp3")
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("leaves the hub's song at full volume until the Esc menu's own songs take over from it", function()
		local harness = in_hub(HUB_AND_MENU, { settings = { lowered_volume = 40 } })

		harness:state("options", "ingame_menu")
		harness:wait(0.3)
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("lowers Menu's own songs too while someone speaks with Lower for Dialogue on", function()
		local harness = in_hub(HUB_AND_MENU, { settings = { lowered_volume = 40, lower_for_dialogue = true } })
		harness:state("options", "ingame_menu")
		harness:settle()
		assert_equal(harness:playing(), "menu/m.mp3")
		assert_equal(harness.client.lowered_target, 1)

		harness:dialogue(true, 0.1)
		assert_equal(harness.client.lowered_target, 0.4)
	end)

	it("tells the overlay the situation underneath, and which of the menu's names plays, has a folder, or has none", function()
		local harness = in_hub({
			hub = TWO_HUB_SONGS.hub,
			["menu/crafting_view"] = { { name = "c.mp3", duration = 240 } },
			["menu/vendor_menu"] = { { name = "v.mp3", duration = 240 } },
		})

		open_views({ { "system_view", "ingame_menu" }, { "crafting_view", "vendor_menu" } })
		harness:state("options", "vendor_menu")
		harness:settle()

		local snapshot = harness.overlay.options.snapshot()
		assert_equal(harness:playing(), "menu/crafting_view/c.mp3")
		assert_equal(snapshot.underneath, "<source_hub>")
		assert_equal(snapshot.underneath_source, "custom")
		assert_deep_equal(snapshot.overrides, {
			{ name = "crafting_view", state = "playing" }, { name = "vendor_menu", state = "folder" }, { name = "hub", state = "none" },
		})
	end)

	it("plays a folder named after the situation underneath, such as menu\\hub", function()
		local harness = in_hub({ hub = TWO_HUB_SONGS.hub, ["menu/hub"] = { { name = "h.mp3", duration = 240 } } })

		open_views({ { "system_view", "ingame_menu" } })
		harness:state("options", "ingame_menu")
		harness:settle()

		assert_equal(harness:playing(), "menu/hub/h.mp3")
	end)

	it("plays a combined folder such as menu\\ingame_menu+hub only in that menu over that situation", function()
		local harness = in_hub({ hub = TWO_HUB_SONGS.hub, ["menu/ingame_menu+hub"] = { { name = "e.mp3", duration = 240 } } })
		local hub_song = harness:playing()

		open_views({ { "crafting_view", "vendor_menu" } })
		harness:state("options", "vendor_menu")
		harness:settle()
		assert_equal(harness:playing(), hub_song)

		open_views({ { "system_view", "ingame_menu" } })
		harness:state("options", "ingame_menu")
		harness:settle()
		assert_equal(harness:playing(), "menu/ingame_menu+hub/e.mp3")
	end)

	it("plays Menu's songs over the hub while a menu is open, and continues the hub's song where it stopped once it closes", function()
		local harness = in_hub(HUB_AND_MENU)
		local hub_song = harness:playing()
		harness.client.position = 42

		harness:state("options", "ingame_menu")
		harness:settle()
		assert_equal(harness:playing(), "menu/m.mp3")

		harness:state("options", "None")
		harness:settle()

		assert_equal(harness:playing(), hub_song)
		assert_equal(harness:logged("[resume] hub: remembering " .. hub_song .. " at 42.0s"), true)
	end)

	it("continues each menu folder's song, whichever of the folders and other situations play in between", function()
		local harness = in_hub({
			hub = { { name = "a.mp3", duration = 300 } },
			menu = { { name = "a.mp3", duration = 300 } },
			["menu/inventory_background_view"] = { { name = "i.mp3", duration = 300 } },
		})
		local function open(views, position)
			harness.client.position = position
			open_views(views)
			harness:state("options", #views > 0 and "ingame_menu" or "None")
			harness:settle()
		end
		local ESC_MENU, INVENTORY = { "system_view", "ingame_menu" }, { "inventory_background_view", "ingame_menu" }

		open({ INVENTORY }, 20)
		assert_equal(harness:playing(), "menu/inventory_background_view/i.mp3")
		open({ ESC_MENU }, 30)
		harness:wait(0.6)
		assert_equal(harness:playing(), "menu/a.mp3")
		assert_equal(harness:last_play().opts.start_position, 20)

		-- The hub plays the lone song on from Menu, so Menu's main folder continues where the hub stopped it.
		open({}, 40)
		assert_equal(harness:playing(), "hub/a.mp3")
		open({ INVENTORY }, 221.4)
		assert_equal(harness:playing(), "menu/inventory_background_view/i.mp3")
		assert_equal(harness:last_play().opts.start_position, 30)
		open({ ESC_MENU }, 50)
		harness:wait(0.6)
		assert_equal(harness:playing(), "menu/a.mp3")
		assert_equal(harness:last_play().opts.start_position, 221.4)
	end)

	it("continues the main menu folder's song after a menu with a folder of its own came first", function()
		local harness = in_hub({
			hub = TWO_HUB_SONGS.hub,
			menu = { { name = "m.mp3", duration = 300 }, { name = "n.mp3", duration = 300 } },
			["menu/inventory_background_view"] = { { name = "i.mp3", duration = 300 } },
		})
		open_views({ { "system_view", "ingame_menu" } })
		harness:state("options", "ingame_menu")
		harness:settle()
		local menu_song = harness:playing()
		harness.client.position = 221.4
		harness:state("options", "None")
		harness:settle()

		open_views({ { "system_view", "ingame_menu" }, { "inventory_background_view", "ingame_menu" } })
		harness:state("options", "ingame_menu")
		harness:settle()
		assert_equal(harness:playing(), "menu/inventory_background_view/i.mp3")
		open_views({ { "system_view", "ingame_menu" } })
		harness:wait(0.6)

		assert_equal(harness:playing(), menu_song)
		assert_equal(harness:last_play().opts.start_position, 221.4)
	end)

	it("silences the game's music of the situation underneath, such as character select's, while Menu's song plays", function()
		local harness = MainHarness.new({ files = { menu = { { name = "m.mp3", duration = 240 } } } })
		harness:state("music_game_state", "title")
		harness:state("music_game_state", "main_menu")
		harness:settle()
		assert_equal(harness:playing(), nil)

		harness:state("options", "vendor_menu")
		harness:settle()

		assert_equal(harness:playing(), "menu/m.mp3")
		assert_equal(harness:logged("[suppress] forcing music_game_state main_menu -> None"), true)
	end)

	it("gives way to the hub once Remove from Rotation takes Menu's last song out", function()
		local harness = in_hub(HUB_AND_MENU)
		harness:state("options", "ingame_menu")
		harness:settle()
		assert_equal(harness:playing(), "menu/m.mp3")

		harness.mod.remove_song()
		harness.mod.remove_song()
		assert_equal(harness:playing(), nil)
		harness:settle()

		assert_equal(harness:playing():match("^hub/") ~= nil, true)
		assert_equal(harness:logged("[playback] menu: no songs left to play, so the situation underneath plays"), true)
	end)

	it("gives way to the hub once Menu's songs end at once three times in a row", function()
		local harness = in_hub(HUB_AND_MENU)
		harness:state("options", "ingame_menu")
		harness:settle()

		for _ = 1, 3 do
			harness:finish_song(0.1, false)
		end
		harness:settle()

		assert_equal(harness:playing():match("^hub/") ~= nil, true)
	end)

	it("leaves the hub's song playing in a menu while Menu's folder is empty", function()
		local harness = in_hub()
		local plays = #harness.client.plays

		harness:state("options", "ingame_menu")
		harness:settle()

		assert_equal(#harness.client.plays, plays)
	end)

	it("plays the game's music in a menu with Menu set to Vanilla, even with no songs of its own", function()
		local harness = in_hub(nil, { settings = { source_menu = "game" } })

		harness:state("options", "ingame_menu")
		harness:settle()

		assert_equal(harness:playing(), nil)
	end)

	it("plays Menu's own songs at full volume, and lowers only the situation's songs to the Lowered Volume", function()
		local harness = in_hub(HUB_AND_MENU, { settings = { lowered_volume = 40 } })

		harness:state("options", "ingame_menu")
		harness:settle()

		assert_equal(harness:playing(), "menu/m.mp3")
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("keeps the score screen's songs at full volume, since the score screen is no menu", function()
		local harness = MainHarness.new({ settings = { lowered_volume = 40 }, files = {
			explore = { { name = "x.mp3", duration = 300 } },
			victory = { { name = "v.mp3", duration = 300 } },
			menu = { { name = "m.mp3", duration = 240 } },
		} })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		harness:state("music_game_state", "victory")
		harness:wait(8)
		harness:state("music_game_state", "mission")
		harness:state("music_game_state", "game_score_win")
		harness:state("options", "ingame_menu")
		harness:settle()

		assert_equal(harness:playing(), "victory/v.mp3")
		assert_equal(harness.client.lowered_target, 1)
	end)

	it("plays the cutscene folder at full volume through a cutscene video, with songs in menu and its override folder too", function()
		local harness = in_hub({
			hub = TWO_HUB_SONGS.hub,
			cutscene = { { name = "c.mp3", duration = 300 } },
			menu = { { name = "m.mp3", duration = 240 } },
			["menu/cutscene"] = { { name = "mc.mp3", duration = 240 } },
		}, { settings = { source_cutscene = "custom", lowered_volume = 40 } })

		harness:state("options", "cinematic")
		harness:state("music_game_state", "cinematic")
		harness:settle()

		local snapshot = harness.overlay.options.snapshot()
		assert_equal(harness:playing(), "cutscene/c.mp3")
		assert_equal(harness.client.lowered_target, 1)
		assert_equal(snapshot.context, "cutscene")
		assert_equal(snapshot.underneath, nil)
		assert_equal(snapshot.overrides, nil)
	end)

	it("leaves Cutscene's songs at full volume through a cutscene video with no songs in menu", function()
		local harness = in_hub({ hub = TWO_HUB_SONGS.hub, cutscene = { { name = "c.mp3", duration = 300 } } },
			{ settings = { source_cutscene = "custom", lowered_volume = 40 } })

		harness:state("options", "cinematic")
		harness:state("music_game_state", "cinematic")
		harness:settle()

		assert_equal(harness:playing(), "cutscene/c.mp3")
		assert_equal(harness.client.lowered_target, 1)
	end)
end)

describe("MusicReplacer.lua evening out loudness", function()
	it("measures in the background only while the mod is on, starting with the song playing now", function()
		local harness = in_hub()
		assert_deep_equal(harness.loudness.updates[#harness.loudness.updates], { file_path = harness:playing(), folder = "hub", context = "hub" })

		local updates = #harness.loudness.updates
		harness.mod.on_disabled(false)
		harness:wait(1)
		assert_equal(#harness.loudness.updates, updates)
	end)

	it("evens out loudness by default", function()
		local harness = in_hub()
		assert_equal(harness.loudness.enabled, true)
	end)

	it("turns evening out on and off with its setting, applying it to the songs playing now", function()
		local harness = in_hub(nil, { settings = { normalize_loudness = false } })
		assert_equal(harness.loudness.enabled, false)

		harness:set_setting("normalize_loudness", true)

		assert_equal(harness.loudness.enabled, true)
		assert_equal(harness.client.levels_refreshed, 1)
		assert_equal(harness:logged("[loudness] evening out turned on"), true)
	end)

	it("logs each song's loudness with its playback line while evening out is on", function()
		local harness = MainHarness.new({ files = TWO_HUB_SONGS, settings = { normalize_loudness = true } })
		harness.loudness.levels["hub/a.mp3"] = 0.5
		harness:cold_start_to_hub()
		harness:settle()

		assert_equal(harness:logged("[playback] hub: playing hub/a.mp3 (duration=200, level 0.50)"), true)
	end)
end)

describe("MusicReplacer.lua loading", function()
	it("logs why the tooltips have no color, and nothing about them otherwise", function()
		local function color_lines(harness)
			local found = {}
			for _, line in ipairs(harness.lines) do
				found[#found + 1] = line:match("^%[startup%] the tooltips .+$")
			end
			return found
		end

		assert_deep_equal(color_lines(MainHarness.new()), {})
		assert_deep_equal(color_lines(MainHarness.new({ tooltip_color_error = "input_utils.lua:1: gone" })),
			{ "[startup] the tooltips in the mod options have no color: input_utils.lua:1: gone" })
	end)

	local FILES = {
		hub = { { name = "h.mp3", duration = 300 } },
		loading = { { name = "l1.mp3", duration = 300 } },
		mission_briefing = { { name = "m1.mp3", duration = 300 }, { name = "m2.mp3", duration = 300 } },
		mission_preparation = { { name = "p.mp3", duration = 300 } },
		explore = { { name = "x.mp3", duration = 300 } },
	}

	-- Returns a harness that has settled in the hub, after the first loading screen played l1.mp3.
	local function in_hub_with(files)
		local harness = MainHarness.new({ files = files })
		harness:cold_start_to_hub()
		harness:settle()
		return harness
	end

	it("carries the hub song straight into the preparation song past the short loading screen before it", function()
		local harness = in_hub_with(FILES)
		local plays = #harness.client.plays

		harness:leave_hub()
		harness:wait(2)
		harness:state("music_game_state", "loadout")
		harness:settle()

		assert_equal(#harness.client.plays, plays + 1)
		assert_equal(harness:playing(), "mission_preparation/p.mp3")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
	end)

	it("plays the hub song on through Havoc's reward screen, with the game's music silenced there", function()
		local harness = in_hub_with(FILES)
		local plays = #harness.client.plays

		harness:state("options", "vendor_menu")
		harness:state("music_game_state", "loadout")
		harness:settle()

		assert_equal(#harness.client.plays, plays)
		assert_equal(harness:playing(), "hub/h.mp3")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
	end)

	it("plays the Menu song on through Havoc's reward screen, with the game's music silenced there", function()
		local harness = in_hub_with({
			hub = FILES.hub,
			mission_preparation = FILES.mission_preparation,
			menu = { { name = "menu.mp3", duration = 300 } },
		})
		harness:state("options", "vendor_menu")
		harness:settle()
		local plays = #harness.client.plays

		harness:state("music_game_state", "loadout")
		harness:settle()

		assert_equal(#harness.client.plays, plays)
		assert_equal(harness:playing(), "menu/menu.mp3")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
	end)

	it("leaves Havoc's reward screen to the game while Hub is set to Vanilla", function()
		local harness = MainHarness.new({ files = FILES, settings = { source_hub = "game" } })
		harness:cold_start_to_hub()
		harness:settle()

		harness:state("music_game_state", "loadout")
		harness:settle()

		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_game_state"), "loadout")
	end)

	it("plays the havoc folder from the start of the preparation screen and the briefing, with no other song as the level loads", function()
		local harness = in_hub_with({
			hub = FILES.hub,
			mission_preparation = FILES.mission_preparation,
			["mission_preparation/havoc"] = { { name = "havoc_p.mp3", duration = 300 } },
			mission_briefing = FILES.mission_briefing,
			["mission_briefing/havoc"] = { { name = "havoc_m.mp3", duration = 300 } },
		})
		harness:leave_hub()
		harness.engine:set_mechanism_mission("lm_cooling", {}, "lm_cooling;20;default;renegade;mutator_havoc_tougher_skin;1.1;4;4")
		local plays = #harness.client.plays

		harness:state("music_game_state", "loadout")
		harness:settle()
		assert_equal(harness:playing(), "mission_preparation/havoc/havoc_p.mp3")

		harness:state("music_game_state", "loading")
		harness:state("music_game_state", "mission_briefing")
		harness:settle()
		assert_equal(harness:playing(), "mission_briefing/havoc/havoc_m.mp3")

		harness:state("music_zone", "zone_3")
		harness:mission("lm_cooling")
		harness:wait(3)
		assert_equal(harness:playing(), "mission_briefing/havoc/havoc_m.mp3")
		assert_equal(#harness.client.plays, plays + 2)
	end)

	it("plays the circumstance's folder from the start of the preparation screen and the briefing, and on through the score screen", function()
		local harness = in_hub_with({
			hub = FILES.hub,
			mission_preparation = FILES.mission_preparation,
			["mission_preparation/darkness_01"] = { { name = "dark_p.mp3", duration = 300 } },
			mission_briefing = FILES.mission_briefing,
			["mission_briefing/darkness_01"] = { { name = "dark_m.mp3", duration = 300 } },
			victory = { { name = "v.mp3", duration = 300 } },
			["victory/darkness_01"] = { { name = "dark_v.mp3", duration = 300 } },
		})
		harness:leave_hub()
		harness.engine:set_mechanism_mission("lm_cooling", {}, nil, "darkness_01")
		local plays = #harness.client.plays

		harness:state("music_game_state", "loadout")
		harness:settle()
		assert_equal(harness:playing(), "mission_preparation/darkness_01/dark_p.mp3")

		harness:state("music_game_state", "loading")
		harness:state("music_game_state", "mission_briefing")
		harness:settle()
		assert_equal(harness:playing(), "mission_briefing/darkness_01/dark_m.mp3")

		harness:state("music_zone", "zone_3")
		harness:state("circumstance", "darkness_01")
		harness:mission("lm_cooling")
		harness:wait(3)
		assert_equal(harness:playing(), "mission_briefing/darkness_01/dark_m.mp3")
		assert_equal(#harness.client.plays, plays + 2)

		harness:state("music_game_state", "mission_intro")
		harness:wait(5)
		harness:state("music_game_state", "mission")
		harness:wait(5)
		harness:state("music_game_state", "victory")
		harness:settle()
		assert_equal(harness:playing(), "victory/darkness_01/dark_v.mp3")
		local plays_in_victory = #harness.client.plays

		harness:state("music_game_state", "mission")
		harness:state("music_zone", "None")
		harness:state("circumstance", "None")
		harness:state("music_game_state", "game_score_win")
		harness:mission(nil)
		harness:wait(5)
		assert_equal(harness:playing(), "victory/darkness_01/dark_v.mp3")
		assert_equal(#harness.client.plays, plays_in_victory)
	end)

	it("continues the preparation song where it stopped after every menu over it, the first included", function()
		for _, loading_seconds in ipairs({ 2, 5 }) do
			local harness = in_hub_with({
				hub = FILES.hub,
				loading = FILES.loading,
				menu = { { name = "m.mp3", duration = 240 } },
				mission_preparation = { { name = "p1.mp3", duration = 300 }, { name = "p2.mp3", duration = 300 } },
			})
			harness:leave_hub()
			harness:wait(loading_seconds)
			harness:state("music_game_state", "loadout")
			harness:settle()
			assert_equal(harness:playing(), "mission_preparation/p1.mp3")

			for _ = 1, 2 do
				harness.client.position = 42
				harness:state("options", "ingame_menu")
				harness:settle()
				assert_equal(harness:playing(), "menu/m.mp3")

				harness:state("options", "None")
				harness:settle()
				assert_equal(harness:playing(), "mission_preparation/p1.mp3")
				assert_equal(harness:last_play().opts.start_position, 42)
			end
		end
	end)

	-- Only a change the setting makes itself skips the wait, so the game's own change keeps it.
	it("keeps the loading screen's wait through a setting change that leaves the situation as it is", function()
		local harness = in_hub_with(FILES)
		local plays = #harness.client.plays

		harness:leave_hub()
		harness:wait(0.5)
		harness:set_setting("captain_boss_music", true)
		assert_equal(harness:playing(), "hub/h.mp3")

		harness:wait(1.5)
		harness:state("music_game_state", "loadout")
		harness:settle()

		assert_equal(#harness.client.plays, plays + 1)
		assert_equal(harness:playing(), "mission_preparation/p.mp3")
	end)

	it("plays the loading folder on a long loading screen before the preparation screen, a fresh song in the briefing, the game's intro music with no intro songs, then explore", function()
		local harness = in_hub_with(FILES)
		harness:leave_hub()
		harness:wait(5)
		assert_equal(harness:playing(), "loading/l1.mp3")
		harness.client.position = 42

		harness:state("music_game_state", "loadout")
		harness:settle()
		assert_equal(harness:playing(), "mission_preparation/p.mp3")

		harness:state("music_game_state", "loading")
		harness:state("music_game_state", "mission_briefing")
		harness:state("music_zone", "zone_3")
		harness:mission("lm_cooling")
		harness:wait(3.1)

		assert_equal(harness:playing(), "mission_briefing/m1.mp3")
		assert_equal(harness:last_play().opts.start_position, nil)

		harness:state("music_game_state", "mission_intro")
		harness:settle()

		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_game_state"), "mission_intro")

		harness:state("music_game_state", "mission")
		harness:settle()

		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("plays the intro folder within the normal wait after the briefing, with the game's intro music and its stinger silenced", function()
		local files = { mission_intro = { { name = "i.mp3", duration = 300 } } }
		for context_name, songs in pairs(FILES) do
			files[context_name] = songs
		end
		local harness = in_hub_with(files)
		harness:leave_hub()
		harness:state("music_game_state", "mission_briefing")
		harness:state("music_zone", "zone_3")
		harness:mission("lm_cooling")
		harness:wait(3.1)
		harness:set_setting("source_mission_briefing", "game")
		harness:settle()

		harness:state("music_game_state", "mission_intro")
		local stinger_id = CLASS.WwiseWorld.trigger_resource_event({}, "wwise/events/cinematics/play_mission_intro_stinger_generic")
		harness:settle()

		assert_equal(harness:playing(), "mission_intro/i.mp3")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
		assert_deep_equal(harness.engine.stopped_events, { stinger_id })
	end)

	it("starts the briefing song within the normal wait after the preparation screen, so the game's briefing music barely plays", function()
		local harness = in_hub_with(FILES)
		harness:leave_hub()
		harness:wait(2)
		harness:state("music_game_state", "loadout")
		harness:settle()
		assert_equal(harness:playing(), "mission_preparation/p.mp3")

		harness:state("music_game_state", "loading")
		harness:state("music_game_state", "mission_briefing")
		harness:wait(0.7)

		assert_equal(harness:playing():find("^mission_briefing/") ~= nil, true)
	end)

	-- The prologue reports its level for about two seconds before its intro starts.
	it("waits out an intro that follows a level's arrival straight from a loading screen, and plays nothing of the level before it", function()
		local harness = in_hub_with(FILES)
		harness:leave_hub()
		harness:wait(5)
		local plays = #harness.client.plays

		harness:state("music_zone", "prologue")
		harness:mission("prologue")
		harness:state("music_game_state", "mission")
		harness:wait(2)
		harness:state("music_game_state", "mission_intro")
		harness:settle()

		assert_equal(#harness.client.plays, plays)
		assert_equal(harness:playing(), nil)
	end)

	it("plays a level reached straight from a loading screen after the long wait", function()
		local harness = in_hub_with(FILES)
		harness:leave_hub()
		harness:wait(5)

		harness:state("music_zone", "zone_3")
		harness:mission("lm_cooling")
		harness:state("music_game_state", "mission")
		harness:wait(2.5)
		assert_equal(harness:playing(), "loading/l1.mp3")

		harness:wait(0.6)
		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	-- Joining a mission in progress goes from its loading screen through the briefing straight into the mission.
	it("plays the briefing folder when joining a mission in progress, then explore", function()
		local harness = in_hub_with(FILES)
		harness:leave_hub()
		harness:wait(2)
		harness:state("music_game_state", "mission_briefing")
		harness:wait(3.1)
		assert_equal(harness:playing():find("^mission_briefing/") ~= nil, true)

		harness:state("music_zone", "zone_3")
		harness:mission("lm_cooling")
		harness:state("music_game_state", "mission")
		harness:wait(3.1)

		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("leaves loading screens to the game's music while the loading folder is empty", function()
		local harness = in_hub_with({ hub = FILES.hub })

		harness:leave_hub()
		harness:wait(3.1)

		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_game_state"), "loading")
		assert_equal(harness:logged("[playback] loading: no file available, playing the game's music"), true)
	end)

	it("plays the loading folder, not the mission briefing one, on the way back to the hub", function()
		local harness = in_hub_with(FILES)
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		harness:end_with_victory("zone_3")
		harness:wait(3.1)

		assert_equal(harness:playing(), "loading/l1.mp3")
	end)
end)

-- The song waits for a change to settle, and the game's own music for the new situation must not play until then.
describe("MusicReplacer.lua the game's music while a change waits", function()
	local INTRO_STINGER = "wwise/events/cinematics/play_mission_intro_stinger_generic"
	local CUTSCENE_MUSIC = "wwise/events/cinematics/play_cs03_music_116bpm"
	local SONG = { { name = "s.mp3", duration = 300 } }

	-- Every situation plays the game's music but those in `files`, which play their songs, and those that `settings` names.
	local function new_harness(files, settings)
		local merged = {}
		for _, context in ipairs({ "hub", "loading", "mission_briefing", "mission_intro", "explore", "combat", "horde", "boss", "event", "victory" }) do
			merged["source_" .. context] = files[context] and "custom" or "game"
		end
		for setting_id, value in pairs(settings or {}) do
			merged[setting_id] = value
		end
		return MainHarness.new({ files = files, settings = merged })
	end

	local function in_hub_with(files, settings)
		local harness = new_harness(files, settings)
		harness:cold_start_to_hub()
		harness:settle()
		return harness
	end

	local function in_mission_with(files, settings)
		local harness = in_hub_with(files, settings)
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		return harness
	end

	local function in_briefing_with(files, settings)
		local harness = in_hub_with(files, settings)
		harness:leave_hub()
		harness:enter_mission_until_intro("lm_cooling", "zone_3")
		return harness
	end

	local function trigger(event_name)
		return (CLASS.WwiseWorld.trigger_resource_event({}, event_name))
	end

	it("silences the loading screen and the briefing at once when joining a mission from a hub set to Vanilla", function()
		local harness = in_hub_with({ loading = SONG, mission_briefing = SONG })

		harness:leave_hub()
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
		harness:wait(2)
		harness:state("music_game_state", "mission_briefing")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
		assert_equal(harness:playing(), nil)

		harness:wait(1.1)
		assert_equal(harness:playing(), "mission_briefing/s.mp3")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
	end)

	it("silences the hub at once after a loading screen set to Vanilla", function()
		local harness = new_harness({ hub = SONG })

		harness:cold_start_to_hub()

		assert_equal(harness.engine:wwise_state("music_zone"), "None")
		assert_equal(harness:playing(), nil)
		harness:settle()
		assert_equal(harness:playing(), "hub/s.mp3")
	end)

	it("silences a situation set to Silence at once too", function()
		local harness = in_mission_with({}, { source_victory = "silence" })

		harness:state("music_game_state", "victory")

		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
	end)

	it("silences an event, a horde, and a boss at once after a situation set to Vanilla", function()
		local harness = in_mission_with({ event = SONG })
		harness:state("music_objective", "kill_event")
		assert_equal(harness.engine:wwise_state("music_objective"), "None")

		harness = in_mission_with({ horde = SONG }, { horde_follows = "game" })
		harness:state("music_combat", "horde_high")
		assert_equal(harness.engine:wwise_state("music_combat"), "None")

		harness = in_mission_with({ boss = SONG }, { source_boss_near = "game" })
		harness:state("music_combat", "boss")
		harness:boss_start(harness:new_boss("chaos_spawn"))
		assert_equal(harness.engine:wwise_state("music_combat"), "None")
	end)

	it("leaves the game's music on in a situation whose songs would not play", function()
		local harness = in_mission_with({ event = SONG })
		harness:state("music_objective", "kill_event")
		harness:settle()
		harness:finish_song(0, true)
		harness:state("music_objective", "None")
		-- Event holds for 8 seconds once its music stops.
		harness:wait(9)

		harness:state("music_objective", "kill_event")

		assert_equal(harness.engine:wwise_state("music_objective"), "kill_event")
	end)

	it("silences combat, a Mortis Trials wave, and an Expedition fight at once the same way", function()
		local harness = in_mission_with({ combat = SONG })
		harness:state("music_combat", "normal")
		harness:fight(true)
		assert_equal(harness.engine:wwise_state("music_combat"), "None")
		assert_equal(harness:playing(), nil)

		harness = in_hub_with({ mortis_trials_wave = SONG }, { source_mortis_trials_break = "game" })
		harness:leave_hub()
		harness:enter_mission("psykhanium", "horde_mode")
		harness:settle()
		harness:state("music_objective", "wave_1")
		assert_equal(harness.engine:wwise_state("music_objective"), "None")
		assert_equal(harness:playing(), nil)

		harness = in_hub_with({ expedition_combat = SONG })
		harness:leave_hub()
		harness:enter_mission("exp_wastes", "expeditions")
		harness:settle()
		harness:state("music_combat", "low_combat")
		assert_equal(harness.engine:wwise_state("music_combat"), "None")
		assert_equal(harness:playing(), nil)
	end)

	it("leaves the game's music playing for a situation that will play it", function()
		local victory_files = {
			["an empty folder"] = nil,
			["only a Vanilla marker"] = { { name = "vanilla" } },
			-- The pick is only drawn once the change has settled, and can be the marker.
			["songs and a Vanilla marker"] = { { name = "s.mp3", duration = 300 }, { name = "vanilla" } },
		}
		for _, label in ipairs({ "an empty folder", "only a Vanilla marker", "songs and a Vanilla marker" }) do
			local harness = in_mission_with({ victory = victory_files[label] }, { source_victory = "custom" })

			harness:state("music_game_state", "victory")

			assert_equal(harness.engine:wwise_state("music_game_state"), "victory", label)
		end
	end)

	it("hands the game's music back at once when the situation goes back before the song starts", function()
		local harness = in_mission_with({ event = SONG }, { event_hold_seconds = 0, source_last_stand = "game" })
		harness:state("music_combat", "normal")
		harness:state("music_objective", "kill_event")
		harness:wait(0.3)

		harness:state("music_objective", "None")

		-- An event that waits silences only music_objective.
		assert_equal(harness.engine:wwise_state("music_combat"), "normal")
		assert_equal(harness:logged("[suppress] forcing music_combat"), false)

		harness = in_mission_with({ horde = SONG }, { horde_follows = "game", horde_hold_seconds = 0 })
		harness:state("music_combat", "horde_high")
		harness:wait(0.3)
		harness:state("music_combat", "normal")
		assert_equal(harness.engine:wwise_state("music_combat"), "normal")
	end)

	it("follows each change within one wait, and lets the game's music play for a situation set to it in between", function()
		local harness = in_hub_with({ loading = SONG, mission_preparation = SONG })

		harness:leave_hub()
		harness:wait(0.3)
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
		harness:state("music_game_state", "mission_briefing")
		assert_equal(harness.engine:wwise_state("music_game_state"), "mission_briefing")
		harness:wait(0.3)
		harness:state("music_game_state", "loadout")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
	end)

	it("leaves the game's music playing under Menu until Menu's song starts", function()
		local harness = in_hub_with({ menu = SONG })

		harness:state("options", "ingame_menu")
		harness:wait(0.3)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")

		harness:settle()
		assert_equal(harness:playing(), "menu/s.mp3")
		assert_equal(harness.engine:wwise_state("music_zone"), "None")
	end)

	it("hands the game's music back once the situation is set to Vanilla during its wait", function()
		local harness = in_mission_with({ victory = SONG })
		harness:state("music_game_state", "victory")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")

		harness:set_setting("source_victory", "game")
		harness:tick(0.1)

		assert_equal(harness.engine:wwise_state("music_game_state"), "victory")
	end)

	it("hands the game's music back while there is no audio output, and silences it again once there is, within one wait", function()
		local harness = in_mission_with({ victory = SONG })
		harness:state("music_game_state", "victory")

		harness.client.available = false
		harness:tick(0.1)
		assert_equal(harness.engine:wwise_state("music_game_state"), "victory")

		harness.client.available = true
		harness:tick(0.1)
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
		assert_equal(harness:playing(), nil)
	end)

	it("hands the game's music back when the mod is turned off or reloaded during the wait", function()
		for _, stop in ipairs({ "on_disabled", "on_unload" }) do
			local harness = in_mission_with({ victory = SONG })
			harness:state("music_game_state", "victory")
			assert_equal(harness.engine:wwise_state("music_game_state"), "None", stop)

			harness.mod[stop](false)

			assert_equal(harness.engine:wwise_state("music_game_state"), "victory", stop)
		end
	end)

	it("hands the game's music back when the songs turn out to be gone", function()
		local harness = in_mission_with({ victory = SONG })
		harness.library.gone.victory = true

		harness:state("music_game_state", "victory")
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
		harness:settle()

		assert_equal(harness.engine:wwise_state("music_game_state"), "victory")
	end)

	it("stops the intro's stinger as it starts, before or after the intro's state", function()
		local harness = in_briefing_with({ mission_briefing = SONG, mission_intro = SONG })
		harness:state("music_game_state", "mission_intro")
		local stinger_id = trigger(INTRO_STINGER)
		assert_deep_equal(harness.engine.stopped_events, { stinger_id })

		harness = in_briefing_with({ mission_briefing = SONG, mission_intro = SONG })
		stinger_id = trigger(INTRO_STINGER)
		assert_deep_equal(harness.engine.stopped_events, {})
		harness:state("music_game_state", "mission_intro")
		assert_deep_equal(harness.engine.stopped_events, { stinger_id })
	end)

	it("stops an intro stinger that starts after the intro's song", function()
		local harness = in_briefing_with({ mission_briefing = SONG, mission_intro = SONG })
		harness:state("music_game_state", "mission_intro")
		harness:settle()
		assert_equal(harness:playing(), "mission_intro/s.mp3")

		local stinger_id = trigger(INTRO_STINGER)

		assert_deep_equal(harness.engine.stopped_events, { stinger_id })
	end)

	it("keeps the intro's stinger for an intro with the game's music", function()
		local harness = in_briefing_with({ mission_briefing = SONG })
		harness:state("music_game_state", "mission_intro")
		trigger(INTRO_STINGER)
		harness:settle()

		assert_deep_equal(harness.engine.stopped_events, {})
	end)

	it("stops a cutscene's music as it starts, before or after the cutscene's state, with Cutscene set to Custom", function()
		local harness = in_hub_with({ cutscene = SONG }, { source_cutscene = "custom" })
		harness:state("music_game_state", "cinematic_pot")
		local music_id = trigger(CUTSCENE_MUSIC)
		assert_equal(harness.engine:wwise_state("music_game_state"), "None")
		assert_deep_equal(harness.engine.stopped_events, { music_id })

		harness = in_hub_with({ cutscene = SONG }, { source_cutscene = "custom" })
		music_id = trigger(CUTSCENE_MUSIC)
		harness:state("music_game_state", "cinematic_pot")
		assert_deep_equal(harness.engine.stopped_events, { music_id })
	end)
end)

describe("MusicReplacer.lua fade length", function()
	it("gives the audio client the Fade Length at start and whenever it changes", function()
		local harness = MainHarness.new({ files = { hub = { { name = "a.mp3", duration = 200 } } } })
		assert_equal(harness.client.fade_seconds, 2)

		harness:set_setting("fade_seconds", 4.5)

		assert_equal(harness.client.fade_seconds, 4.5)
	end)
end)

describe("MusicReplacer.lua on-screen messages", function()
	it("are on by default, in their default look", function()
		local harness = in_hub()

		assert_equal(harness.on_screen_message.enabled, true)
		assert_deep_equal(harness.on_screen_message.look, {})
		assert_deep_equal(harness.on_screen_message.timing, { 4, 1 })
	end)

	it("follow their settings while Look is Custom", function()
		local harness = in_hub()

		harness:set_setting("message_look", "custom")
		harness:set_setting("message_scale", 150)
		harness:set_setting("message_color", { 255, 10, 20, 30 })
		harness:set_setting("notice_color", { 255, 40, 50, 60 })
		harness:set_setting("error_color", { 255, 70, 80, 90 })
		harness:set_setting("message_corner", "top_right")
		harness:set_setting("message_backdrop_opacity", 25)
		harness:set_setting("message_offset_x", 300)
		harness:set_setting("message_offset_y", 40)
		harness:set_setting("message_seconds", 5.5)
		harness:set_setting("message_fade_out_seconds", 0)

		assert_deep_equal(harness.on_screen_message.look,
			{ scale = 1.5, color = { 255, 10, 20, 30 }, notice_color = { 255, 40, 50, 60 }, error_color = { 255, 70, 80, 90 },
				corner = "top_right", offset_x = 300, offset_y = 40, backdrop_opacity = 0.25 })
		assert_deep_equal(harness.on_screen_message.timing, { 5.5, 0 })
	end)

	it("draw the default look while Look is Default, and the custom one again once Custom is chosen", function()
		local harness = in_hub()
		harness:set_setting("message_look", "custom")
		harness:set_setting("message_scale", 150)
		harness:set_setting("message_corner", "top_right")

		harness:set_setting("message_look", "default")

		assert_deep_equal(harness.on_screen_message.look, {})

		harness:set_setting("message_look", "custom")

		assert_equal(harness.on_screen_message.look.scale, 1.5)
		assert_equal(harness.on_screen_message.look.corner, "top_right")
	end)

	it("stay on while any of the four kinds is on, and turn off once all are off", function()
		local harness = in_hub()

		harness:set_setting("key_press_messages", false)
		harness:set_setting("song_change_messages", false)
		harness:set_setting("notice_messages", false)
		assert_equal(harness.on_screen_message.enabled, true)

		harness:set_setting("error_messages", false)
		assert_equal(harness.on_screen_message.enabled, false)

		harness:set_setting("notice_messages", true)
		assert_equal(harness.on_screen_message.enabled, true)
	end)

	it("show an error when Windows audio playback cannot start, with its reason only in the log", function()
		local harness = MainHarness.new({ files = TWO_HUB_SONGS, audio_error = "no audio device" })

		assert_equal(harness:last_on_screen_message(), "<error_audio_unavailable>")
		assert_equal(harness.on_screen_message.kinds[#harness.on_screen_message.kinds], "error")
		assert_equal(harness:logged("[player] unavailable: no audio device"), true)
	end)

	it("show an error when diagnostic.log could not be opened", function()
		local harness = MainHarness.new({ files = TWO_HUB_SONGS, log_open_error = "disk full" })

		assert_equal(harness:last_on_screen_message(), "<error_log_unavailable>")
		assert_equal(harness.on_screen_message.kinds[#harness.on_screen_message.kinds], "error")
	end)

	it("show one error per launch when the mod keeps failing to follow the game, and log each failure", function()
		local harness = in_hub()
		-- The listener for a change of situation starts by logging it, so a log that refuses that line makes the listener fail.
		setmetatable(harness.lines, {
			__newindex = function(lines, index, line)
				if line:find("^%[context%] .+ %-> ") then
					error("no such situation")
				end
				rawset(lines, index, line)
			end,
		})

		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		local shown = 0
		for _, text in ipairs(harness.on_screen_message.shown) do
			shown = shown + (text == "<error_game_change>" and 1 or 0)
		end
		local logged = 0
		for _, line in ipairs(harness.lines) do
			logged = logged + (line:find("could not switch the music for a change in the game", 1, true) and 1 or 0)
		end
		assert_equal(shown, 1)
		assert_equal(logged > 1, true)
	end)

	it("show no error at startup when playback and the log both work", function()
		local harness = in_hub()

		for _, kind in ipairs(harness.on_screen_message.kinds) do
			assert_equal(kind ~= "error", true)
		end
	end)

	it("show a notice of how many songs were found once a listing is checked, in as many folders", function()
		local harness = in_hub()

		harness.library.checked_listener({ songs = 128, folders = 9, other_formats = 0, unopenable = 0 })

		assert_equal(harness:last_on_screen_message(), "<notice_found_songs: 128, 9>")
		assert_equal(harness.on_screen_message.kinds[#harness.on_screen_message.kinds], "notice")
	end)

	it("name one song, or songs in one folder, with texts of their own", function()
		local harness = in_hub()

		harness.library.checked_listener({ songs = 1, folders = 1, other_formats = 0, unopenable = 0 })
		assert_equal(harness:last_on_screen_message(), "<notice_found_song>")

		harness.library.checked_listener({ songs = 5, folders = 1, other_formats = 0, unopenable = 0 })
		assert_equal(harness:last_on_screen_message(), "<notice_found_songs_in_folder: 5>")
	end)

	it("show where songs go when no folder has any", function()
		local harness = in_hub()

		harness.library.checked_listener({ songs = 0, folders = 0, other_formats = 0, unopenable = 0 })

		assert_equal(harness:last_on_screen_message(), "<notice_no_songs>")
		assert_equal(harness.on_screen_message.kinds[#harness.on_screen_message.kinds], "notice")
	end)

	it("follow the songs found with how many files were skipped and why", function()
		local harness = in_hub()
		local function skipped(other_formats, unopenable)
			harness.library.checked_listener({ songs = 4, folders = 2, other_formats = other_formats, unopenable = unopenable })
			return harness:last_on_screen_message()
		end

		assert_equal(skipped(1, 0), "<notice_skipped_format_file>")
		assert_equal(skipped(3, 0), "<notice_skipped_format_files: 3>")
		assert_equal(skipped(0, 1), "<notice_skipped_unopenable_file>")
		assert_equal(skipped(0, 2), "<notice_skipped_unopenable_files: 2>")
		assert_equal(skipped(2, 1), "<notice_skipped_files: 3, 2, 1>")
		assert_equal(harness.on_screen_message.kinds[#harness.on_screen_message.kinds], "notice")
	end)

	it("show nothing for a listing after a restore, whose own message says how many songs came back", function()
		local harness = in_hub()
		local shown = #harness.on_screen_message.shown

		harness.library.checked_listener({ songs = 4, folders = 2, other_formats = 1, unopenable = 0, after_restore = true })

		assert_equal(#harness.on_screen_message.shown, shown)
	end)

	it("show no skipped-files notice when nothing was skipped", function()
		local harness = in_hub()

		harness.library.checked_listener({ songs = 4, folders = 2, other_formats = 0, unopenable = 0 })

		assert_equal(harness:last_on_screen_message(), "<notice_found_songs: 4, 2>")
	end)

	it("show a notice of how many songs Even Out Loudness measured once it is done", function()
		local harness = in_hub()

		harness.loudness.measured_listener(12)
		assert_equal(harness:last_on_screen_message(), "<notice_measured_songs: 12>")
		assert_equal(harness.on_screen_message.kinds[#harness.on_screen_message.kinds], "notice")

		harness.loudness.measured_listener(1)
		assert_equal(harness:last_on_screen_message(), "<notice_measured_song>")
	end)

	it("show notices and errors by default, each following its own setting", function()
		local harness = in_hub()
		assert_deep_equal(harness.on_screen_message.shown_kinds, { notice = true, error = true })

		harness:set_setting("notice_messages", false)
		assert_deep_equal(harness.on_screen_message.shown_kinds, { notice = false, error = true })

		harness:set_setting("error_messages", false)
		assert_deep_equal(harness.on_screen_message.shown_kinds, { notice = false, error = false })
	end)

	it("marks where the song name sits in a message that names one, and nothing in one that names none", function()
		local harness = in_hub()
		local messages = harness.on_screen_message

		harness.mod.next_song()
		harness:tick(0.1)
		local text, name = messages.shown[#messages.shown], messages.names[#messages.names]
		assert_equal(text, "<control_next_song: b.mp3>")
		assert_equal(text:sub(name[1], name[2]), "b.mp3")

		harness.mod.toggle_shuffle()
		harness:tick(0.1)
		assert_equal(messages.names[#messages.names], false)
	end)

	it("marks the song name last among a message's values, after the folder it names", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 }, { name = "c.mp3", duration = 160 } } })
		local messages = harness.on_screen_message

		harness.mod.remove_song()
		harness:tick(0.1)

		local text, name = messages.shown[#messages.shown], messages.names[#messages.names]
		assert_equal(text, "<control_remove_confirm: <source_hub>, a.mp3>")
		assert_equal(text:sub(name[1], name[2]), "a.mp3")
	end)

	it("show no message for a key press while key presses and song changes are off, and the key still works", function()
		local harness = in_hub()
		harness:set_setting("key_press_messages", false)
		harness:set_setting("song_change_messages", false)
		local shown = #harness.on_screen_message.shown

		harness.mod.next_song()
		harness:tick(0.1)

		assert_equal(harness:playing(), "hub/b.mp3")
		assert_equal(#harness.on_screen_message.shown, shown)
	end)

	it("name the song a key starts as playing now while only For Song Changes is on", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 }, { name = "c.mp3", duration = 160 } } },
			{ settings = { key_press_messages = false } })

		harness.mod.next_song()
		harness:tick(0.1)
		assert_equal(harness:last_on_screen_message(), "<song_now_playing: b.mp3>")

		harness.mod.previous_song()
		harness:tick(0.1)
		assert_equal(harness:last_on_screen_message(), "<song_now_playing: a.mp3>")

		harness.mod.remove_song()
		harness.mod.remove_song()
		harness:tick(0.1)
		assert_equal(harness:last_on_screen_message(), "<song_now_playing: " .. harness:playing():match("[^/]+$") .. ">")
	end)

	it("name no song as playing now for a key that keeps the same song, while only For Song Changes is on", function()
		local harness = in_hub(nil, { settings = { key_press_messages = false } })
		local shown = #harness.on_screen_message.shown

		for _, control in ipairs({ "restart_song", "pause_song", "pause_song" }) do
			harness.mod[control]()
			harness:tick(0.1)
		end

		assert_equal(#harness.on_screen_message.shown, shown)
	end)

	it("show only a key's own message while both kinds are on", function()
		local harness = in_hub()
		local shown = #harness.on_screen_message.shown

		harness.mod.next_song()
		harness:tick(0.1)

		assert_deep_equal({ unpack(harness.on_screen_message.shown, shown + 1) }, { "<control_next_song: b.mp3>" })
	end)

	it("name the song a situation starts", function()
		local harness = in_hub()

		assert_equal(harness:last_on_screen_message(), "<song_now_playing: a.mp3>")
	end)

	it("name the next song when one ends", function()
		local harness = in_hub()

		harness:finish_song(200)

		assert_equal(harness:last_on_screen_message(), "<song_now_playing: b.mp3>")
	end)

	it("name a song resumed where it stopped as playing now too", function()
		local harness = in_mission()
		local explore_song = harness:playing()
		harness.client.position = 42
		harness:fight(true)
		harness:settle()

		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:last_play().opts.start_position, 42)
		assert_equal(harness:last_on_screen_message(), "<song_now_playing: " .. explore_song:match("[^/]+$") .. ">")
	end)

	it("show nothing when a situation starts a song while For Song Changes is off", function()
		local harness = in_hub(nil, { settings = { song_change_messages = false } })

		harness:finish_song(200)

		assert_equal(harness:playing(), "hub/b.mp3")
		assert_equal(harness:last_on_screen_message(), nil)
	end)

	it("show markup in a song's name as plain text", function()
		local harness = in_hub({ hub = { { name = "{#color(255,0,0)}a.mp3", duration = 200 } } })

		assert_equal(harness:last_on_screen_message(), "<song_now_playing: { #color(255,0,0)}a.mp3>")
	end)
end)

describe("MusicReplacer.lua debug overlay", function()
	it("follows its settings", function()
		local harness = in_hub()
		assert_equal(harness.overlay.enabled, false)

		harness:set_setting("debug_overlay_scale", 150)
		harness:set_setting("debug_overlay_opacity", 40)
		harness:set_setting("debug_overlay", true)

		assert_equal(harness.overlay.enabled, true)
		assert_equal(harness.overlay.scale, 1.5)
		assert_equal(harness.overlay.opacity, 0.4)
	end)

	it("shows the situation and the song by default, follows each Show setting, and keeps them while its key hides and shows it", function()
		local harness = in_hub()
		assert_deep_equal(harness.overlay.sections, { situation = true, song = true, mission = false })

		harness:set_setting("debug_overlay_song", false)
		harness:set_setting("debug_overlay_mission", true)
		harness.mod.toggle_debug_overlay()
		harness.mod.toggle_debug_overlay()
		harness.mod.toggle_debug_overlay()

		assert_equal(harness.overlay.enabled, true)
		assert_deep_equal(harness.overlay.sections, { situation = true, song = false, mission = true })
	end)

	it("reports the fades under way, naming the song fading out by its file name", function()
		local harness = in_hub()
		harness.client.fading_in = { level = 0.2, seconds_left = 1.5 }
		harness.client.fading_out = { file_path = "combat/b.mp3", level = 0.8, seconds_left = 1.5, more = 1 }

		local snapshot = harness.overlay.options.snapshot()

		assert_deep_equal(snapshot.fade_in, { level = 0.2, seconds_left = 1.5 })
		assert_deep_equal(snapshot.fade_out, { song = "b.mp3", level = 0.8, seconds_left = 1.5, more = 1 })
	end)

	it("reports the context, its choice, and the song playing", function()
		local harness = in_hub()
		harness.client.position = 12

		local snapshot = harness.overlay.options.snapshot()

		assert_equal(snapshot.context, "hub")
		assert_equal(snapshot.situation, "<source_hub>")
		assert_equal(snapshot.status, "Custom")
		assert_equal(snapshot.song, "a.mp3")
		assert_equal(snapshot.position, 12)
		assert_equal(snapshot.duration, 200)
		assert_equal(snapshot.pending, nil)
	end)

	it("reports why the game's music plays, and a change that is still settling", function()
		local harness = in_hub({ hub = {} })

		local snapshot = harness.overlay.options.snapshot()
		assert_equal(snapshot.status, "Vanilla, no songs")
		assert_equal(snapshot.song, nil)

		harness:state("music_game_state", "mission_board")
		harness:state("music_zone", "None")
		harness:tick(0.2)

		snapshot = harness.overlay.options.snapshot()
		assert_equal(snapshot.pending, "none")
		assert_equal(math.abs(snapshot.pending_seconds - 0.4) < 1e-9, true)
	end)

	-- A mission always offers its code as an override name, but a situation that plays no folder looks for none.
	it("reports override names only while the situation plays from a folder", function()
		local harness = in_mission()
		assert_deep_equal(harness.overlay.options.snapshot().overrides, { { name = "lm_cooling", state = "none" } })

		harness:set_setting("source_explore", "game")
		assert_equal(harness.overlay.options.snapshot().overrides, nil)

		harness:set_setting("source_explore", "silence")
		assert_equal(harness.overlay.options.snapshot().overrides, nil)
	end)

	it("reports the measuring progress while songs are left to measure", function()
		local harness = in_hub()
		harness.loudness.progress_done = 12
		harness.loudness.progress_total = 40

		local snapshot = harness.overlay.options.snapshot()

		assert_equal(snapshot.measuring_done, 12)
		assert_equal(snapshot.measuring_total, 40)
	end)

	it("reports whether the playing song's level came from a measurement", function()
		local harness = in_hub()
		harness.client.song_measured = false

		assert_equal(harness.overlay.options.snapshot().song_measured, false)
	end)

	it("reports a paused song's level and whether it was measured, as it resumes at", function()
		local harness = in_hub(nil, { settings = { normalize_loudness = true } })
		harness.loudness.levels["hub/a.mp3"] = 0.5
		harness.mod.pause_song()
		harness:tick(0.1)

		local snapshot = harness.overlay.options.snapshot()
		assert_equal(snapshot.song_level, 0.5)
		assert_equal(snapshot.song_measured, true)

		harness.loudness.levels["hub/a.mp3"] = nil
		assert_equal(harness.overlay.options.snapshot().song_measured, false)
	end)

	it("leaves out the measuring progress while nothing is measured", function()
		local harness = in_hub()

		local snapshot = harness.overlay.options.snapshot()

		assert_equal(snapshot.measuring_done, nil)
		assert_equal(snapshot.measuring_total, nil)
	end)

	it("hides while the mod is turned off, and shows again once it is turned on", function()
		local harness = in_hub()
		harness:set_setting("debug_overlay", true)

		harness.mod.on_disabled(false)
		assert_equal(harness.overlay.enabled, false)

		harness.mod.on_enabled(false)
		assert_equal(harness.overlay.enabled, true)
	end)

	it("stays hidden when the mod is turned on with Debug Overlay off", function()
		local harness = in_hub()

		harness.mod.on_disabled(false)
		harness.mod.on_enabled(false)

		assert_equal(harness.overlay.enabled, false)
	end)

	it("starts hidden while the mod starts turned off, and shows once it is turned on", function()
		local harness = MainHarness.new({ files = TWO_HUB_SONGS, settings = { debug_overlay = true }, turned_off = true })
		assert_equal(harness.overlay.enabled, false)

		harness.mod.on_enabled(false)
		assert_equal(harness.overlay.enabled, true)
	end)
end)

describe("MusicReplacer.lua override folders", function()
	-- Returns a harness that has settled into lm_cooling's explore music, with `files` in the library.
	local function in_cooling(files, settings)
		local harness = MainHarness.new({ files = files, settings = settings })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		return harness
	end

	it("plays the mission's override folder over the context's own", function()
		local harness = in_cooling({
			explore = { { name = "x.mp3", duration = 300 } },
			["explore/lm_cooling"] = { { name = "cooling.mp3", duration = 300 } },
		})

		assert_equal(harness:playing(), "explore/lm_cooling/cooling.mp3")
	end)

	it("measures the override folder's songs before the rest of the context's", function()
		local harness = in_cooling({
			explore = { { name = "x.mp3", duration = 300 } },
			["explore/lm_cooling"] = { { name = "cooling.mp3", duration = 300 } },
		})

		assert_deep_equal(harness.loudness.updates[#harness.loudness.updates],
			{ file_path = "explore/lm_cooling/cooling.mp3", folder = "explore/lm_cooling", context = "explore" })
	end)

	it("plays a combined override folder over each of its single conditions while all of them hold", function()
		local files = {
			explore = { { name = "x.mp3", duration = 300 } },
			["explore/lm_cooling"] = { { name = "cooling.mp3", duration = 300 } },
			["explore/darkness_01"] = { { name = "dark.mp3", duration = 300 } },
			["explore/lm_cooling+darkness_01"] = { { name = "dark_cooling.mp3", duration = 300 } },
		}
		assert_equal(in_cooling(files):playing(), "explore/lm_cooling/cooling.mp3")

		local harness = MainHarness.new({ files = files })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("lm_cooling", {}, nil, "darkness_01")
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		assert_equal(harness:playing(), "explore/lm_cooling+darkness_01/dark_cooling.mp3")
	end)

	it("plays the context's own folder while no override folder has songs", function()
		local harness = in_cooling({
			explore = { { name = "x.mp3", duration = 300 } },
			["explore/fm_cargo"] = { { name = "cargo.mp3", duration = 300 } },
		})

		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("plays Boss's songs for Boss Near while its own folders have none", function()
		local harness = in_cooling({
			boss = { { name = "b.mp3", duration = 300 } },
			["boss/chaos_spawn"] = { { name = "spawn.mp3", duration = 300 } },
		})

		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()

		assert_equal(harness:playing(), "boss/chaos_spawn/spawn.mp3")
	end)

	it("makes the boss's folder inside Boss's with Make Override Folder while Boss Near plays its songs", function()
		local harness = in_cooling({ boss = { { name = "b.mp3", duration = 300 } } })
		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()

		harness.mod.make_override_folder()
		assert_deep_equal(harness.library.files["boss/chaos_spawn"], {})

		harness:wait(harness.on_screen_message.seconds_shown() + 1)
		harness.mod.make_override_folder()
		assert_deep_equal(harness.library.files["boss/chaos_spawn"], {})
		assert_equal(harness.library.files["boss/lm_cooling"], nil)
	end)

	it("plays Boss's songs for Boss Near once its own would not play", function()
		local harness = in_cooling({
			boss = { { name = "b.mp3", duration = 300 } },
			boss_near = { { name = "near.mp3", duration = 300 }, { name = "near2.mp3", duration = 300 } },
		})
		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()

		for _ = 1, 2 do
			harness:finish_song(0, true)
		end

		assert_equal(harness:playing(), "boss/b.mp3")
		harness:wait(1)
		assert_equal(harness:playing(), "boss/b.mp3")
	end)

	it("plays the game's music for Boss Near once its own songs would not play and Boss has none", function()
		local harness = in_cooling({ boss_near = { { name = "near.mp3", duration = 300 }, { name = "near2.mp3", duration = 300 } } })
		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()

		for _ = 1, 2 do
			harness:finish_song(0, true)
		end

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Vanilla, its songs would not play")
	end)

	it("plays Boss Near's own songs once its folder has some", function()
		local harness = in_cooling({
			boss = { { name = "b.mp3", duration = 300 } },
			boss_near = { { name = "near.mp3", duration = 300 } },
		})

		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()

		assert_equal(harness:playing(), "boss_near/near.mp3")
	end)

	it("keeps the song from Boss's folder playing when Boss takes over from Boss Near", function()
		local harness = in_cooling({
			boss = { { name = "b.mp3", duration = 300 }, { name = "c.mp3", duration = 300 } },
		})
		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()
		assert_equal(harness:playing(), "boss/b.mp3")

		harness:boss_start(harness:new_boss("chaos_spawn"))
		harness:settle()

		assert_equal(#harness.client.plays, 1)
		assert_equal(harness:playing(), "boss/b.mp3")
		assert_equal(harness:logged("[playback] boss: continuing boss/b.mp3 from the boss folder"), true)

		-- The kept song ends as Boss's song, so Boss plays the next one.
		harness:finish_song(300)
		assert_equal(harness:last_play().file_path, "boss/c.mp3")
	end)

	it("names Boss's folder in a key's message while Boss Near plays its songs", function()
		local harness = in_cooling({ boss = { { name = "b.mp3", duration = 300 } } })
		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()

		harness.mod.next_song()

		assert_equal(harness:last_on_screen_message(), "<control_only_song: <source_boss>, b.mp3>")
	end)

	it("follows Boss's Vanilla or Silence for Boss Near while its own folders have none", function()
		for _, choice in ipairs({ "game", "silence" }) do
			local harness = in_cooling({ boss = { { name = "b.mp3", duration = 300 } } }, { source_boss = choice })

			harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
			harness:settle()

			assert_equal(harness.overlay.options.snapshot().context, "boss_near", choice)
			assert_equal(harness:playing(), nil, choice)
			assert_equal(harness.overlay.options.snapshot().status, choice == "game" and "Vanilla" or "Silence", choice)
		end
	end)

	it("passes over Boss Near while Boss is skipped and its own folders have none", function()
		local harness = in_cooling({
			explore = { { name = "x.mp3", duration = 300 } },
			boss = { { name = "b.mp3", duration = 300 } },
		}, { source_boss = "skip" })

		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()

		assert_equal(harness.overlay.options.snapshot().context, "explore")
		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("plays Boss Near's own songs whatever Boss is set to", function()
		local harness = in_cooling({
			boss_near = { { name = "near.mp3", duration = 300 } },
		}, { source_boss = "skip" })

		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()

		assert_equal(harness:playing(), "boss_near/near.mp3")
	end)

	it("follows a change of Boss's choice at once while Boss Near borrows its folders", function()
		local harness = in_cooling({
			explore = { { name = "x.mp3", duration = 300 } },
			boss = { { name = "b.mp3", duration = 300 } },
		})
		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()
		assert_equal(harness:playing(), "boss/b.mp3")

		harness:set_setting("source_boss", "silence")
		assert_equal(harness:playing(), nil)

		harness:set_setting("source_boss", "skip")
		harness:settle()
		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("stops following Boss's Skip once Boss Near's folder gets songs", function()
		local harness = in_cooling({ explore = { { name = "x.mp3", duration = 300 } } }, { source_boss = "skip" })
		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()
		assert_equal(harness.overlay.options.snapshot().context, "explore")

		harness.library.files.boss_near = { { name = "near.mp3", duration = 300 } }
		for _, listener in ipairs(harness.library.listed_listeners) do
			listener({})
		end
		harness:settle()

		assert_equal(harness:playing(), "boss_near/near.mp3")
	end)

	it("logs a daemonhost that comes near with its setting off as one that does not count as a boss", function()
		local harness = in_cooling({ explore = { { name = "x.mp3", duration = 300 } } })

		harness:bosses({ { unit = "daemonhost", breed = "chaos_daemonhost", distance = 10 } })
		harness:settle()

		assert_equal(harness:logged("[boss] chaos_daemonhost near, 10 m away, which does not count as a boss by its setting"), true)
		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("starts a new song when Boss takes over from Boss Near's own songs", function()
		local harness = in_cooling({
			boss = { { name = "b.mp3", duration = 300 } },
			boss_near = { { name = "near.mp3", duration = 300 } },
		})
		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 60 } })
		harness:settle()

		harness:boss_start(harness:new_boss("chaos_spawn"))
		harness:settle()

		assert_equal(harness:playing(), "boss/b.mp3")
		assert_equal(#harness.client.plays, 2)
	end)

	it("falls back to the context's own folder once an override folder's songs would not play", function()
		local harness = in_cooling({
			boss = { { name = "b.mp3", duration = 300 } },
			["boss/chaos_spawn"] = { { name = "spawn.mp3", duration = 300 }, { name = "spawn2.mp3", duration = 300 } },
		})
		harness:state("music_combat", "boss")
		harness:settle()
		harness:boss_start(harness:new_boss("chaos_spawn"))
		harness:wait(0.6)
		assert_equal(harness:playing(), "boss/chaos_spawn/spawn.mp3")

		for _ = 1, 2 do
			harness:finish_song(0, true)
		end

		assert_equal(harness:playing(), "boss/b.mp3")
		assert_equal(harness:logged("none of the songs in the boss/chaos_spawn folder would play, trying the next folder"), true)

		harness:wait(1)
		assert_equal(harness:playing(), "boss/b.mp3")
	end)

	it("plays the context's own folder when an override folder's files are gone from disk, without switching back", function()
		local harness = MainHarness.new({ files = {
			explore = { { name = "x.mp3", duration = 300 } },
			["explore/lm_cooling"] = { { name = "cooling.mp3", duration = 300 } },
		} })
		harness.library.gone["explore/lm_cooling"] = true
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		local plays = #harness.client.plays

		harness:wait(2)

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(#harness.client.plays, plays)
		assert_equal(harness:logged("[playback] explore: the explore/lm_cooling folder has no songs left, trying the next folder"), true)
	end)

	it("plays an event kind's folder even while the event's own folder is empty", function()
		local harness = in_cooling({
			["event/escape_event"] = { { name = "escape.mp3", duration = 300 } },
		})

		harness:state("music_objective", "kill_event")
		harness:settle()
		assert_equal(harness:playing(), nil)

		harness:state("music_objective", "escape_event")
		harness:wait(0.6)
		assert_equal(harness:playing(), "event/escape_event/escape.mp3")
	end)

	it("looks for no override while a context is set to the game's music", function()
		local harness = in_cooling({
			["boss/chaos_spawn"] = { { name = "spawn.mp3", duration = 300 } },
		}, { source_boss = "game" })
		harness:state("music_combat", "boss")
		harness:boss_start(harness:new_boss("chaos_spawn"))
		harness:wait(1.2)

		assert_equal(harness:playing(), nil)
	end)
end)

describe("MusicReplacer.lua a boss's log lines", function()
	it("says that a boss appeared before it says that the boss is near", function()
		local harness = MainHarness.new({ settings = { diagnostic_mode = true } })
		harness:bosses({ { unit = "ogryn", breed = "chaos_plague_ogryn", distance = 12, target = "nobody" } })

		local boss_lines = {}
		for _, line in ipairs(harness.lines) do
			if line:find("[boss]", 1, true) == 1 then
				boss_lines[#boss_lines + 1] = line
			end
		end

		assert_deep_equal(boss_lines, {
			"[boss] #1 chaos_plague_ogryn appeared: monster, 12 m away, targets nobody",
			"[boss] chaos_plague_ogryn near, 12 m away",
		})
	end)
end)

describe("MusicReplacer.lua the Vanilla marker", function()
	-- The harness's playlist draws the first entry left, so the marker named first is the first pick.
	local MARKER_FIRST = { hub = { { name = "vanilla" }, { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 } } }

	local function press(harness, control)
		harness.mod[control]()
		harness:tick(0.1)
	end

	it("plays the game's music when the marker is the pick, and says so", function()
		local harness = in_hub(MARKER_FIRST)

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Vanilla, marker")
		assert_equal(harness:last_on_screen_message(), "<song_now_playing: <vanilla_pick_name>>")
		assert_equal(harness:logged("[playback] hub: hub/vanilla is the pick, playing the game's music"), true)
	end)

	it("keeps the marker's pick through a rescan, since it lasts until the situation changes", function()
		local harness = in_hub(MARKER_FIRST)

		harness.library.rescan_requested = true
		harness:tick(0.1)

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Vanilla, marker")
	end)

	it("keeps the game's music in an override folder that holds only the marker, and names nothing", function()
		local harness = MainHarness.new({ files = {
			explore = { { name = "x.mp3", duration = 300 } },
			["explore/lm_cooling"] = { { name = "vanilla" } },
		} })
		harness:cold_start_to_hub()
		local shown = #harness.on_screen_message.shown
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Vanilla, marker")
		assert_equal(harness.overlay.options.snapshot().folder, "explore/lm_cooling")
		for index = shown + 1, #harness.on_screen_message.shown do
			assert_equal(harness.on_screen_message.shown[index]:find("vanilla_pick_name", 1, true), nil)
		end
	end)

	it("moves on to a song with Next Song", function()
		local harness = in_hub(MARKER_FIRST)

		press(harness, "next_song")

		assert_equal(harness:playing(), "hub/a.mp3")
		assert_equal(harness.overlay.options.snapshot().status, "Custom")
		assert_equal(harness:last_on_screen_message(), "<control_next_song: a.mp3>")
	end)

	it("goes back to the marker's pick with Previous Song, and from it to the song before", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 200 }, { name = "vanilla" }, { name = "b.mp3", duration = 180 } } })

		press(harness, "next_song")
		assert_equal(harness:playing(), nil)
		assert_equal(harness:last_on_screen_message(), "<control_next_song: <vanilla_pick_name>>")

		press(harness, "previous_song")
		assert_equal(harness:playing(), "hub/a.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_previous_song: a.mp3>")
	end)

	it("says the game's music plays for Restart Song while the marker's pick plays", function()
		local harness = in_hub(MARKER_FIRST)

		press(harness, "restart_song")

		assert_equal(harness:last_on_screen_message(), "<control_game_music_playing>")
		assert_equal(harness:playing(), nil)
	end)

	it("says the game's music plays for Previous Song when nothing played before the marker's pick", function()
		local harness = in_hub(MARKER_FIRST)

		press(harness, "previous_song")

		assert_equal(harness:last_on_screen_message(), "<control_game_music_playing>")
		assert_equal(harness:playing(), nil)
	end)

	it("says the game's music plays for Next Song with a lone marker, which keeps it there", function()
		local harness = in_hub({ hub = { { name = "vanilla" } } })

		press(harness, "next_song")

		assert_equal(harness:last_on_screen_message(), "<control_game_music_playing>")
		assert_equal(harness:playing(), nil)
	end)

	it("plays the game's music again once Explore comes back after a fight, as a song would continue", function()
		local harness = MainHarness.new({ files = {
			explore = { { name = "vanilla" }, { name = "x.mp3", duration = 300 } },
			combat = { { name = "c.mp3", duration = 200 } },
		} })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		assert_equal(harness:playing(), nil)

		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")

		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Vanilla, marker")
		assert_equal(harness:logged("[resume] explore: remembering explore/vanilla at 0.0s"), true)
	end)

	it("plays the game's music again when the situation switches back to the marker's override folder", function()
		local harness = MainHarness.new({ files = {
			event = { { name = "e.mp3", duration = 300 } },
			["event/fortification_event"] = { { name = "vanilla" }, { name = "f1.mp3", duration = 300 } },
			["event/escape_event"] = { { name = "s1.mp3", duration = 300 } },
		} })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		harness:state("music_objective", "fortification_event")
		harness:settle()
		assert_equal(harness:playing(), nil)

		harness:state("music_objective", "escape_event")
		harness:wait(0.6)
		assert_equal(harness:playing(), "event/escape_event/s1.mp3")

		harness:state("music_objective", "fortification_event")
		harness:wait(0.6)

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().folder, "event/fortification_event")
	end)

	it("takes the marker out of rotation with Remove from Rotation, and plays a song", function()
		local harness = in_hub(MARKER_FIRST)

		press(harness, "remove_song")
		press(harness, "remove_song")

		assert_deep_equal(harness.library.removed_files, { "hub/vanilla" })
		assert_equal(harness:playing(), "hub/a.mp3")
	end)

	it("keeps the marker's pick once the audio output comes back", function()
		local harness = in_hub(MARKER_FIRST)

		harness.client.available = false
		harness:tick(0.1)
		harness.client.available = true
		harness:tick(0.1)

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Vanilla, marker")
	end)
end)

describe("MusicReplacer.lua the Silence marker", function()
	-- The harness's playlist draws the first entry left, so the marker named first is the first pick.
	local MARKER_FIRST = { hub = { { name = "silence" }, { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 } } }

	local function press(harness, control)
		harness.mod[control]()
		harness:tick(0.1)
	end

	it("plays silence when the marker is the pick, silences the game's music, and says so", function()
		local harness = in_hub(MARKER_FIRST)

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Silence, marker")
		assert_equal(harness:last_on_screen_message(), "<song_now_playing: <silence_pick_name>>")
		assert_equal(harness:logged("[playback] hub: hub/silence is the pick, playing silence"), true)
		assert_equal(harness:logged("[suppress] forcing music_zone hub -> None"), true)
	end)

	it("keeps an override folder that holds only the marker silent, and names nothing", function()
		local harness = MainHarness.new({ files = {
			explore = { { name = "x.mp3", duration = 300 } },
			["explore/lm_cooling"] = { { name = "silence" } },
		} })
		harness:cold_start_to_hub()
		local shown = #harness.on_screen_message.shown
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Silence, marker")
		assert_equal(harness.overlay.options.snapshot().folder, "explore/lm_cooling")
		for index = shown + 1, #harness.on_screen_message.shown do
			assert_equal(harness.on_screen_message.shown[index]:find("silence_pick_name", 1, true), nil)
		end
	end)

	it("moves on to a song with Next Song", function()
		local harness = in_hub(MARKER_FIRST)

		press(harness, "next_song")

		assert_equal(harness:playing(), "hub/a.mp3")
		assert_equal(harness.overlay.options.snapshot().status, "Custom")
	end)

	it("says none of your songs plays for Restart Song while the marker's pick plays", function()
		local harness = in_hub(MARKER_FIRST)

		press(harness, "restart_song")

		assert_equal(harness:last_on_screen_message(), "<control_no_song>")
		assert_equal(harness:playing(), nil)
	end)

	it("fades the song out over Fade Length when a Silence marker is the pick, and over Key Fade Length when a key picks it", function()
		local harness = MainHarness.new({ settings = { key_fade_seconds = 1.5 }, files = {
			explore = { { name = "silence" }, { name = "x.mp3", duration = 300 } },
			combat = { { name = "c.mp3", duration = 200 } },
			hub = { { name = "a.mp3", duration = 200 }, { name = "silence" } },
		} })
		harness:cold_start_to_hub()
		harness:settle()
		assert_equal(harness:playing(), "hub/a.mp3")
		press(harness, "next_song")
		assert_equal(harness:playing(), nil)
		assert_equal(harness.client.stop_seconds, 1.5)

		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")

		harness:fight(false)
		harness:wait(8)
		harness:settle()
		assert_equal(harness:playing(), nil)
		assert_equal(harness.client.stop_seconds, 2)
	end)

	it("is silent again once Explore comes back after a fight, as a song would continue", function()
		local harness = MainHarness.new({ files = {
			explore = { { name = "silence" }, { name = "x.mp3", duration = 300 } },
			combat = { { name = "c.mp3", duration = 200 } },
		} })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		assert_equal(harness:playing(), nil)

		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")

		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Silence, marker")
		assert_equal(harness:logged("[resume] explore: remembering explore/silence at 0.0s"), true)
	end)

	it("takes the marker out of rotation with Remove from Rotation, and plays a song", function()
		local harness = in_hub(MARKER_FIRST)

		press(harness, "remove_song")
		press(harness, "remove_song")

		assert_deep_equal(harness.library.removed_files, { "hub/silence" })
		assert_equal(harness:playing(), "hub/a.mp3")
	end)

	it("silences the game's music again once the audio output comes back", function()
		local harness = in_hub(MARKER_FIRST)

		harness.client.available = false
		harness:tick(0.1)
		harness.client.available = true
		harness:tick(0.1)

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().status, "Silence, marker")
	end)
end)

describe("MusicReplacer.lua switching back and forth between override folders", function()
	local EVENT_FOLDERS = {
		event = { { name = "e.mp3", duration = 300 } },
		["event/fortification_event"] = { { name = "f1.mp3", duration = 300 }, { name = "f2.mp3", duration = 300 } },
		["event/escape_event"] = { { name = "s1.mp3", duration = 300 }, { name = "s2.mp3", duration = 300 } },
	}

	-- Returns a harness in lm_cooling whose fortification event plays its folder's first song, `position` seconds in.
	local function in_fortification(position, settings)
		local harness = MainHarness.new({ files = EVENT_FOLDERS, settings = settings })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		harness:state("music_objective", "fortification_event")
		harness:settle()
		harness.client.position = position
		harness:tick(0.1)
		return harness
	end

	-- Moves the event on to `kind`, and waits for the override check to switch folders.
	local function switch_to(harness, kind)
		harness:state("music_objective", kind)
		harness:wait(0.6)
	end

	it("continues each folder's song where it stopped when the situation switches back to that folder", function()
		local harness = in_fortification(40)
		assert_equal(harness:playing(), "event/fortification_event/f1.mp3")

		switch_to(harness, "escape_event")
		assert_equal(harness:playing(), "event/escape_event/s1.mp3")
		assert_equal(harness:last_play().opts.start_position, nil)
		harness.client.position = 20
		harness:tick(0.1)

		switch_to(harness, "fortification_event")
		assert_equal(harness:playing(), "event/fortification_event/f1.mp3")
		assert_equal(harness:last_play().opts.start_position, 40)
		assert_equal(harness:last_play().opts.fade_in, true)
		assert_equal(harness:logged("[resume] event: remembering event/fortification_event/f1.mp3 at 40.0s"), true)

		switch_to(harness, "escape_event")
		assert_equal(harness:playing(), "event/escape_event/s1.mp3")
		assert_equal(harness:last_play().opts.start_position, 20)
	end)

	it("picks a fresh song on the way back with Resume Songs off", function()
		local harness = in_fortification(40, { resume_songs = false })

		switch_to(harness, "escape_event")
		switch_to(harness, "fortification_event")

		assert_equal(harness:last_play().opts.start_position, nil)
	end)

	it("picks a fresh song on the way back when the song had less than 10 seconds left", function()
		local harness = in_fortification(295)

		switch_to(harness, "escape_event")
		switch_to(harness, "fortification_event")

		assert_equal(harness:last_play().opts.start_position, nil)
	end)

	it("forgets the folders' songs once the situation ends", function()
		local harness = in_fortification(40)
		switch_to(harness, "escape_event")

		harness:state("music_objective", "None")
		harness:wait(9)
		harness:settle()
		assert_equal(harness:playing(), nil)

		harness:state("music_objective", "fortification_event")
		harness:settle()
		assert_equal(harness:playing():find("^event/fortification_event/") ~= nil, true)
		assert_equal(harness:last_play().opts.start_position, nil)
	end)
end)

describe("MusicReplacer.lua when playback stops working", function()
	it("hands the music back to the game at once, and takes over again once playback works", function()
		local harness = in_hub()

		harness.client.available = false
		harness:tick(0.1)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")

		harness.client.available = true
		harness:tick(0.1)
		assert_equal(harness:playing() ~= nil, true)
		assert_equal(harness.engine:wwise_state("music_zone"), "None")
	end)

	it("shows that there is no audio output in the debug overlay until playback works again", function()
		local harness = in_hub()

		harness.client.available = false
		harness:tick(0.1)
		assert_equal(harness.overlay.options.snapshot().status, "Vanilla, no audio output")

		harness.client.available = true
		harness:tick(0.1)
		assert_equal(harness.overlay.options.snapshot().status, "Custom")
	end)

	it("continues the song where it was once playback works again", function()
		local harness = in_hub()
		local song = harness:playing()
		harness.client.position = 64
		harness:tick(0.1)

		-- Losing the output takes the song with it.
		harness.client.available = false
		harness.client.current = nil
		harness:tick(0.1)
		harness.client.available = true
		harness:tick(0.1)

		assert_equal(harness:playing(), song)
		assert_equal(harness:last_play().opts.start_position, 64)
	end)

	-- Loses the audio output with a song playing at `position`.
	local function lose_output(harness, position)
		harness.client.position = position
		harness:tick(0.1)
		harness.client.available = false
		harness.client.current = nil
		harness:tick(0.1)
	end

	local function output_returns(harness)
		harness.client.engine_gone = false
		harness.client.available = true
		harness:tick(0.1)
	end

	it("keeps the lost song open until a loading screen, with the mod turned off too", function()
		for _, is_off in ipairs({ false, true }) do
			local harness = in_mission()
			lose_output(harness, 64)
			harness:wait(600)
			if is_off then
				harness.mod.on_disabled(false)
			end
			assert_deep_equal(kept_open(harness), { ["explore/x.mp3"] = 64 })

			harness.mod.on_game_state_changed("enter", "StateLoading")

			assert_deep_equal(kept_open(harness), {})
		end
	end)

	it("continues the lost song when its situation comes back later", function()
		local harness = in_mission({ combat_hold_seconds = 0 })
		lose_output(harness, 64)
		harness:fight(true)
		harness:settle()
		output_returns(harness)
		assert_equal(harness:playing(), "combat/c.mp3")

		harness:fight(false)
		harness:settle()

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness:last_play().opts.start_position, 64)
	end)

	it("continues a paused song that the engine turns out to be gone for as it resumes", function()
		local harness = in_hub()
		local song = harness:playing()
		harness.client.position = 64
		harness.mod.pause_song()
		harness:wait(5)
		harness.client.engine_gone = true
		harness.mod.pause_song()
		harness:tick(0.1)
		assert_deep_equal(kept_open(harness), { [song] = 64 })

		output_returns(harness)

		assert_equal(harness:playing(), song)
		assert_equal(harness:last_play().opts.start_position, 64)
		assert_deep_equal(kept_open(harness), {})
	end)

	it("keeps a paused song paused through a lost output", function()
		local harness = in_hub()
		harness.client.position = 64
		harness.mod.pause_song()
		harness.client.available = false
		harness:wait(5)
		output_returns(harness)
		assert_equal(harness:playing(), nil)

		harness.mod.pause_song()

		assert_equal(harness:last_play().opts.start_position, 64)
	end)

	it("continues a song that is lost in the moment it resumes", function()
		local harness = in_mission({ combat_hold_seconds = 0 })
		harness.client.position = 64
		harness:fight(true)
		harness:settle()
		harness:set_setting("source_combat", "game")
		harness:tick(0.1)
		harness:fight(false)
		while harness:playing() ~= "explore/x.mp3" do
			harness:tick(0.1)
		end
		harness.client.available = false
		harness.client.current = nil
		harness:tick(0.1)

		output_returns(harness)

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness:last_play().opts.start_position, 64)
	end)

	it("starts a new song once playback works again when none was playing as it stopped", function()
		local harness = in_hub()
		harness:set_setting("source_hub", "game")
		harness:tick(0.1)

		harness.client.available = false
		harness:tick(0.1)
		harness.client.available = true
		harness:set_setting("source_hub", "custom")
		harness:tick(0.1)

		assert_equal(harness:last_play().opts.start_position, nil)
	end)
end)

describe("MusicReplacer.lua during a change that is still settling", function()
	it("waits for the change to commit before following a changed setting, so the music switches once", function()
		local harness = in_mission({ combat_hold_seconds = 0 })
		local stops = harness.client.stops
		harness:fight(true)

		harness:set_setting("source_explore", "game")
		assert_equal(harness.client.stops, stops)

		harness:wait(0.7)
		assert_equal(harness:playing():find("^combat/") ~= nil, true)
	end)

	it("still follows the changed setting when the change settles back on the same context", function()
		local harness = in_mission({ combat_hold_seconds = 0 })
		harness:fight(true)
		harness:fight(false)

		harness:set_setting("source_explore", "game")
		harness:wait(0.7)

		assert_equal(harness:playing(), nil)
		assert_equal(harness:logged("[playback] explore: set to the game's music"), true)
	end)
end)

describe("MusicReplacer.lua the Next Song key", function()
	-- Presses the key the way DMF does, then lets the mod update once.
	local function press_next(harness)
		harness.mod.next_song()
		harness:tick(0.1)
	end

	it("crossfades to another song from the folder playing now, from its start, and names it", function()
		local harness = in_hub()
		assert_equal(harness:playing(), "hub/a.mp3")

		press_next(harness)

		local play = harness:last_play()
		assert_equal(play.file_path, "hub/b.mp3")
		assert_equal(play.opts.fade_in, true)
		assert_equal(play.opts.start_position, nil)
		assert_equal(play.opts.duration_seconds, 180)
		assert_equal(harness:last_on_screen_message(), "<control_next_song: b.mp3>")
		assert_equal(harness.overlay.options.snapshot().song, "b.mp3")
	end)

	it("shows markup in the song's name as plain text", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 200 }, { name = "{#color(255,0,0)}b.mp3", duration = 180 } } })

		press_next(harness)

		assert_equal(harness:last_on_screen_message(), "<control_next_song: { #color(255,0,0)}b.mp3>")
	end)

	it("keeps a folder's only song playing and says it is the only one", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } })
		local plays = #harness.client.plays

		press_next(harness)

		assert_equal(#harness.client.plays, plays)
		assert_equal(harness:playing(), "hub/only.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_only_song: <source_hub>, only.mp3>")
	end)

	it("resumes a folder's paused only song where it stopped, and says it is the only one", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } })
		harness.client.position = 50
		harness:tick(0.1)
		harness.mod.pause_song()
		harness:tick(0.1)

		press_next(harness)

		local play = harness:last_play()
		assert_equal(play.file_path, "hub/only.mp3")
		assert_equal(play.opts.start_position, 50)
		assert_equal(harness:last_on_screen_message(), "<control_only_song: <source_hub>, only.mp3>")
		assert_equal(harness.overlay.options.snapshot().status, "Custom")
	end)

	it("crossfades to the folder's one song left when the song playing now is no longer in it", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 } } })
		table.remove(harness.library.files.hub, 1)

		press_next(harness)

		assert_equal(harness:playing(), "hub/b.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_next_song: b.mp3>")
	end)

	it("keeps the song playing, and says the folder has no songs left, once a rescan emptied it", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 } } })
		local plays, stops = #harness.client.plays, harness.client.stops
		harness.library.files.hub = {}

		press_next(harness)

		assert_equal(#harness.client.plays, plays)
		assert_equal(harness.client.stops, stops)
		assert_equal(harness:playing(), "hub/a.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_no_songs_left: <source_hub>>")
	end)

	it("moves on to the folder's next song as usual once the new song ends", function()
		local harness = in_hub()
		press_next(harness)

		harness:finish_song(170, false)

		local play = harness:last_play()
		assert_equal(play.file_path, "hub/a.mp3")
		assert_equal(play.opts.fade_in, false)
	end)

	it("keeps no resume point for the skipped song, so the situation resumes the song that replaced it", function()
		local harness = in_mission()
		assert_equal(harness:playing(), "explore/x.mp3")
		press_next(harness)
		assert_equal(harness:playing(), "explore/y.mp3")
		harness.client.position = 42

		harness:fight(true)
		harness:settle()
		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:playing(), "explore/y.mp3")
		assert_equal(harness:last_play().opts.start_position, 42)
	end)

	it("leaves a later situation change its own pick", function()
		local harness = in_mission()
		press_next(harness)

		harness:fight(true)
		harness:settle()

		local play = harness:last_play()
		assert_equal(play.file_path, "combat/c.mp3")
		assert_equal(play.opts.fade_in, true)
		assert_equal(play.opts.start_position, nil)
	end)

	it("acts on the song playing now while a change is still settling", function()
		local harness = in_mission({ combat_hold_seconds = 0 })
		harness:fight(true)

		harness.mod.next_song()
		assert_equal(harness:playing(), "explore/y.mp3")

		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")
	end)

	it("says no song of yours is playing, and plays nothing, in a situation set to Vanilla or Silence", function()
		for _, source in ipairs({ "game", "silence" }) do
			local harness = in_hub(nil, { settings = { source_hub = source } })

			press_next(harness)

			assert_equal(harness:last_play(), nil)
			assert_equal(harness:last_on_screen_message(), "<control_no_song>")
		end
	end)

	it("says no song of yours is playing, and plays nothing, while the situation's folder has no songs", function()
		local harness = in_hub({ hub = {} })

		press_next(harness)

		assert_equal(harness:last_play(), nil)
		assert_equal(harness:last_on_screen_message(), "<control_no_song>")
	end)

	it("says no song of yours is playing, and changes nothing, while playback does not work", function()
		local harness = in_hub()
		local plays = #harness.client.plays
		harness.client.available = false
		harness:tick(0.1)

		press_next(harness)

		assert_equal(#harness.client.plays, plays)
		assert_equal(harness:last_on_screen_message(), "<control_no_song>")
	end)
end)

describe("MusicReplacer.lua the keys and buttons in the mod options", function()
	-- Adds the function names of `widgets` and the widgets below them to `names`, and returns `names`.
	local function collect_function_names(widgets, names)
		for _, widget in ipairs(widgets or {}) do
			names[#names + 1] = widget.function_name
			collect_function_names(widget.sub_widgets, names)
		end
		return names
	end

	it("each find their function on the mod", function()
		local harness = MainHarness.new()
		local names = collect_function_names(harness.engine:load("MusicReplacer_data").options.widgets, {})

		assert_equal(#names > 0, true)
		for _, name in ipairs(names) do
			assert_equal(type(harness.mod[name]), "function", name)
		end
	end)

	it("show no message for a key that changes a setting while For Key Presses is off", function()
		local harness = in_hub(nil, { settings = { key_press_messages = false } })
		local shown = #harness.on_screen_message.shown

		harness.mod.toggle_shuffle()
		harness.mod.lower_volume()

		assert_equal(harness.settings.shuffle, false)
		assert_equal(#harness.on_screen_message.shown, shown)
	end)
end)

describe("MusicReplacer.lua Shuffle", function()
	local THREE_HUB_SONGS = { hub = { { name = "a.mp3" }, { name = "b.mp3" }, { name = "c.mp3" } } }

	it("wraps Previous Song to the folder's last song with Shuffle off", function()
		local harness = in_hub(THREE_HUB_SONGS, { settings = { shuffle = false } })
		assert_equal(harness:playing(), "hub/a.mp3")

		harness.mod.previous_song()

		assert_equal(harness:playing(), "hub/c.mp3")
	end)

	it("follows the setting from the next song on, and leaves the song playing now alone", function()
		local harness = in_hub(THREE_HUB_SONGS)
		local plays = #harness.client.plays

		harness:set_setting("shuffle", false)
		assert_equal(#harness.client.plays, plays)

		harness.mod.previous_song()
		assert_equal(harness:playing(), "hub/c.mp3")
	end)

	it("turns Shuffle off and on with its key, saves the choice, and says which", function()
		local harness = in_hub(THREE_HUB_SONGS)

		harness.mod.toggle_shuffle()
		assert_equal(harness.settings.shuffle, false)
		assert_equal(harness:last_on_screen_message(), "<control_shuffle_off>")
		harness.mod.previous_song()
		assert_equal(harness:playing(), "hub/c.mp3")

		harness.mod.toggle_shuffle()
		assert_equal(harness.settings.shuffle, true)
		assert_equal(harness:last_on_screen_message(), "<control_shuffle_on>")
	end)

	it("lowers and raises Custom Music Volume by 5% with its keys, saves it, and says the new volume", function()
		local harness = in_hub(THREE_HUB_SONGS, { settings = { custom_music_volume = 80 } })

		harness.mod.lower_volume()
		assert_equal(harness.settings.custom_music_volume, 75)
		assert_equal(harness.client.volume, 0.75)
		assert_equal(harness:last_on_screen_message(), "<control_volume: 75>")

		harness.mod.raise_volume()
		harness.mod.raise_volume()
		assert_equal(harness.settings.custom_music_volume, 85)
		assert_equal(harness.client.volume, 0.85)
		assert_equal(harness:last_on_screen_message(), "<control_volume: 85>")
	end)

	it("keeps Custom Music Volume within 0% and 100% with its keys", function()
		local harness = in_hub(THREE_HUB_SONGS, { settings = { custom_music_volume = 98 } })
		harness.mod.raise_volume()
		assert_equal(harness.settings.custom_music_volume, 100)

		harness:set_setting("custom_music_volume", 3)
		harness.mod.lower_volume()
		assert_equal(harness.settings.custom_music_volume, 0)
		assert_equal(harness:last_on_screen_message(), "<control_volume: 0>")
	end)

	it("follows the situation's own Shuffle over Playback's", function()
		local harness = in_hub(THREE_HUB_SONGS, { settings = { shuffle = true, shuffle_hub = "off" } })

		harness.mod.previous_song()

		assert_equal(harness:playing(), "hub/c.mp3")
	end)

	it("turns the situation's own Shuffle off and on with its key while it has one, and names the situation", function()
		local harness = in_hub(THREE_HUB_SONGS, { settings = { shuffle_hub = "on" } })

		harness.mod.toggle_shuffle()
		assert_equal(harness.settings.shuffle_hub, "off")
		assert_equal(harness.mod:get("shuffle"), true)
		assert_equal(harness:last_on_screen_message(), "<control_shuffle_off_for: <source_hub>>")
		harness.mod.previous_song()
		assert_equal(harness:playing(), "hub/c.mp3")
	end)

	it("shows and hides the debug overlay with its key, saves the choice, and shows no message", function()
		local harness = in_hub()
		local shown = #harness.on_screen_message.shown

		harness.mod.toggle_debug_overlay()
		assert_equal(harness.settings.debug_overlay, true)
		assert_equal(harness.overlay.enabled, true)

		harness.mod.toggle_debug_overlay()
		assert_equal(harness.settings.debug_overlay, false)
		assert_equal(harness.overlay.enabled, false)
		assert_equal(#harness.on_screen_message.shown, shown)
	end)

	it("toggles while no song of yours plays, since it only decides the next pick", function()
		local harness = in_hub({ hub = {} })

		harness.mod.toggle_shuffle()

		assert_equal(harness.settings.shuffle, false)
		assert_equal(harness:last_on_screen_message(), "<control_shuffle_off>")
	end)
end)

describe("MusicReplacer.lua Let Songs Finish", function()
	-- A mission with Let Songs Finish on, in a fight whose song is combat/c.mp3.
	local function in_fight(settings)
		settings = settings or {}
		settings.let_songs_finish = true
		local harness = in_mission(settings)
		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")
		return harness
	end

	local function end_fight(harness)
		harness:fight(false)
		harness:wait(8)
		harness:settle()
	end

	it("plays the fight's song to its end before explore takes over", function()
		local harness = in_fight()
		local plays = #harness.client.plays

		end_fight(harness)
		assert_equal(#harness.client.plays, plays)
		assert_equal(harness:playing(), "combat/c.mp3")
		assert_equal(harness.overlay.options.snapshot().after_song, "explore")

		harness:finish_song(150, false)
		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness.overlay.options.snapshot().after_song, nil)
	end)

	it("gives way at once to a situation whose songs would not play, since the game's music plays there", function()
		local harness = in_mission({ let_songs_finish = true })
		for _ = 1, 2 do
			harness:finish_song(0, true)
		end
		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")

		end_fight(harness)

		assert_equal(harness:playing(), nil)
		assert_equal(harness.overlay.options.snapshot().after_song, nil)
	end)

	it("makes a looping song play to the end of its pass, and loop again if the fight comes back first", function()
		local harness = in_fight({ repeat_song = true })
		assert_equal(harness:last_play().opts.loop, true)

		end_fight(harness)
		assert_equal(harness:last_play().opts.loop, false)

		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")
		assert_equal(harness:last_play().opts.loop, true)
		assert_equal(harness.overlay.options.snapshot().after_song, nil)
	end)

	it("switches at once to a more intense situation", function()
		local harness = in_mission({ let_songs_finish = true })

		harness:fight(true)
		harness:settle()

		assert_equal(harness:playing(), "combat/c.mp3")
	end)

	it("switches at once when the calmer situation plays the game's music", function()
		local harness = in_fight({ source_explore = "game" })

		end_fight(harness)

		assert_equal(harness:playing(), nil)
	end)

	it("switches at once when the calmer situation's folder holds only a marker", function()
		for _, marker in ipairs({ "vanilla", "silence" }) do
			local harness = MainHarness.new({
				settings = { let_songs_finish = true },
				files = { explore = { { name = marker } }, combat = { { name = "c.mp3", duration = 200 } } },
			})
			harness:cold_start_to_hub()
			harness:leave_hub()
			harness:enter_mission("lm_cooling", "zone_3")
			harness:fight(true)
			harness:settle()
			assert_equal(harness:playing(), "combat/c.mp3")

			end_fight(harness)

			assert_equal(harness:playing(), nil)
			assert_equal(harness.overlay.options.snapshot().after_song, nil)
		end
	end)

	it("moves on to the waiting situation with Next Song", function()
		local harness = in_fight()
		end_fight(harness)

		harness.mod.next_song()

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_next_song: x.mp3>")
	end)

	it("lets the waiting situation take over at once when turned off", function()
		local harness = in_fight()
		end_fight(harness)

		harness:set_setting("let_songs_finish", false)

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness.overlay.options.snapshot().after_song, nil)
	end)

	it("switches at once while it is off", function()
		local harness = in_mission()
		harness:fight(true)
		harness:settle()

		end_fight(harness)

		assert_equal(harness:playing(), "explore/x.mp3")
	end)
end)

describe("MusicReplacer.lua Skip", function()
	it("plays the situation below at once when the one playing is set to Skip, and names the skipped one in the overlay", function()
		local harness = in_mission()
		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")

		harness:set_setting("source_combat", "skip")

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_deep_equal(harness.overlay.options.snapshot().skipped, { "combat" })
	end)

	it("keeps a skipped event's own music silenced while the situation below plays your songs", function()
		local harness = in_mission({ source_event = "skip" })

		harness:state("music_objective", "hacking_event")
		harness:settle()

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness.engine:wwise_state("music_objective"), "None")
	end)
end)

describe("MusicReplacer.lua effects", function()
	it("plays songs without effects and at their own speed by default", function()
		local harness = in_hub()

		assert_equal(harness:last_play().opts.effects, nil)
		assert_equal(harness:last_play().opts.speed, 1)
	end)

	it("plays every situation through the Global profile by default, with the effects Global turns on", function()
		local harness = in_mission({ use_reverb_0 = true, use_eq_0 = true })
		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness:last_play().opts.effects, "0/eq+reverb")

		harness:fight(true)
		harness:settle()

		assert_equal(harness:playing(), "combat/c.mp3")
		assert_equal(harness:last_play().opts.effects, "0/eq+reverb")
	end)

	it("plays a situation that picks Profile 1, 2, or 3 with reverb at once, while the rest stay without effects", function()
		local harness = in_mission({ effects_combat = "profile_1" })
		assert_equal(harness:last_play().opts.effects, nil)

		harness:fight(true)
		harness:settle()

		assert_equal(harness:playing(), "combat/c.mp3")
		assert_equal(harness:last_play().opts.effects, "1/reverb")
	end)

	-- Returns a harness that has settled into a mission's explore music, with a horde that has just started, and explore and horde songs.
	local function in_horde(settings)
		local harness = MainHarness.new({
			settings = settings,
			files = {
				explore = { { name = "x.mp3", duration = 300 } },
				horde = { { name = "h.mp3", duration = 200 } },
			},
		})
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		harness:state("music_combat", "horde_high")
		harness:settle()
		return harness
	end

	it("plays Horde through Effects at High and Effects at Low as the game reports the horde, and keeps the last through a drop-out", function()
		local harness = in_horde({ horde_effects_high = "profile_1", horde_effects_low = "profile_2" })
		assert_equal(harness:playing(), "horde/h.mp3")
		assert_equal(harness:last_play().opts.effects, "1/reverb")

		harness:state("music_combat", "horde_low")
		harness:wait(4.9)
		assert_equal(harness:last_play().opts.effects, "1/reverb")
		harness:wait(0.2)
		assert_equal(harness:last_play().opts.effects, "2/echo+reverb")
		assert_equal(harness.client.effects_seconds, 0.5)
		assert_equal(harness.client.speed_seconds, 0.5)
		assert_equal(harness:logged("[playback] horde: the song playing now plays with effects 2/echo+reverb"), true)

		harness:state("music_combat", "None")
		harness:wait(1)
		assert_equal(harness:last_play().opts.effects, "2/echo+reverb")
	end)

	it("follows an intensity that changed while another situation came and went, with the song playing on", function()
		local harness = in_horde({ horde_effects_high = "profile_1", horde_effects_low = "profile_2", horde_intensity_fade_seconds = 1.5 })
		local plays = #harness.client.plays

		harness:state("music_objective", "last_man_standing")
		harness:tick(0.1)
		harness:state("music_combat", "horde_low")
		harness:tick(0.1)
		harness:state("music_objective", "None")
		harness:wait(1)

		assert_equal(harness:playing(), "horde/h.mp3")
		assert_equal(#harness.client.plays, plays)
		assert_equal(harness:last_play().opts.effects, "2/echo+reverb")
		assert_equal(harness.client.effects_seconds, 1.5)
	end)

	it("keeps the song's effects when another situation came and went, and the game reports no intensity after it", function()
		local harness = in_horde({ horde_effects_high = "profile_1" })

		harness:state("music_objective", "last_man_standing")
		harness:tick(0.1)
		harness:state("music_combat", "None")
		harness:tick(0.1)
		harness:state("music_objective", "None")
		harness:wait(1)

		assert_equal(harness:playing(), "horde/h.mp3")
		assert_equal(harness:last_play().opts.effects, "1/reverb")
	end)

	it("plays Event through Effects at High and Effects at Low as the game reports the event's intensity, with Event's own fade", function()
		local harness = MainHarness.new({
			settings = { event_effects_high = "profile_1", event_effects_low = "profile_2", event_intensity_fade_seconds = 1.5 },
			files = {
				explore = { { name = "x.mp3", duration = 300 } },
				event = { { name = "e.mp3", duration = 200 } },
			},
		})
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		harness:state("event_intensity", "high")
		harness:state("music_objective", "fortification_event")
		harness:settle()
		assert_equal(harness:playing(), "event/e.mp3")
		assert_equal(harness:last_play().opts.effects, "1/reverb")

		harness:state("event_intensity", "low")
		harness:wait(5.1)
		assert_equal(harness:last_play().opts.effects, "2/echo+reverb")
		assert_equal(harness.client.effects_seconds, 1.5)
	end)

	it("plays Horde's own Effects at an intensity set to Same as Horde, and follows a change of the setting at once", function()
		local harness = in_horde({ effects_horde = "profile_1" })
		assert_equal(harness:last_play().opts.effects, "1/reverb")

		harness:set_setting("horde_effects_high", "profile_2")
		assert_equal(harness:last_play().opts.effects, "2/echo+reverb")
	end)

	it("logs the effects and the speed each song plays with, and the new ones when a setting changes them", function()
		local harness = in_hub(nil, { settings = { effects_hub = "profile_2" } })
		assert_equal(harness:logged(", effects 2/echo+reverb)"), true)

		harness:set_setting("effects_hub", "profile_3")
		assert_equal(harness:logged("[playback] hub: the song playing now plays with speed 150%"), true)

		harness:set_setting("effects_hub", "none")
		assert_equal(harness:logged("[playback] hub: the song playing now plays with no effects"), true)
	end)

	it("logs no change of effects during a pause, and resumes the song with the effects of the intensity it has then", function()
		local harness = in_horde({ horde_effects_high = "profile_1", horde_effects_low = "profile_2" })

		harness.mod.pause_song()
		harness:state("music_combat", "horde_low")
		harness:wait(5.1)
		assert_equal(harness:logged("the song playing now plays with"), false)

		harness.mod.pause_song()
		assert_equal(harness:playing(), "horde/h.mp3")
		assert_equal(harness:last_play().opts.effects, "2/echo+reverb")
	end)

	it("logs no change of effects while a situation is silent", function()
		local harness = in_hub(nil, { settings = { source_hub = "silence" } })

		harness:set_setting("effects_hub", "profile_2")
		assert_equal(harness:logged("the song playing now plays with"), false)
	end)

	it("starts each numbered profile with a sound of its own: a hall, a cave with an echo, and a faster speed", function()
		local harness = in_hub()

		harness:set_setting("effects_hub", "profile_1")
		assert_equal(harness:last_play().opts.effects, "1/reverb")
		assert_equal(harness:last_play().opts.speed, 1)

		harness:set_setting("effects_hub", "profile_2")
		assert_equal(harness:last_play().opts.effects, "2/echo+reverb")

		harness:set_setting("effects_hub", "profile_3")
		assert_equal(harness:last_play().opts.effects, nil)
		assert_equal(harness:last_play().opts.speed, 1.5)
	end)

	it("puts every setting of a profile back to that profile's own default with its Reset button, and says so", function()
		local harness = in_hub(nil, { settings = { effects_hub = "profile_2", reverb_mix_2 = 70, use_echo_2 = false, use_eq_2 = true } })
		assert_equal(harness:last_play().opts.effects, "2/eq+reverb")

		harness.mod.reset_profile_2()

		assert_equal(harness:last_play().opts.effects, "2/echo+reverb")
		assert_equal(harness.client.reverb[2].WetDryMix, 30)
		assert_equal(harness:last_on_screen_message(), "<control_profile_reset: <profile_2>>")
	end)

	it("resets only the profile whose button was pressed", function()
		local harness = in_hub(nil, { settings = { use_reverb_0 = true, reverb_mix_1 = 70 } })

		harness.mod.reset_profile_0()

		assert_equal(harness:last_play().opts.effects, nil)
		assert_equal(harness.client.reverb[1].WetDryMix, 70)
		assert_equal(harness:last_on_screen_message(), "<control_profile_reset: <profile_global>>")
	end)

	it("plays a situation through the profile its own Effects choice picks, or without effects for None", function()
		local harness = in_mission({ use_reverb_0 = true, use_reverb_2 = false, use_echo_2 = true, effects_combat = "profile_2" })
		assert_equal(harness:last_play().opts.effects, "0/reverb")

		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")
		assert_equal(harness:last_play().opts.effects, "2/echo")
	end)

	it("plays a situation on None without effects even while its profile would turn them on", function()
		local harness = in_hub(nil, { settings = { use_reverb_0 = true, effects_hub = "none" } })

		assert_equal(harness:last_play().opts.effects, nil)
	end)

	it("names a profile's effects by the effects on, in the order the chain plays them", function()
		local harness = in_hub(nil, { settings = { effects_hub = "profile_3", use_reverb_3 = false, use_echo_3 = true } })
		assert_equal(harness:last_play().opts.effects, "3/echo")

		harness:set_setting("use_reverb_3", true)
		assert_equal(harness:last_play().opts.effects, "3/echo+reverb")

		harness:set_setting("use_eq_3", true)
		assert_equal(harness:last_play().opts.effects, "3/eq+echo+reverb")

		harness:set_setting("use_echo_3", false)
		assert_equal(harness:last_play().opts.effects, "3/eq+reverb")
	end)

	it("moves the song playing now to its new effects as soon as its profile or its profile's choices change", function()
		local harness = in_hub(nil, { settings = { use_echo_2 = false } })
		assert_equal(harness:last_play().opts.effects, nil)

		harness:set_setting("effects_hub", "profile_2")
		assert_equal(harness:last_play().opts.effects, "2/reverb")

		harness:set_setting("use_reverb_2", false)
		assert_equal(harness:last_play().opts.effects, nil)
	end)

	it("leaves the song playing now as it is when another profile changes", function()
		local harness = in_hub(nil, { settings = { use_reverb_0 = true } })

		harness:set_setting("use_eq_2", true)

		assert_equal(harness:last_play().opts.effects, "0/reverb")
	end)

	it("changes no song's effects while the mod is off, but still gives a profile its new reverb", function()
		local harness = in_hub()
		harness.mod.on_disabled(false)

		harness:set_setting("use_reverb_0", true)
		harness:set_setting("reverb_mix_0", 70)

		assert_equal(harness.client.effects, nil)
		assert_equal(harness.client.speed, nil)
		assert_equal(harness.client.reverb[0].WetDryMix, 70)
	end)

	it("gives every profile its reverb at startup, and a profile its new reverb as soon as one of its reverb settings changes", function()
		local harness = in_hub()
		for profile = 0, 3 do
			assert_equal(harness.client.reverb[profile].WetDryMix, 30)
		end
		assert_equal(harness.client.reverb[0].DecayTime, 1.8)
		assert_equal(harness.client.reverb[1].DecayTime, 3.92)

		harness:set_setting("reverb_mix_2", 70)
		assert_equal(harness.client.reverb[2].WetDryMix, 70)
		assert_equal(harness.client.reverb[1].WetDryMix, 30)

		harness:set_setting("reverb_room_3", "cave")
		assert_equal(math.abs(harness.client.reverb[3].DecayTime - 2.91 * 1.3) < 1e-9, true)

		harness:set_setting("reverb_strength_0", 10)
		assert_equal(harness.client.reverb[0].ReverbGain, -4)
	end)

	it("gives every profile a flat EQ at startup, and a profile a band's new gain as soon as the band changes", function()
		local harness = in_hub()
		for profile = 0, 3 do
			for band = 0, 3 do
				assert_equal(harness.client.eq[profile]["Gain" .. band], 1)
			end
		end

		harness:set_setting("eq_treble_2", 6)

		assert_equal(math.abs(harness.client.eq[2].Gain3 - 10 ^ (6 / 20)) < 1e-9, true)
		assert_equal(harness.client.eq[1].Gain3, 1)
	end)

	it("gives every profile its echo at startup, and a profile its new echo as soon as one of its echo settings changes", function()
		local harness = in_hub()
		assert_deep_equal(harness.client.echo[1], { WetDryMix = 0.3, Feedback = 0.3, Delay = 500 })

		harness:set_setting("echo_delay_3", 250)
		harness:set_setting("echo_feedback_3", 60)
		harness:set_setting("echo_mix_3", 50)

		assert_deep_equal(harness.client.echo[3], { WetDryMix = 0.5, Feedback = 0.6, Delay = 250 })
		assert_equal(harness.client.echo[1].Delay, 500)
	end)

	it("plays a situation at its profile's Playback Speed while that profile uses it", function()
		local harness = in_hub(nil, { settings = { playback_speed_0 = 125 } })
		assert_equal(harness:last_play().opts.speed, 1)

		harness:set_setting("use_speed_0", true)
		assert_equal(harness:last_play().opts.speed, 1.25)

		harness:set_setting("playback_speed_0", 80)
		assert_equal(harness:last_play().opts.speed, 0.8)

		harness:set_setting("effects_hub", "none")
		assert_equal(harness:last_play().opts.speed, 1)
	end)
end)

describe("MusicReplacer.lua Repeat Song", function()
	it("loops every song that starts while it is on, and gives none an end fade", function()
		local harness = in_hub(nil, { settings = { repeat_song = true } })
		assert_equal(harness:last_play().opts.loop, true)

		harness.mod.next_song()

		local play = harness:last_play()
		assert_equal(play.file_path, "hub/b.mp3")
		assert_equal(play.opts.loop, true)
		assert_equal(play.opts.duration_seconds, nil)
	end)

	it("makes the song playing now loop, or play to its end, without starting it again", function()
		local harness = in_hub()
		local plays = #harness.client.plays

		harness:set_setting("repeat_song", true)
		assert_equal(harness:last_play().opts.loop, true)
		assert_equal(harness:last_play().opts.duration_seconds, nil)

		harness:set_setting("repeat_song", false)
		assert_equal(harness:last_play().opts.loop, false)
		assert_equal(harness:last_play().opts.duration_seconds, 200)
		assert_equal(#harness.client.plays, plays)
	end)

	it("keeps a folder's only song looping when turned off", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } }, { settings = { repeat_song = true } })

		harness:set_setting("repeat_song", false)

		assert_equal(harness:last_play().opts.loop, true)
	end)

	it("starts the song over once it ends, when it was too close to its end to loop", function()
		local harness = in_hub()
		harness.client.refuse_loop = true

		harness:set_setting("repeat_song", true)
		assert_equal(harness:last_play().opts.loop, false)

		harness:finish_song(170, false)
		local play = harness:last_play()
		assert_equal(play.file_path, "hub/a.mp3")
		assert_equal(play.opts.loop, true)
		assert_equal(play.opts.start_position, nil)
	end)

	it("moves on from a song that ended at once, instead of repeating it", function()
		local harness = in_hub(nil, { settings = { repeat_song = true } })

		harness:finish_song(0, false)

		assert_equal(harness:playing(), "hub/b.mp3")
	end)

	it("keeps a looping song's place in its last seconds, so the situation returns to it", function()
		local harness = in_mission({ repeat_song = true })
		harness.client.position = 296

		harness:fight(true)
		harness:settle()
		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness:last_play().opts.start_position, 296)
	end)

	-- A song's ending is often near silence, so a resume there faded in unheard and the loop's start came in at full volume.
	it("starts a looping song over when less than a second of it would be left after its fade-in", function()
		local harness = in_mission({ repeat_song = true })
		harness.client.position = 297.5

		harness:fight(true)
		harness:settle()
		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness:last_play().opts.start_position, nil)
		-- The copy still open is freed, since no song that can resume names it.
		assert_equal(kept_open(harness)["explore/x.mp3"], nil)
	end)

	it("goes by what is really left of a looping song that is still open, whatever length Windows gives", function()
		-- Where the song stopped in one that Windows gives 300 seconds, what is really left of it, and whether it continues.
		local cases = {
			{ position = 350, seconds_left = 40, continues = true },
			{ position = 298, seconds_left = false, continues = true },
			{ position = 298, seconds_left = 3, continues = true },
			{ position = 290, seconds_left = 2.9, continues = false },
			{ position = 100, seconds_left = 200, continues = true },
		}
		for _, case in ipairs(cases) do
			local harness = in_mission({ repeat_song = true })
			harness.client.position = case.position

			harness:fight(true)
			harness:settle()
			harness.client.open_seconds_left = case.seconds_left
			harness:fight(false)
			harness:wait(8)
			harness:settle()

			assert_equal(harness:playing(), "explore/x.mp3")
			assert_equal(harness:last_play().opts.start_position, case.continues and case.position or nil)
		end
	end)

	it("says why a song that has to be opened again past the length Windows gives starts over, without negative seconds", function()
		local harness = in_mission({ repeat_song = true })
		harness.client.position = 350

		harness:fight(true)
		harness:settle()
		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:last_play().opts.start_position, nil)
		local reason = nil
		for _, line in ipairs(harness.lines) do
			reason = line:match("^%[resume%] explore: (explore/x.mp3 stopped at .*)$") or reason
		end
		assert_equal(reason, "explore/x.mp3 stopped at 350.0s, past the 300.0s Windows gives it, so it cannot be opened there and starts over")
	end)

	it("measures the time left after the fade-in by the situation's own Fade Length", function()
		local harness = in_mission({ repeat_song = true, own_fade_explore = true, fade_seconds_explore = 5 })
		harness.client.position = 295

		harness:fight(true)
		harness:settle()
		harness:fight(false)
		harness:wait(8)
		harness:settle()

		assert_equal(harness:last_play().opts.start_position, nil)
	end)

	it("loops a paused song once it resumes", function()
		local harness = in_hub()
		harness.client.position = 50
		harness.mod.pause_song()

		harness:set_setting("repeat_song", true)
		harness.mod.pause_song()

		local play = harness:last_play()
		assert_equal(play.opts.start_position, 50)
		assert_equal(play.opts.loop, true)
	end)

	it("turns Repeat Song on and off with its key, saves the choice, and says which", function()
		local harness = in_hub()

		harness.mod.toggle_repeat_song()
		assert_equal(harness.settings.repeat_song, true)
		assert_equal(harness:last_play().opts.loop, true)
		assert_equal(harness:last_on_screen_message(), "<control_repeat_song_on>")

		harness.mod.toggle_repeat_song()
		assert_equal(harness.settings.repeat_song, false)
		assert_equal(harness:last_on_screen_message(), "<control_repeat_song_off>")
	end)

	it("logs its key before what the change does to the song playing now", function()
		for _, settings in ipairs({ { repeat_song = false }, { repeat_hub = "off" } }) do
			local harness = in_hub(nil, { settings = settings })
			local logged = #harness.lines

			harness.mod.toggle_repeat_song()

			assert_equal(harness.lines[logged + 1]:find("[control] repeat on", 1, true) ~= nil, true)
			assert_equal(harness.lines[logged + 2]:find("loops now", 1, true) ~= nil, true)
		end
	end)

	it("follows the situation's own Repeat Song over Playback's", function()
		local looping = in_hub(nil, { settings = { repeat_song = false, repeat_hub = "on" } })
		local not_looping = in_hub(nil, { settings = { repeat_song = true, repeat_hub = "off" } })

		assert_equal(looping:last_play().opts.loop, true)
		assert_equal(not_looping:last_play().opts.loop, false)
	end)

	it("turns the situation's own Repeat Song on and off with its key while it has one, and names the situation", function()
		local harness = in_hub(nil, { settings = { repeat_hub = "off" } })

		harness.mod.toggle_repeat_song()

		assert_equal(harness.settings.repeat_hub, "on")
		assert_equal(harness.mod:get("repeat_song"), false)
		assert_equal(harness:last_play().opts.loop, true)
		assert_equal(harness:last_on_screen_message(), "<control_repeat_song_on_for: <source_hub>>")
	end)

	it("toggles while no song of yours plays", function()
		local harness = in_hub({ hub = {} })

		harness.mod.toggle_repeat_song()

		assert_equal(harness.settings.repeat_song, true)
		assert_equal(harness:last_on_screen_message(), "<control_repeat_song_on>")
	end)
end)

describe("MusicReplacer.lua the Previous Song key", function()
	local THREE_HUB_SONGS = { hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 }, { name = "c.mp3", duration = 160 } } }

	local function press(harness, control)
		harness.mod[control]()
		harness:tick(0.1)
	end

	it("crossfades back to the song Next Song skipped, from its start, and names it", function()
		local harness = in_hub()
		press(harness, "next_song")
		assert_equal(harness:playing(), "hub/b.mp3")

		press(harness, "previous_song")

		local play = harness:last_play()
		assert_equal(play.file_path, "hub/a.mp3")
		assert_equal(play.opts.fade_in, true)
		assert_equal(play.opts.start_position, nil)
		assert_equal(play.opts.duration_seconds, 200)
		assert_equal(harness:last_on_screen_message(), "<control_previous_song: a.mp3>")
	end)

	it("lets Next Song return to the songs it went back past, then go on to a new one", function()
		local harness = in_hub(THREE_HUB_SONGS)
		press(harness, "next_song")
		press(harness, "previous_song")
		assert_equal(harness:playing(), "hub/a.mp3")

		press(harness, "next_song")
		assert_equal(harness:playing(), "hub/b.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_next_song: b.mp3>")

		press(harness, "next_song")
		assert_equal(harness:playing(), "hub/c.mp3")
	end)

	it("returns to a song it went back past when the song playing now ends by itself", function()
		local harness = in_hub(THREE_HUB_SONGS)
		press(harness, "next_song")
		press(harness, "next_song")
		press(harness, "previous_song")
		press(harness, "previous_song")
		assert_equal(harness:playing(), "hub/a.mp3")

		harness:finish_song(200, false)

		assert_equal(harness:playing(), "hub/b.mp3")
	end)

	it("starts a new situation with no songs to return to", function()
		local harness = in_hub(THREE_HUB_SONGS)
		press(harness, "next_song")
		press(harness, "previous_song")

		harness:set_setting("source_hub", "game")
		harness:set_setting("source_hub", "custom")

		assert_equal(harness:playing(), "hub/c.mp3")
	end)

	it("goes back to the song that played through before the song playing now", function()
		local harness = in_hub()
		harness:finish_song(200, false)
		assert_equal(harness:playing(), "hub/b.mp3")

		press(harness, "previous_song")

		assert_equal(harness:playing(), "hub/a.mp3")
	end)

	it("keeps going back on each press, then starts the situation's first song over", function()
		local harness = in_hub(THREE_HUB_SONGS)
		press(harness, "next_song")
		press(harness, "next_song")
		assert_equal(harness:playing(), "hub/c.mp3")

		press(harness, "previous_song")
		assert_equal(harness:playing(), "hub/b.mp3")
		press(harness, "previous_song")
		assert_equal(harness:playing(), "hub/a.mp3")

		local plays = #harness.client.plays
		press(harness, "previous_song")
		assert_equal(#harness.client.plays, plays + 1)
		assert_equal(harness:playing(), "hub/a.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_restart_song: a.mp3>")
	end)

	it("starts the song playing now over once it is 3 seconds in, and goes back on the next press", function()
		local harness = in_hub()
		press(harness, "next_song")
		harness.client.position = 3

		press(harness, "previous_song")
		assert_equal(harness:last_play().file_path, "hub/b.mp3")
		assert_equal(harness:last_play().opts.start_position, nil)
		assert_equal(harness:last_on_screen_message(), "<control_restart_song: b.mp3>")

		harness.client.position = 0
		press(harness, "previous_song")
		assert_equal(harness:playing(), "hub/a.mp3")
	end)

	it("goes back on Previous Song within 3 real seconds of a song at another speed", function()
		local harness = in_hub(nil, { settings = { use_speed_0 = true, playback_speed_0 = 200 } })
		harness.mod.next_song()
		harness:tick(0.1)
		assert_equal(harness:playing(), "hub/b.mp3")

		-- 5 seconds into the song at 200% is 2.5 real seconds in.
		harness.client.position = 5
		harness.mod.previous_song()
		harness:tick(0.1)

		assert_equal(harness:playing(), "hub/a.mp3")
	end)

	it("starts the song over when it is the situation's first", function()
		local harness = in_hub()
		local plays = #harness.client.plays

		press(harness, "previous_song")

		assert_equal(#harness.client.plays, plays + 1)
		assert_equal(harness:last_play().file_path, "hub/a.mp3")
		assert_equal(harness:last_play().opts.fade_in, true)
		assert_equal(harness:last_on_screen_message(), "<control_restart_song: a.mp3>")
	end)

	it("does not go back past a situation change", function()
		local harness = in_mission()
		press(harness, "next_song")
		harness:fight(true)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")

		press(harness, "previous_song")

		assert_equal(harness:playing(), "combat/c.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_restart_song: c.mp3>")
	end)

	it("starts a folder's only song over while it plays", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } })
		harness.client.position = 50
		harness:tick(0.1)

		press(harness, "previous_song")

		assert_equal(harness:last_play().opts.start_position, nil)
		assert_equal(harness:last_on_screen_message(), "<control_restart_song: only.mp3>")
	end)

	it("starts a folder's paused only song over, and plays it", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } })
		harness.client.position = 50
		harness:tick(0.1)
		press(harness, "pause_song")

		press(harness, "previous_song")

		local play = harness:last_play()
		assert_equal(play.file_path, "hub/only.mp3")
		assert_equal(play.opts.start_position, nil)
		assert_equal(harness:last_on_screen_message(), "<control_restart_song: only.mp3>")
		assert_equal(harness.overlay.options.snapshot().status, "Custom")
	end)

	it("passes over an earlier song that a rescan removed", function()
		local harness = in_hub(THREE_HUB_SONGS)
		press(harness, "next_song")
		press(harness, "next_song")
		table.remove(harness.library.files.hub, 2)

		press(harness, "previous_song")

		assert_equal(harness:playing(), "hub/a.mp3")
	end)

	it("never goes back to a song that could not play", function()
		local harness = in_hub()
		harness:finish_song(0, true)
		assert_equal(harness:playing(), "hub/b.mp3")

		press(harness, "previous_song")

		assert_equal(harness:playing(), "hub/b.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_restart_song: b.mp3>")
	end)

	it("says no song of yours is playing, and plays nothing, in a situation set to Vanilla", function()
		local harness = in_hub(nil, { settings = { source_hub = "game" } })

		press(harness, "previous_song")

		assert_equal(harness:last_play(), nil)
		assert_equal(harness:last_on_screen_message(), "<control_no_song>")
	end)
end)

describe("MusicReplacer.lua the Restart Song key", function()
	local function press_restart(harness)
		harness.mod.restart_song()
		harness:tick(0.1)
	end

	it("crossfades to the start of the song playing now, however far in it is, and names it", function()
		local harness = in_hub()
		harness.client.position = 120
		local plays = #harness.client.plays

		press_restart(harness)

		assert_equal(#harness.client.plays, plays + 1)
		local play = harness:last_play()
		assert_equal(play.file_path, "hub/a.mp3")
		assert_equal(play.opts.fade_in, true)
		assert_equal(play.opts.start_position, nil)
		assert_equal(play.opts.duration_seconds, 200)
		assert_equal(harness:last_on_screen_message(), "<control_restart_song: a.mp3>")
	end)

	it("keeps a folder's only song looping", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } })

		press_restart(harness)

		assert_equal(harness:last_play().opts.loop, true)
	end)

	it("loops the song once a rescan left it the folder's only one", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 } } })
		table.remove(harness.library.files.hub, 2)

		press_restart(harness)

		assert_equal(harness:last_play().opts.loop, true)
	end)

	it("keeps the song playing, and says so, once a rescan no longer finds its file in the folder", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 } } })
		harness.client.position = 120
		local plays, stops = #harness.client.plays, harness.client.stops
		table.remove(harness.library.files.hub, 1)

		for _, key in ipairs({ "restart_song", "previous_song" }) do
			harness.mod[key]()
			harness:tick(0.1)

			assert_equal(#harness.client.plays, plays)
			assert_equal(harness.client.stops, stops)
			assert_equal(harness:playing(), "hub/a.mp3")
			assert_equal(harness:last_on_screen_message(), "<control_song_gone: <source_hub>, a.mp3>")
		end
	end)

	it("adds nothing for Previous Song to go back to", function()
		local harness = in_hub()
		press_restart(harness)

		harness.mod.previous_song()

		assert_equal(harness:last_on_screen_message(), "<control_restart_song: a.mp3>")
	end)

	it("says no song of yours is playing, and plays nothing, in a situation set to Silence", function()
		local harness = in_hub(nil, { settings = { source_hub = "silence" } })

		press_restart(harness)

		assert_equal(harness:last_play(), nil)
		assert_equal(harness:last_on_screen_message(), "<control_no_song>")
	end)
end)

describe("MusicReplacer.lua the Pause / Resume key", function()
	local function press(harness, control)
		harness.mod[control]()
		harness:tick(0.1)
	end

	-- Returns a harness in the hub whose song is `position` seconds in when the key pauses it.
	local function paused_in_hub(position)
		local harness = in_hub()
		harness.client.position = position
		harness:tick(0.1)
		press(harness, "pause_song")
		return harness
	end

	it("stops the song playing now, keeps the game's music silent, and names the song", function()
		local harness = in_hub()
		local stops = harness.client.stops
		harness.client.position = 50
		harness:tick(0.1)

		press(harness, "pause_song")

		assert_equal(harness:playing(), nil)
		assert_equal(harness.client.stops, stops + 1)
		assert_equal(harness.engine:wwise_state("music_zone"), "None")
		assert_equal(harness:last_on_screen_message(), "<control_paused: a.mp3>")
	end)

	it("shows the paused song, where it stopped, and a paused status in the debug overlay", function()
		local harness = paused_in_hub(50)
		harness.client.position = 0

		local snapshot = harness.overlay.options.snapshot()
		assert_equal(snapshot.status, "Custom, paused")
		assert_equal(snapshot.song, "a.mp3")
		assert_equal(snapshot.position, 50)
		assert_equal(snapshot.duration, 200)
	end)

	it("shows the length the paused song was found to have, not the one Windows gives", function()
		local harness = in_hub()
		harness.client.position, harness.client.song_length = 150, 303
		harness:tick(0.1)
		press(harness, "pause_song")

		assert_equal(harness.overlay.options.snapshot().duration, 303)
	end)

	it("tells the debug overlay whether the song's length is the real one, and keeps that of a song while it is paused", function()
		for _, is_estimate in ipairs({ true, false }) do
			local harness = in_hub()
			harness.client.length_is_estimate = is_estimate
			harness:tick(0.1)
			assert_equal(harness.overlay.options.snapshot().duration_is_real, not is_estimate)

			press(harness, "pause_song")
			harness.client.length_is_estimate = not is_estimate

			assert_equal(harness.overlay.options.snapshot().duration_is_real, not is_estimate)
		end
	end)

	it("resumes the song where it stopped on the next press, fading in, and names it", function()
		local harness = paused_in_hub(50)

		press(harness, "pause_song")

		local play = harness:last_play()
		assert_equal(play.file_path, "hub/a.mp3")
		assert_equal(play.opts.start_position, 50)
		assert_equal(play.opts.fade_in, true)
		assert_equal(harness:last_on_screen_message(), "<control_resumed: a.mp3>")
		assert_equal(harness.overlay.options.snapshot().status, "Custom")
	end)

	it("stays paused through a rescan and while time passes", function()
		local harness = paused_in_hub(50)
		local plays = #harness.client.plays

		harness.mod.rescan_audio()
		harness:wait(2)

		assert_equal(harness:playing(), nil)
		assert_equal(#harness.client.plays, plays)
	end)

	it("stays paused and silent while playback does not work, and once it works again", function()
		local harness = paused_in_hub(50)
		local plays = #harness.client.plays

		harness.client.available = false
		harness:tick(0.1)
		assert_equal(harness.engine:wwise_state("music_zone"), "None")
		assert_equal(harness.overlay.options.snapshot().status, "Custom, paused")
		harness.client.available = true
		harness:tick(0.1)

		assert_equal(#harness.client.plays, plays)
		assert_equal(harness.engine:wwise_state("music_zone"), "None")
		assert_equal(harness.overlay.options.snapshot().status, "Custom, paused")
	end)

	-- The first boss to come near names the folder, so the folder changes once it is gone while another stays near.
	it("plays another override folder once the pause ends, when it applies by then, and the paused song if its own applies again", function()
		local harness = MainHarness.new({ files = {
			boss_near = { { name = "a.mp3", duration = 300 } },
			["boss_near/chaos_spawn"] = { { name = "spawn.mp3", duration = 300 } },
		} })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		local ogryn = { unit = "ogryn", breed = "chaos_plague_ogryn", distance = 60 }
		harness:bosses({ ogryn })
		harness:bosses({ ogryn, { unit = "spawn", breed = "chaos_spawn", distance = 50 } })
		harness:settle()
		assert_equal(harness:playing(), "boss_near/a.mp3")
		press(harness, "pause_song")

		harness:bosses({ { unit = "spawn", breed = "chaos_spawn", distance = 50 } })
		harness:wait(0.6)
		assert_equal(harness:playing(), nil)

		press(harness, "pause_song")
		assert_equal(harness:playing(), "boss_near/chaos_spawn/spawn.mp3")
		press(harness, "pause_song")
		harness:bosses({ ogryn })
		harness:wait(0.6)
		press(harness, "pause_song")
		assert_equal(harness:playing(), "boss_near/a.mp3")
	end)

	it("ends the pause when Next Song plays another song", function()
		local harness = paused_in_hub(50)

		press(harness, "next_song")

		assert_equal(harness:playing(), "hub/b.mp3")
		assert_equal(harness:last_play().opts.start_position, nil)
		assert_equal(harness.overlay.options.snapshot().status, "Custom")
	end)

	it("lets Previous Song go back from a song paused within its first 3 seconds", function()
		local harness = in_hub()
		press(harness, "next_song")
		harness.client.position = 1
		harness:tick(0.1)
		press(harness, "pause_song")
		harness.client.position = 0

		press(harness, "previous_song")

		assert_equal(harness:playing(), "hub/a.mp3")
	end)

	it("says no song of yours is playing while the mod is turned off", function()
		local harness = in_hub()
		harness.mod.on_disabled(false)

		press(harness, "pause_song")

		assert_equal(harness:last_on_screen_message(), "<control_no_song>")
	end)
end)

describe("MusicReplacer.lua a pause while the situation changes", function()
	local function two_songs_each()
		return {
			explore = { { name = "x.mp3", duration = 300 }, { name = "y.mp3", duration = 300 } },
			combat = { { name = "c.mp3", duration = 200 }, { name = "d.mp3", duration = 200 } },
			event = { { name = "e.mp3", duration = 200 }, { name = "f.mp3", duration = 200 } },
			menu = { { name = "m.mp3", duration = 200 }, { name = "n.mp3", duration = 200 } },
			hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 200 } },
		}
	end

	local function press(harness, control)
		harness.mod[control]()
		harness:tick(0.1)
	end

	-- Returns a harness that has settled into a mission's explore music, 42 seconds into its song.
	local function in_explore(settings, files)
		local harness = MainHarness.new({ settings = settings, files = files or two_songs_each() })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		harness.client.position = 42
		harness:tick(0.1)
		return harness
	end

	-- The same, with the pause started there.
	local function paused_in_explore(settings, files)
		local harness = in_explore(settings, files)
		press(harness, "pause_song")
		return harness
	end

	local function start_fight(harness)
		harness:fight(true)
		harness:settle()
	end

	local function end_fight(harness)
		harness:fight(false)
		harness:wait(9)
	end

	local function status(harness)
		return harness.overlay.options.snapshot().status
	end

	local function music_volume(harness)
		return math.floor(harness.engine.wwise_parameters.options_music_slider + 0.5)
	end

	local function assert_continues(harness, file_path, position)
		assert_equal(harness:playing(), file_path)
		assert_equal(harness:last_play().opts.start_position, position)
	end

	it("starts no song and shows no message as a fight, a menu, an event, and the mission's end come and go", function()
		local harness = paused_in_explore()
		local plays, shown = #harness.client.plays, #harness.on_screen_message.shown

		start_fight(harness)
		harness:state("options", "ingame_menu")
		harness:settle()
		harness:state("options", "None")
		harness:settle()
		harness:state("music_objective", "kill_event")
		harness:settle()
		harness:end_with_victory("zone_3")

		assert_equal(#harness.client.plays, plays)
		assert_equal(#harness.on_screen_message.shown, shown)
		assert_equal(music_volume(harness), 0)
	end)

	it("names the situation the player is in and what it is set to in the debug overlay, and the paused song only in its own", function()
		local harness = paused_in_explore({ source_combat = "game", source_event = "silence" })
		local function shown()
			local snapshot = harness.overlay.options.snapshot()
			return { snapshot.context, snapshot.status, snapshot.song, snapshot.folder, snapshot.position }
		end
		assert_deep_equal(shown(), { "explore", "Custom, paused", "x.mp3", "explore", 42 })

		start_fight(harness)
		assert_deep_equal(shown(), { "combat", "Vanilla, paused", nil, nil, 0 })

		harness:state("music_objective", "kill_event")
		harness:settle()
		assert_deep_equal(shown(), { "event", "Silence, paused", nil, nil, 0 })
	end)

	it("continues the paused song where it stopped once its situation is back, also with Resume Songs off or near its end", function()
		for _, case in ipairs({ { position = 42 }, { position = 42, settings = { resume_songs = false } }, { position = 295 } }) do
			local harness = in_explore(case.settings)
			harness.client.position = case.position
			press(harness, "pause_song")
			start_fight(harness)
			harness.client.position = 0
			end_fight(harness)

			press(harness, "pause_song")

			assert_continues(harness, "explore/x.mp3", case.position)
			assert_equal(harness:last_on_screen_message(), "<control_resumed: x.mp3>")
		end
	end)

	it("plays the situation the player is in now with Pause / Resume, Next Song, Previous Song, and Restart Song", function()
		for _, control in ipairs({ "pause_song", "next_song", "previous_song", "restart_song" }) do
			local harness = paused_in_explore()
			start_fight(harness)

			press(harness, control)

			assert_continues(harness, "combat/c.mp3", nil)
			assert_equal(harness:last_on_screen_message(), "<song_now_playing: c.mp3>", control)
			assert_equal(status(harness), "Custom")
		end
	end)

	it("continues the paused song by the usual rules after the pause ended in another situation", function()
		for _, case in ipairs({ { position = 42, expected = 42 }, { position = 42, settings = { resume_songs = false } }, { position = 295 } }) do
			local harness = in_explore(case.settings)
			harness.client.position = case.position
			press(harness, "pause_song")
			start_fight(harness)
			press(harness, "pause_song")

			end_fight(harness)

			assert_continues(harness, case.expected and "explore/x.mp3" or "explore/y.mp3", case.expected)
		end
	end)

	it("uses up no pick, no resume point, and no earlier song of a situation that passes by unheard", function()
		local harness = in_explore()
		press(harness, "next_song")
		start_fight(harness)
		harness.client.position = 30
		end_fight(harness)
		press(harness, "pause_song")

		start_fight(harness)
		end_fight(harness)
		press(harness, "pause_song")
		assert_equal(harness:playing(), "explore/y.mp3")

		start_fight(harness)
		assert_continues(harness, "combat/c.mp3", 30)
	end)

	it("still goes back to the song before with Previous Song after a fight passed by unheard, during the pause and after it", function()
		for _, is_resumed in ipairs({ false, true }) do
			local harness = in_explore()
			press(harness, "next_song")
			harness.client.position = 1
			press(harness, "pause_song")
			start_fight(harness)
			end_fight(harness)
			if is_resumed then
				press(harness, "pause_song")
			end

			press(harness, "previous_song")

			assert_equal(harness:last_on_screen_message(), "<control_previous_song: x.mp3>")
		end
	end)

	it("keeps no song from before a pause that began in the game's music", function()
		local harness = in_explore({ resume_songs = false, source_combat = "game" })
		start_fight(harness)

		press(harness, "pause_song")

		assert_deep_equal(kept_open(harness), {})
	end)

	it("lets go of an event's paused song once the event is over, so a new event gets a new pick", function()
		local harness = in_explore()
		harness:state("music_objective", "kill_event")
		harness:settle()
		assert_equal(harness:playing(), "event/e.mp3")
		press(harness, "pause_song")
		assert_deep_equal(kept_open(harness)["event/e.mp3"], 42)

		harness:state("music_objective", "None")
		harness:wait(20)
		assert_equal(harness.overlay.options.snapshot().context, "explore")
		assert_equal(kept_open(harness)["event/e.mp3"], nil)

		harness:state("music_objective", "kill_event")
		harness:settle()
		press(harness, "pause_song")
		assert_continues(harness, "event/f.mp3", nil)
	end)

	it("lets go of the paused song at a loading screen, and says after it that the music is paused", function()
		local harness = MainHarness.new({ files = two_songs_each() })
		harness:cold_start_to_hub()
		harness:settle()
		harness.client.position = 42
		press(harness, "pause_song")
		local plays, shown = #harness.client.plays, #harness.on_screen_message.shown
		harness:leave_hub()
		harness:wait(5)
		assert_deep_equal(kept_open(harness), {})
		assert_equal(#harness.on_screen_message.shown, shown)

		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		-- The preparation screen comes after one loading screen, and the intro after another.
		assert_equal(#harness.on_screen_message.shown, shown + 2)
		assert_equal(harness:last_on_screen_message(), "<music_paused>")
		assert_equal(harness.on_screen_message.kinds[shown + 2], "notice")
		assert_equal(#harness.client.plays, plays)
		assert_equal(status(harness), "Custom, paused")

		harness:end_with_defeat()
		harness:wait(5)
		harness:state("music_zone", "hub")
		harness:mission("hub_ship")
		harness:state("music_game_state", "mission")
		harness:wait(5)
		press(harness, "pause_song")
		assert_continues(harness, "hub/b.mp3", nil)
	end)

	it("says that the music is paused after the loading screen, also when a menu stays open as the loading starts", function()
		local harness = MainHarness.new({ files = two_songs_each() })
		harness:cold_start_to_hub()
		harness:settle()
		harness:state("options", "vendor_menu")
		harness:settle()
		harness.client.position = 42
		press(harness, "pause_song")
		local shown = #harness.on_screen_message.shown

		harness:state("music_game_state", "loading")
		harness:wait(2)
		assert_equal(#harness.on_screen_message.shown, shown)

		harness:state("options", "None")
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		assert_equal(harness:last_on_screen_message(), "<music_paused>")
		assert_equal(harness.on_screen_message.kinds[#harness.on_screen_message.shown], "notice")
		assert_deep_equal(kept_open(harness), {})
	end)

	it("resumes a song paused on a loading screen there, and says nothing after it once the pause is over", function()
		local files = two_songs_each()
		files.loading = { { name = "l.mp3", duration = 200 } }
		local harness = in_explore(nil, files)
		harness:end_with_defeat()
		harness:wait(5)
		assert_equal(harness:playing(), "loading/l.mp3")
		harness.client.position = 12
		press(harness, "pause_song")
		harness:wait(5)

		press(harness, "pause_song")
		assert_continues(harness, "loading/l.mp3", 12)

		harness:state("music_zone", "hub")
		harness:mission("hub_ship")
		harness:state("music_game_state", "mission")
		harness:wait(5)
		assert_equal(harness:playing(), "hub/b.mp3")
		assert_equal(harness:last_on_screen_message(), "<song_now_playing: b.mp3>")
	end)

	it("pauses the game's music, silence, and an empty folder too, and says what plays once the pause ends", function()
		local cases = {
			{ settings = { source_hub = "game" }, status = "Vanilla", message = "<song_now_playing: <vanilla_pick_name>>" },
			{ settings = { source_hub = "silence" }, status = "Silence", message = "<song_now_playing: <silence_pick_name>>" },
			{ files = {}, status = "Custom", ended = "Vanilla, no songs", message = "<song_now_playing: <vanilla_pick_name>>" },
		}
		for _, case in ipairs(cases) do
			local harness = in_hub(case.files, { settings = case.settings })
			press(harness, "pause_song")
			harness:tick(0.5)
			assert_equal(harness:last_on_screen_message(), "<music_paused>")
			assert_equal(status(harness), case.status .. ", paused")
			assert_equal(music_volume(harness), 0)

			press(harness, "pause_song")
			harness:tick(0.5)
			assert_equal(harness:last_on_screen_message(), case.message)
			assert_equal(status(harness), case.ended or case.status)
			assert_equal(music_volume(harness), 100)
		end
	end)

	it("plays a marker's pick on after the pause, and moves on from it with Next Song", function()
		for _, marker in ipairs({ "vanilla", "silence" }) do
			for control, expected in pairs({ pause_song = "nothing", restart_song = "nothing", next_song = "hub/a.mp3" }) do
				local harness = in_hub({ hub = { { name = marker }, { name = "a.mp3", duration = 200 } } })
				local marker_status = status(harness)
				press(harness, "pause_song")
				assert_equal(harness:last_on_screen_message(), "<music_paused>")
				assert_deep_equal(kept_open(harness), {})

				press(harness, control)

				assert_equal(harness:playing() or "nothing", expected)
				assert_equal(status(harness), expected == "nothing" and marker_status or "Custom")
				if expected == "nothing" then
					assert_equal(harness:last_on_screen_message(), "<song_now_playing: <" .. marker .. "_pick_name>>")
				end
			end
		end
	end)

	-- Forcing the states would leave the game's music silent after the pause.
	it("pauses the game's music in a situation set to Vanilla without forcing its states, and continues it once the pause ends", function()
		local harness = paused_in_explore({ source_combat = "game" })
		start_fight(harness)
		harness:state("music_combat", "normal")
		assert_equal(harness.engine:wwise_state("music_combat"), "normal")
		assert_equal(music_volume(harness), 0)
		assert_deep_equal(harness.engine.paused_ids, { true })

		press(harness, "pause_song")
		harness:tick(0.5)
		assert_equal(music_volume(harness), 100)
		assert_deep_equal(harness.engine.paused_ids, {})
	end)

	it("continues the game's music when the mod is turned off or reloaded during the pause", function()
		for _, end_mod in ipairs({ "on_disabled", "on_unload" }) do
			local harness = paused_in_explore()
			harness:wait(1)
			assert_deep_equal(harness.engine.paused_ids, { true })

			harness.engine.mod[end_mod](false)
			assert_deep_equal(harness.engine.paused_ids, {})
		end
	end)

	-- The game can start a cutscene's music a moment before the state that names the cutscene.
	it("never stops the music of a cutscene that comes during the pause, so it is there once the pause ends", function()
		local harness = paused_in_explore()
		local play_event = CLASS.WwiseWorld.trigger_resource_event
		play_event({}, "wwise/events/cinematics/play_cs03_music_116bpm")
		harness:wait(1)

		harness:state("music_game_state", "cinematic_pot")
		harness:settle()

		assert_equal(status(harness), "Vanilla, paused")
		press(harness, "pause_song")
		assert_deep_equal(harness.engine.stopped_events, {})
	end)

	it("silences the game's music for a situation with your songs before the pause ends there", function()
		local harness = paused_in_explore({ source_event = "game" })
		harness:state("music_objective", "kill_event")
		harness:settle()
		harness:state("music_combat", "normal")
		start_fight(harness)
		harness:state("music_objective", "None")
		harness:wait(20)
		assert_equal(harness.overlay.options.snapshot().context, "combat")

		assert_equal(harness.engine:wwise_state("music_combat"), "None")
	end)

	it("lets a song that Let Songs Finish waits for end after the pause, before the situation that waits takes over", function()
		local harness = in_explore({ let_songs_finish = true, combat_hold_seconds = 0 })
		start_fight(harness)
		harness:fight(false)
		harness:settle()
		assert_equal(harness.overlay.options.snapshot().after_song, "explore")

		press(harness, "pause_song")
		-- A new override folder changes nothing until the song has ended.
		harness.library.files["combat/lm_cooling"] = { { name = "cooling.mp3", duration = 200 } }
		harness:wait(5)
		press(harness, "pause_song")
		assert_continues(harness, "combat/c.mp3", 42)
		harness:finish_song(200, false)
		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("goes to the situation that waits with Next Song, and with Let Songs Finish turned off during the pause", function()
		for _, is_turned_off in ipairs({ false, true }) do
			local harness = in_explore({ let_songs_finish = true, combat_hold_seconds = 0 })
			start_fight(harness)
			harness:fight(false)
			harness:settle()
			press(harness, "pause_song")
			if is_turned_off then
				harness:set_setting("let_songs_finish", false)
				assert_equal(harness:playing(), nil)
			end

			press(harness, is_turned_off and "pause_song" or "next_song")

			assert_equal(harness:playing(), "explore/x.mp3")
		end
	end)

	it("lets the situation that waits take over when the pause starts after the audio output took its song away", function()
		for _, does_fight_return in ipairs({ true, false }) do
			local harness = in_explore({ let_songs_finish = true, combat_hold_seconds = 0 })
			start_fight(harness)
			harness:fight(false)
			harness:settle()
			assert_equal(harness.overlay.options.snapshot().after_song, "explore")
			harness.client.available, harness.client.current = false, nil
			harness:tick(0.1)

			press(harness, "pause_song")
			if does_fight_return then
				start_fight(harness)
			end
			assert_equal(harness.overlay.options.snapshot().context, does_fight_return and "combat" or "explore")
			assert_equal(harness.overlay.options.snapshot().after_song, nil)
			harness.client.available = true
			harness:wait(2)
			assert_equal(harness:playing(), nil)
			assert_equal(status(harness), "Custom, paused")

			press(harness, "pause_song")
			assert_continues(harness, does_fight_return and "combat/c.mp3" or "explore/x.mp3", 42)
		end
	end)

	it("starts nothing as settings change, and plays by the new ones once the pause ends", function()
		local harness = paused_in_explore()
		local plays = #harness.client.plays
		harness:set_setting("source_explore", "silence")
		assert_equal(status(harness), "Silence, paused")
		harness:set_setting("source_explore", "custom")
		assert_equal(status(harness), "Custom, paused")
		harness:set_setting("source_explore", "game")
		harness:tick(1)
		assert_equal(#harness.client.plays, plays)

		press(harness, "pause_song")

		assert_equal(harness:playing(), nil)
		assert_equal(status(harness), "Vanilla")
	end)

	-- With Shuffle off, Previous Song would go to the folder's other song by name.
	it("keeps the shuffle of the paused song's situation when the key changes another one's", function()
		local harness = in_explore({ shuffle_combat = "on" })
		harness.client.position = 1
		press(harness, "pause_song")
		start_fight(harness)
		press(harness, "toggle_shuffle")
		assert_equal(harness.settings.shuffle_combat, "off")
		end_fight(harness)
		press(harness, "pause_song")

		press(harness, "previous_song")

		assert_equal(harness:last_on_screen_message(), "<control_restart_song: x.mp3>")
	end)

	it("says no song of yours is playing for Remove from Rotation in another situation, and stays paused", function()
		local harness = paused_in_explore()
		press(harness, "remove_song")
		start_fight(harness)

		press(harness, "remove_song")

		assert_equal(harness:last_on_screen_message(), "<control_no_song>")
		assert_deep_equal(harness.library.removed_files, {})
		assert_equal(status(harness), "Custom, paused")
	end)

	it("plays the paused song on when Next Song or Restart Song finds its files gone", function()
		for control, message in pairs({ next_song = "<control_no_songs_left: <source_explore>>",
			restart_song = "<control_song_gone: <source_explore>, x.mp3>" }) do
			local harness = paused_in_explore()
			harness.library.files.explore = {}
			harness.mod.rescan_audio()
			harness:wait(1)

			press(harness, control)

			assert_continues(harness, "explore/x.mp3", 42)
			assert_equal(harness:last_on_screen_message(), message)
		end
	end)

	it("plays the game's music when the pause ends without an audio output, and the paused song once there is one", function()
		local harness = paused_in_explore({ resume_songs = false })
		harness.client.available = false
		harness:wait(2)
		assert_equal(status(harness), "Custom, paused")

		press(harness, "pause_song")
		assert_equal(status(harness), "Vanilla, no audio output")
		assert_equal(harness:last_on_screen_message(), "<song_now_playing: <vanilla_pick_name>>")

		harness.client.available = true
		harness:tick(0.1)
		assert_continues(harness, "explore/x.mp3", 42)
	end)

	it("ends when the mod is turned off, and the music plays once it is on again", function()
		local harness = paused_in_explore()
		start_fight(harness)
		harness.mod.on_disabled(false)
		harness:tick(0.1)
		assert_equal(music_volume(harness), 100)

		harness.mod.on_enabled(false)
		harness:state("music_zone", "zone_3")
		harness:settle()

		assert_equal(harness:playing() ~= nil, true)
		assert_equal(status(harness), "Custom")
	end)
end)

describe("MusicReplacer.lua the Key Fade Length", function()
	local function press(harness, control)
		harness.mod[control]()
		harness:tick(0.1)
	end

	it("crossfades a key's switch to another song over the Key Fade Length, 0.5 seconds by default", function()
		local harness = in_hub()

		press(harness, "next_song")
		assert_equal(harness:last_play().opts.fade_seconds, 0.5)

		harness:set_setting("key_fade_seconds", 3)
		press(harness, "previous_song")
		assert_equal(harness:last_play().opts.fade_seconds, 3)
	end)

	it("jumps to the start of the song playing now in a tenth of a second, whatever the Key Fade Length", function()
		local harness = in_hub(nil, { settings = { key_fade_seconds = 5 } })

		press(harness, "restart_song")

		assert_equal(harness:last_play().opts.fade_seconds, 0.1)
	end)

	it("switches at once with a Key Fade Length of 0, also when starting the song over", function()
		local harness = in_hub(nil, { settings = { key_fade_seconds = 0 } })

		press(harness, "restart_song")
		assert_equal(harness:last_play().opts.fade_seconds, 0)

		press(harness, "next_song")
		assert_equal(harness:last_play().opts.fade_seconds, 0)
	end)

	it("pauses and resumes over the Key Fade Length", function()
		local harness = in_hub(nil, { settings = { key_fade_seconds = 2 } })
		harness.client.position = 50
		harness:tick(0.1)

		press(harness, "pause_song")
		assert_equal(harness.client.stop_seconds, 2)

		press(harness, "pause_song")
		assert_equal(harness:last_play().opts.fade_seconds, 2)
		assert_equal(harness:last_play().opts.start_position, 50)
	end)

	it("leaves a situation change and a song's own end to the Fade Length", function()
		local harness = in_hub(nil, { settings = { key_fade_seconds = 3 } })
		assert_equal(harness:last_play().opts.fade_seconds, nil)

		harness:finish_song(200, false)

		assert_equal(harness:last_play().opts.fade_seconds, nil)
	end)
end)

describe("MusicReplacer.lua the Remove from Rotation key", function()
	local THREE_HUB_SONGS = { hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 }, { name = "c.mp3", duration = 160 } } }

	local function press(harness, control)
		harness.mod[control]()
		harness:tick(0.1)
	end

	it("counts a second press while its question still fades out, after its 0.4 s fade in and the Message Duration", function()
		local harness = in_hub(THREE_HUB_SONGS, { settings = { message_seconds = 1, message_fade_out_seconds = 1 } })

		press(harness, "remove_song")
		harness:wait(2.2)
		press(harness, "remove_song")

		assert_deep_equal(harness.library.removed_files, { "hub/a.mp3" })
	end)

	it("stops counting a second press once its question is gone", function()
		local harness = in_hub(THREE_HUB_SONGS, { settings = { message_seconds = 1, message_fade_out_seconds = 0 } })

		press(harness, "remove_song")
		harness:wait(1.4)
		press(harness, "remove_song")

		assert_deep_equal(harness.library.removed_files, {})
	end)

	it("counts a second press for as long with For Key Presses off, when no question shows", function()
		local harness = in_hub(THREE_HUB_SONGS, { settings = { key_press_messages = false, message_seconds = 1, message_fade_out_seconds = 1 } })

		press(harness, "remove_song")
		harness:wait(2.4)
		press(harness, "remove_song")
		assert_deep_equal(harness.library.removed_files, {})

		press(harness, "remove_song")
		assert_deep_equal(harness.library.removed_files, { "hub/a.mp3" })
	end)

	it("asks on the first press, naming the song, and changes nothing", function()
		local harness = in_hub(THREE_HUB_SONGS)
		local plays = #harness.client.plays

		press(harness, "remove_song")

		assert_equal(#harness.client.plays, plays)
		assert_deep_equal(harness.library.removed_files, {})
		assert_equal(harness:last_on_screen_message(), "<control_remove_confirm: <source_hub>, a.mp3>")
	end)

	it("removes the song on a second press while its question shows, and crossfades to another song over the Key Fade Length", function()
		local harness = in_hub(THREE_HUB_SONGS)

		press(harness, "remove_song")
		harness:wait(2.5)
		press(harness, "remove_song")

		assert_deep_equal(harness.library.removed_files, { "hub/a.mp3" })
		assert_deep_equal(harness.loudness.forgotten, { "hub/a.mp3" })
		assert_equal(harness:last_on_screen_message(), "<control_removed_song: <source_hub>, a.mp3>")
		local play = harness:last_play()
		assert_equal(play.file_path ~= "hub/a.mp3", true)
		assert_equal(play.opts.fade_seconds, 0.5)
		assert_equal(harness:logged("[control] hub: removed hub/a.mp3 from rotation"), true)
	end)

	it("never picks a removed song again", function()
		local harness = in_hub(THREE_HUB_SONGS)
		press(harness, "remove_song")
		press(harness, "remove_song")

		for _ = 1, 6 do
			harness:finish_song(200, false)
			assert_equal(harness:playing() ~= "hub/a.mp3", true)
		end
	end)

	it("only asks again when the second press comes once its question is gone", function()
		local harness = in_hub(THREE_HUB_SONGS)

		press(harness, "remove_song")
		harness:wait(5.4)
		press(harness, "remove_song")

		assert_deep_equal(harness.library.removed_files, {})
		assert_equal(harness:last_on_screen_message(), "<control_remove_confirm: <source_hub>, a.mp3>")
	end)

	it("asks again when the song changed between the presses", function()
		local harness = in_hub(THREE_HUB_SONGS)

		press(harness, "remove_song")
		press(harness, "next_song")
		press(harness, "remove_song")

		assert_deep_equal(harness.library.removed_files, {})
		assert_equal(harness:last_on_screen_message(), "<control_remove_confirm: <source_hub>, b.mp3>")
	end)

	it("hands the music back to the game once a folder's last song is removed", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } })

		press(harness, "remove_song")
		press(harness, "remove_song")

		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")
		assert_equal(harness:logged("[playback] hub: no file available, playing the game's music"), true)
	end)

	it("stops a folder's last song at once while a change is still settling, and the change still follows", function()
		local harness = MainHarness.new({ settings = { combat_hold_seconds = 0 }, files = {
			explore = { { name = "x.mp3", duration = 300 } },
			combat = { { name = "c.mp3", duration = 200 } },
		} })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		harness:fight(true)

		harness.mod.remove_song()
		harness.mod.remove_song()
		assert_equal(harness:playing(), nil)

		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")
	end)

	it("removes a paused song and stays paused, and the end of the pause plays another one", function()
		local harness = in_hub(THREE_HUB_SONGS)
		press(harness, "pause_song")

		press(harness, "remove_song")
		press(harness, "remove_song")
		harness:wait(5)

		assert_deep_equal(harness.library.removed_files, { "hub/a.mp3" })
		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_zone"), "None")
		assert_equal(harness:last_on_screen_message(), "<control_removed_song: <source_hub>, a.mp3>")
		assert_equal(harness.overlay.options.snapshot().status, "Custom, paused")
		assert_equal(harness.overlay.options.snapshot().song, nil)
		assert_deep_equal(harness.client.options.resumable_songs(), {})

		press(harness, "pause_song")
		assert_equal(harness:playing(), "hub/b.mp3")
		assert_equal(harness:last_on_screen_message(), "<song_now_playing: b.mp3>")
	end)

	it("stays paused after a folder's last song or a marker's pick is removed", function()
		local cases = {
			{ files = { { name = "only.mp3", duration = 200 } }, after = "nothing" },
			{ files = { { name = "vanilla" }, { name = "a.mp3", duration = 200 } }, after = "hub/a.mp3" },
		}
		for _, case in ipairs(cases) do
			local harness = in_hub({ hub = case.files })
			press(harness, "pause_song")
			press(harness, "remove_song")
			press(harness, "remove_song")
			harness:wait(5)
			assert_equal(#harness.library.removed_files, 1)
			assert_equal(harness:playing(), nil)
			assert_equal(harness.overlay.options.snapshot().paused, true)

			press(harness, "pause_song")
			assert_equal(harness:playing() or "nothing", case.after)
		end
	end)

	it("plays the situation that waited for a paused song to end once that song is removed and the pause is over", function()
		local harness = MainHarness.new({ settings = { let_songs_finish = true, combat_hold_seconds = 0 }, files = {
			explore = { { name = "x.mp3", duration = 300 } },
			combat = { { name = "c.mp3", duration = 200 }, { name = "d.mp3", duration = 200 } },
		} })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()
		harness:fight(true)
		harness:settle()
		harness:fight(false)
		harness:settle()
		assert_equal(harness.overlay.options.snapshot().after_song, "explore")

		press(harness, "pause_song")
		press(harness, "remove_song")
		press(harness, "remove_song")
		harness:wait(5)
		assert_equal(harness:playing(), nil)

		press(harness, "pause_song")
		assert_equal(harness:playing(), "explore/x.mp3")
	end)

	it("names an override folder after its situation", function()
		local harness = MainHarness.new({ files = {
			explore = { { name = "x.mp3", duration = 300 } },
			["explore/lm_cooling"] = { { name = "cooling.mp3", duration = 300 }, { name = "cooling2.mp3", duration = 300 } },
		} })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		press(harness, "remove_song")
		assert_equal(harness:last_on_screen_message(), "<control_remove_confirm: <override_folder_label: <source_explore>, lm_cooling>, cooling.mp3>")
		press(harness, "remove_song")
		assert_equal(harness:last_on_screen_message(), "<control_removed_song: <override_folder_label: <source_explore>, lm_cooling>, cooling.mp3>")
	end)

	it("keeps its message over the song the situation plays after an override folder's last song", function()
		local harness = MainHarness.new({ files = {
			explore = { { name = "x.mp3", duration = 300 } },
			["explore/lm_cooling"] = { { name = "cooling.mp3", duration = 300 } },
		} })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:settle()

		press(harness, "remove_song")
		press(harness, "remove_song")

		assert_equal(harness:playing(), "explore/x.mp3")
		assert_equal(harness:last_on_screen_message(), "<control_removed_song: <override_folder_label: <source_explore>, lm_cooling>, cooling.mp3>")
	end)

	it("says no song of yours is playing in a situation set to Vanilla", function()
		local harness = in_hub(nil, { settings = { source_hub = "game" } })

		press(harness, "remove_song")

		assert_equal(harness:last_on_screen_message(), "<control_no_song>")
	end)
end)

describe("MusicReplacer.lua the Restore Removed Songs button", function()
	it("puts every removed song back, and a situation left without songs plays again", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } })
		harness.mod.remove_song()
		harness.mod.remove_song()
		harness:tick(0.1)
		assert_equal(harness:playing(), nil)

		local shown = #harness.on_screen_message.shown

		harness.mod.restore_removed_songs()
		harness:tick(0.1)

		-- The situation plays again once the folders are listed, which names its song after the restore.
		assert_deep_equal({ unpack(harness.on_screen_message.shown, shown + 1) },
			{ "<control_restored_song>", "<song_now_playing: only.mp3>" })
		assert_equal(harness:playing(), "hub/only.mp3")
	end)

	it("says how many songs it restored when there were several", function()
		local harness = in_hub({ hub = { { name = "a.mp3", duration = 200 }, { name = "b.mp3", duration = 180 }, { name = "c.mp3", duration = 160 } } })
		for _ = 1, 2 do
			harness.mod.remove_song()
			harness.mod.remove_song()
			harness:tick(0.1)
		end

		harness.mod.restore_removed_songs()

		assert_equal(harness:last_on_screen_message(), "<control_restored_songs: 2>")
	end)

	it("says no songs are removed when there are none", function()
		local harness = in_hub()

		harness.mod.restore_removed_songs()

		assert_equal(harness:last_on_screen_message(), "<control_nothing_removed>")
		assert_equal(harness.library.rescan_requested, false)
	end)
end)

describe("MusicReplacer.lua a situation's Restore Removed Songs button", function()
	it("puts back the songs removed from its own situation only", function()
		local harness = in_hub({ hub = { { name = "only.mp3", duration = 200 } } })
		harness.mod.remove_song()
		harness.mod.remove_song()
		harness:tick(0.1)
		assert_equal(harness:playing(), nil)

		harness.mod.restore_removed_explore()
		assert_equal(harness:last_on_screen_message(), "<control_nothing_removed_in: <source_explore>>")
		assert_equal(harness.library.rescan_requested, false)

		harness.mod.restore_removed_hub()
		assert_equal(harness:last_on_screen_message(), "<control_restored_song_in: <source_hub>>")
		harness:tick(0.1)
		assert_equal(harness:playing(), "hub/only.mp3")
	end)

	it("has a button for every situation but the Meat Grinder", function()
		local harness = in_hub()

		assert_equal(type(harness.mod.restore_removed_boss_near), "function")
		assert_equal(harness.mod.restore_removed_meat_grinder, nil)
	end)
end)

describe("MusicReplacer.lua changed settings", function()
	-- DMF reports a slider that is being dragged many times a second, also while its value stays the same.
	it("follows a setting reported several times with the same value once", function()
		local harness = in_hub()
		local function lines_logged()
			local count = 0
			for _, line in ipairs(harness.lines) do
				if line:find("the song playing now plays with", 1, true) then
					count = count + 1
				end
			end
			return count
		end

		harness:set_setting("effects_hub", "a")
		harness:set_setting("effects_hub", "a")
		harness:set_setting("effects_hub", "a")
		assert_equal(lines_logged(), 1)

		harness:set_setting("effects_hub", "b")
		assert_equal(lines_logged(), 2)
	end)
end)

describe("MusicReplacer.lua turned off and on", function()
	it("lets playback try again after giving up when turned back on or when Rescan is pressed", function()
		local harness = in_hub()

		harness.mod.on_disabled(false)
		harness.mod.on_enabled(false)
		harness.mod.rescan_audio()

		assert_equal(harness.client.tries_again, 2)
	end)

	it("hands the music back to the game at once when turned off, and plays again when turned back on", function()
		local harness = in_hub()

		harness.mod.on_disabled(false)
		assert_equal(harness:playing(), nil)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")

		harness:wait(5)
		assert_equal(harness:playing(), nil)

		harness.mod.on_enabled(false)
		harness.engine:reassert_states({ "music_game_state", "music_zone", "music_combat", "music_objective" })
		harness:settle()
		assert_equal(harness:playing() ~= nil, true)
	end)

	-- The hooks miss the way into the mission, so the mod still knows the hub's zone as the game's other states are read again.
	it("leaves the zone of a level that started while it was turned off as the game set it", function()
		local harness = in_hub()
		harness.mod.on_disabled(false)

		harness.engine:set_state_unseen("music_zone", "None")
		harness.engine:set_state_unseen("music_game_state", "loading")
		harness.mod.on_game_state_changed("enter", "StateLoading")
		harness.engine:set_state_unseen("music_zone", "zone_3")
		harness.engine:set_mission("lm_cooling")
		harness.engine:set_state_unseen("music_game_state", "mission")

		harness.mod.on_enabled(false)
		harness.engine:reassert_states({ "music_game_state", "music_zone", "music_combat", "music_objective" })
		harness:settle()

		assert_equal(harness.engine:wwise_state("music_zone"), "zone_3")
	end)

	it("continues the mission's song where it was turned off", function()
		local harness = in_mission()
		local explore_song = harness:playing()
		harness.client.position = 64

		harness.mod.on_disabled(false)
		harness.mod.on_enabled(false)
		harness.engine:reassert_states({ "music_game_state", "music_zone", "music_combat", "music_objective" })
		harness:settle()

		assert_equal(harness:playing(), explore_song)
		assert_equal(harness:last_play().opts.start_position, 64)
	end)

	-- The mod looks for another override folder only while a situation plays from one.
	it("looks for no folder when it is turned back on where no situation applies", function()
		local harness = in_hub()
		harness.mod.on_disabled(false)
		harness.engine:set_state_unseen("music_zone", "None")
		harness.engine:set_state_unseen("music_game_state", "None")

		harness.mod.on_enabled(false)
		harness.engine:reassert_states({ "music_game_state", "music_zone", "music_combat", "music_objective" })
		harness:wait(1)

		assert_equal(harness:playing(), nil)
		assert_equal(harness:logged("switching from the hub folder"), false)
	end)

	it("plays nothing while it starts turned off", function()
		local harness = MainHarness.new({ files = TWO_HUB_SONGS, turned_off = true })
		harness:cold_start_to_hub()
		harness:wait(5)

		assert_equal(harness:last_play(), nil)
	end)

	it("finishes every other shutdown step on a reload when one of them fails, and logs it", function()
		local harness = in_hub()
		harness.library.shutdown = function() error("the folder watcher would not close", 0) end

		harness.mod.on_unload(false)

		assert_equal(harness.client.shut_down, true)
		assert_equal(harness.loudness.shut_down, true)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")
		assert_equal(harness:logged("[mod] shutting down the library failed: the folder watcher would not close"), true)
	end)

	it("hands the music back to the game on a mod reload, but leaves it on game exit", function()
		local harness = in_hub()
		harness.mod.on_unload(false)
		assert_equal(harness.engine:wwise_state("music_zone"), "hub")
		assert_equal(harness.client.shut_down, true)

		local exiting = in_hub()
		exiting.mod.on_unload(true)
		assert_equal(exiting.engine:wwise_state("music_zone"), "None")
	end)

	it("leaves the fonts it loaded with the game on a mod reload, since the game can still use them", function()
		local harness = in_hub()
		local released = 0
		rawset(Managers, "package", {
			load = function(_, _, _, on_loaded)
				on_loaded()
				return 1
			end,
			release = function() released = released + 1 end,
		})
		local fonts
		harness.engine.modules.on_screen_message_element = function(_, given_fonts)
			fonts = given_fonts
			return { new = function() return {} end }
		end
		harness.on_screen_message.options.create_element()
		fonts.prepare("アイドル.mp3")
		assert_equal(harness:logged("[fonts] loaded noto_sans_jp_bold for japanese song names"), true)

		harness.mod.on_unload(false)

		assert_equal(released, 0)
	end)
end)

-- Each spec goes through the game's method that the mod hooks, or through the mod's own update, with the real hits.lua.
describe("MusicReplacer.lua combat triggers", function()
	local DODGE_SOUND = "wwise/events/player/play_player_dodge_melee_success"

	-- Runs `body(units)` in a level with you at x = 0 and an enemy at x = 12, which holds you when `is_held`.
	-- It removes the globals it adds even when `body` fails, since the fake engine does not reset them.
	local function in_level(is_held, body)
		local units = { you = { x = 0 }, enemy = { x = 12 } }
		local you = { player_unit = units.you }
		local disabled_state = { is_disabled = is_held, disabling_unit = is_held and units.enemy or nil, disabling_type = is_held and "netted" or "none" }
		local side_system = {
			is_ally = function() return false end,
			is_enemy = function(_, _, unit) return unit == units.enemy end,
		}
		rawset(Managers.state, "extension", {
			has_system = function(_, name) return name == "side_system" end,
			system = function() return side_system end,
		})
		rawset(Managers, "player", {
			local_player = function() return you end,
			players = function() return { you } end,
		})
		local globals = {
			ScriptUnit = {
				has_extension = function() return { read_component = function() return disabled_state end } end,
			},
			Unit = {
				world_position = function(unit) return unit.x end,
				alive = function() return true end,
			},
			Vector3 = { distance = function(a, b) return math.abs(a - b) end },
		}
		for name, global in pairs(globals) do
			rawset(_G, name, global)
		end

		local ok, err = pcall(body, units)
		for name in pairs(globals) do
			rawset(_G, name, nil)
		end
		if not ok then
			error(err, 0)
		end
	end

	-- What plays once `trigger(units)` has run in a mission with `settings` and the music has settled.
	local function playing_after(settings, trigger)
		local harness = in_mission(settings)
		in_level(false, trigger)
		harness:settle()
		return harness:playing()
	end

	-- The game's attack report: the damage profile, who was hit, who hit, four fields the mod does not read, the result, and the attack type.
	local function report_attack(attacked_unit, attacking_unit, attack_type)
		CLASS.AttackReportManager.add_attack_result({}, { name = "default" }, attacked_unit, attacking_unit, nil, nil, nil, 10, "damaged", attack_type)
	end

	it("starts combat when an enemy hits you, and not when you hit an enemy", function()
		local hit_by_enemy = playing_after({ combat_hits = "both" }, function(units) report_attack(units.you, units.enemy, "melee") end)
		local hit_on_enemy = playing_after({ combat_hits = "both" }, function(units) report_attack(units.enemy, units.you, "melee") end)

		assert_equal(hit_by_enemy, "combat/c.mp3")
		assert_equal(hit_on_enemy, "explore/x.mp3")
	end)

	it("starts combat only for the kind of hit chosen in Hits Start Combat", function()
		local settings = { combat_hits = "melee" }
		local melee = playing_after(settings, function(units) report_attack(units.you, units.enemy, "melee") end)
		local ranged = playing_after(settings, function(units) report_attack(units.you, units.enemy, "ranged") end)

		assert_equal(melee, "combat/c.mp3")
		assert_equal(ranged, "explore/x.mp3")
	end)

	it("starts combat when you dodge an enemy's attack", function()
		local function dodge(units)
			CLASS.PlayerUnitFxExtension.trigger_exclusive_wwise_event({ _unit = units.you }, DODGE_SOUND)
		end

		assert_equal(playing_after({ combat_dodges = true }, dodge), "combat/c.mp3")
	end)

	it("starts combat when your suppression rises, on the server and on a player's machine, and not when it falls", function()
		local settings = { combat_suppression = true }
		local on_server = playing_after(settings, function(units)
			CLASS.PlayerSuppressionExtension.add_suppression({ _unit = units.you, _num_suppression_hits = 2 }, 1)
		end)
		local on_player_machine = playing_after(settings, function(units)
			CLASS.PlayerSuppressionExtension.rpc_player_suppressed({ _unit = units.you, _num_suppression_hits = 2 }, 1, 1, 3)
		end)
		local falling = playing_after(settings, function(units)
			CLASS.PlayerSuppressionExtension.rpc_player_suppressed({ _unit = units.you, _num_suppression_hits = 5 }, 1, 1, 4)
		end)

		assert_equal(on_server, "combat/c.mp3")
		assert_equal(on_player_machine, "combat/c.mp3")
		assert_equal(falling, "explore/x.mp3")
	end)

	it("leaves the game's own call alone when the game no longer keeps its suppression count where the mod reads it", function()
		local playing = playing_after({ combat_suppression = true }, function(units)
			CLASS.PlayerSuppressionExtension.rpc_player_suppressed({ _unit = units.you }, 1, 1, nil)
		end)

		assert_equal(playing, "explore/x.mp3")
	end)

	it("starts no combat by hits, dodges, or suppression while their settings are off, as they are by default", function()
		local playing = playing_after(nil, function(units)
			report_attack(units.you, units.enemy, "melee")
			CLASS.PlayerUnitFxExtension.trigger_exclusive_wwise_event({ _unit = units.you }, DODGE_SOUND)
			CLASS.PlayerSuppressionExtension.add_suppression({ _unit = units.you, _num_suppression_hits = 2 }, 1)
		end)

		assert_equal(playing, "explore/x.mp3")
	end)

	it("plays combat while an enemy holds you, and ends it once there is nothing to read", function()
		local harness = in_mission({ combat_disables = true, combat_hold_seconds = 0 })
		in_level(true, function() harness:fight(false) end)
		harness:settle()
		assert_equal(harness:playing(), "combat/c.mp3")

		harness.enemy_read.enemies = false
		harness:tick(0)
		harness:settle()
		assert_equal(harness:playing():match("^explore/"), "explore/")
	end)
end)

describe("MusicReplacer.lua hordes", function()
	local SOUNDS = "wwise/events/minions/"

	it("plays Horde under Enemies Near for enough enemies of one horde, by the sound the game starts for their group", function()
		local harness = in_mission({ horde_follows = "near", horde_enemies = 3 })
		harness.library.files.horde = { { name = "h.mp3", duration = 200 } }
		CLASS.GroupSystem.start_group_sfx({}, 7, SOUNDS .. "play_horde_group_sfx_poxwalkers")

		local enemy_of_horde = { distance = 9, targets_you = false, group = 7 }
		harness.enemy_read.enemies = { enemy_of_horde, enemy_of_horde, enemy_of_horde }
		harness:tick(0)
		harness:settle()

		assert_equal(harness:playing(), "horde/h.mp3")
	end)

	it("counts the seconds since the horn", function()
		local harness = in_mission()
		CLASS.WwiseWorld.trigger_resource_event({}, SOUNDS .. "play_signal_horde_poxwalkers_2d")

		harness:tick(2)

		assert_equal(harness.overlay.options.snapshot().horn.seconds_ago, 2)
	end)

	it("tells the overlay the hordes after the team, by the sound the game starts for each group, and the last horde horn", function()
		local harness = in_mission()

		CLASS.WwiseWorld.trigger_resource_event({}, SOUNDS .. "play_signal_horde_poxwalkers_2d")
		CLASS.GroupSystem.start_group_sfx({}, 7, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		harness.enemy_read.enemies = {
			{ distance = 15, targets_you = true, group = 7 },
			{ distance = 9, targets_you = false, group = 7 },
			{ distance = 4, targets_you = true },
		}
		harness:tick(0)

		local snapshot = harness.overlay.options.snapshot()
		assert_deep_equal(snapshot.hordes_near, { { kind = "horde", count = 2, after_you = 1, nearest = 9 } })
		assert_equal(snapshot.horn.kind, "warning")
	end)

	it("clears a horde's horn once the game removes its last group, and the horn of an event's horde once the event ends", function()
		local harness = in_mission()
		CLASS.WwiseWorld.trigger_resource_event({}, SOUNDS .. "play_signal_horde_poxwalkers_3d")
		CLASS.GroupSystem.start_group_sfx({}, 7, SOUNDS .. "play_horde_group_sfx_poxwalkers")

		CLASS.GroupSystem._remove_group({}, 7)
		assert_equal(harness.overlay.options.snapshot().horn, nil)

		harness:state("music_objective", "kill_event")
		CLASS.WwiseWorld.trigger_resource_event({}, SOUNDS .. "play_mid_event_horde_signal")
		assert_equal(harness.overlay.options.snapshot().horn.kind, "event")
		harness:state("music_objective", "None")
		assert_equal(harness.overlay.options.snapshot().horn, nil)
	end)

	it("forgets the groups and the horn once the level's group system goes, and shows no hordes where there is nothing to read", function()
		local harness = in_mission()
		CLASS.WwiseWorld.trigger_resource_event({}, SOUNDS .. "play_signal_horde_poxwalkers_2d")
		CLASS.GroupSystem.start_group_sfx({}, 7, SOUNDS .. "play_horde_group_sfx_poxwalkers")

		CLASS.GroupSystem.destroy({})
		harness.enemy_read.enemies = { { distance = 9, targets_you = false, group = 7 } }
		harness:tick(0)
		local snapshot = harness.overlay.options.snapshot()
		assert_deep_equal(snapshot.hordes_near, {})
		assert_equal(snapshot.horn, nil)

		harness.enemy_read.enemies = false
		harness:tick(0)
		assert_equal(harness.overlay.options.snapshot().hordes_near, nil)
	end)

	-- The level can end while the mod is off, and the next one numbers its groups from the start again.
	it("forgets the groups and the horn when turned off, so another level's group with the same ID is no horde", function()
		local harness = in_mission()
		CLASS.WwiseWorld.trigger_resource_event({}, SOUNDS .. "play_signal_horde_poxwalkers_2d")
		CLASS.GroupSystem.start_group_sfx({}, 7, SOUNDS .. "play_horde_group_sfx_poxwalkers")

		harness.mod.on_disabled(false)
		harness.mod.on_enabled(false)
		harness.enemy_read.enemies = { { distance = 9, targets_you = false, group = 7 } }
		harness:tick(0)

		local snapshot = harness.overlay.options.snapshot()
		assert_deep_equal(snapshot.hordes_near, {})
		assert_equal(snapshot.horn, nil)
	end)
end)

describe("MusicReplacer.lua folder-names.txt", function()
	it("writes the list at the first launch after an install that left out the empty audio folder", function()
		local audio_files = {}
		in_hub(nil, { audio_files = audio_files, without_audio_folder = true })

		assert_equal(audio_files["folder-names.txt"]:find("\n  expeditions +Expeditions\n  havoc +Havoc\n") ~= nil, true)
	end)
end)

describe("MusicReplacer.lua settings.txt at launch", function()
	-- The lines of `text` that hold a setting, by setting id.
	local function settings_lines(text)
		local lines = {}
		for line in text:gmatch("[^\n]+") do
			local setting_id = line:match("^([%w_]+) = ")
			if setting_id then
				lines[setting_id] = line
			end
		end
		return lines
	end

	it("writes settings.txt from the mod options when there is none, so the setup keeps its settings", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { shuffle = false, custom_music_volume = 70 }, audio_files = audio_files })

		local lines = settings_lines(audio_files["settings.txt"])
		assert_equal(lines.shuffle, "shuffle = false")
		assert_equal(lines.custom_music_volume, "custom_music_volume = 70")
		assert_equal(lines.next_song_keybind, nil)
		assert_equal(lines.diagnostic_mode, nil)
		assert_equal(harness.settings.shuffle, false)
		assert_equal(harness:logged("[settings] wrote settings.txt from the mod options"), true)
	end)

	it("writes settings.txt at the first launch after an install that left out the empty audio folder", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { shuffle = false }, audio_files = audio_files, without_audio_folder = true })

		assert_equal(harness:logged("[settings] could not write settings.txt"), false)
		assert_equal(settings_lines(audio_files["settings.txt"]).shuffle, "shuffle = false")
	end)

	it("applies settings.txt to the mod options before anything reads them", function()
		local audio_files = { ["settings.txt"] = "custom_music_volume = 40\nshuffle = false\n" }
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 }, audio_files = audio_files })

		assert_equal(harness.settings.custom_music_volume, 40)
		assert_equal(harness.settings.shuffle, false)
		assert_equal(harness.client.volume, 0.4)
		assert_equal(harness:logged("[settings] settings.txt changed 2 setting(s)"), true)
	end)

	it("writes settings.txt again with every setting it holds, and leaves out a line it could not read", function()
		local audio_files = { ["settings.txt"] = "# my setup\ncustom_music_volume = 40\nshuffle = maybe\n" }
		local harness = in_hub(nil, { settings = { shuffle = false }, audio_files = audio_files })

		local lines = settings_lines(audio_files["settings.txt"])
		assert_equal(lines.custom_music_volume, "custom_music_volume = 40")
		assert_equal(lines.shuffle, "shuffle = false")
		assert_equal(lines.fade_seconds, "fade_seconds = 2")
		assert_equal(harness.settings.shuffle, false)
		assert_equal(audio_files["settings.txt"]:find("# my setup", 1, true), nil)
	end)

	it("logs no change when settings.txt matches the mod options", function()
		local audio_files = { ["settings.txt"] = "custom_music_volume = 80\n" }
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 }, audio_files = audio_files })

		assert_equal(harness:logged("[settings] settings.txt changed"), false)
	end)
end)

describe("MusicReplacer.lua settings.txt in game", function()
	local function setting_line(text, setting_id)
		for line in text:gmatch("[^\n]+") do
			if line:match("^([%w_]+) = ") == setting_id then
				return line
			end
		end
		return nil
	end

	it("writes settings.txt when a setting it holds changes in the mod options", function()
		local audio_files = {}
		local harness = in_hub(nil, { audio_files = audio_files })

		harness:set_setting("custom_music_volume", 55)

		assert_equal(setting_line(audio_files["settings.txt"], "custom_music_volume"), "custom_music_volume = 55")
	end)

	it("writes settings.txt when a key changes a setting it holds", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 }, audio_files = audio_files })

		harness.mod.raise_volume()

		assert_equal(setting_line(audio_files["settings.txt"], "custom_music_volume"), "custom_music_volume = 85")
	end)

	it("leaves settings.txt as it is when a setting it does not hold changes", function()
		local audio_files = {}
		local harness = in_hub(nil, { audio_files = audio_files })
		audio_files["settings.txt"] = "untouched"

		harness:set_setting("diagnostic_mode", true)

		assert_equal(audio_files["settings.txt"], "untouched")
	end)

	it("applies a player's edits to settings.txt on Rescan Audio Folders, and the mod follows them at once", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 }, audio_files = audio_files })
		audio_files["settings.txt"] = audio_files["settings.txt"]:gsub("custom_music_volume = 80", "custom_music_volume = 30")

		harness.mod.rescan_audio()

		assert_equal(harness.settings.custom_music_volume, 30)
		assert_equal(harness.client.volume, 0.3)
		assert_equal(setting_line(audio_files["settings.txt"], "custom_music_volume"), "custom_music_volume = 30")
		assert_equal(harness:logged("[settings] settings.txt changed 1 setting(s)"), true)
	end)

	it("writes settings.txt again on Rescan Audio Folders after a player deleted it", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { shuffle = false }, audio_files = audio_files })
		audio_files["settings.txt"] = nil

		harness.mod.rescan_audio()

		assert_equal(setting_line(audio_files["settings.txt"], "shuffle"), "shuffle = false")
	end)

	-- How many times the mod has shown the message about changes settings.txt lacks.
	local function unsaved_messages(harness)
		local count = 0
		for _, text in ipairs(harness.on_screen_message.shown) do
			if text == "<error_settings_unsaved>" then
				count = count + 1
			end
		end
		return count
	end

	it("says once that settings.txt lacks the latest changes while it cannot be written, and logs why", function()
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 }, audio_files = {} })
		harness.read_only_files["settings.txt"] = true

		harness:set_setting("custom_music_volume", 70)
		harness:set_setting("custom_music_volume", 60)

		assert_equal(unsaved_messages(harness), 1)
		assert_equal(harness.on_screen_message.kinds[#harness.on_screen_message.kinds], "error")
		assert_equal(harness:logged("[settings] could not write settings.txt: access denied"), true)
		assert_equal(harness.client.volume, 0.6)
	end)

	it("says it again for a later change once settings.txt was written in between", function()
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 }, audio_files = {} })
		harness.read_only_files["settings.txt"] = true
		harness:set_setting("custom_music_volume", 70)
		harness.read_only_files["settings.txt"] = nil
		harness:set_setting("custom_music_volume", 60)
		harness.read_only_files["settings.txt"] = true

		harness:set_setting("custom_music_volume", 50)

		assert_equal(unsaved_messages(harness), 2)
	end)

	it("says nothing when settings.txt cannot be written but lacks no change", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 }, audio_files = audio_files })
		harness.read_only_files["settings.txt"] = true

		-- Rescan Audio Folders applies a player's edit, which the file already holds.
		audio_files["settings.txt"] = audio_files["settings.txt"]:gsub("custom_music_volume = 80", "custom_music_volume = 30")
		harness.mod.rescan_audio()
		assert_equal(harness.settings.custom_music_volume, 30)
		assert_equal(unsaved_messages(harness), 0)

		-- Without the file, the mod options keep the change.
		audio_files["settings.txt"] = nil
		harness:set_setting("custom_music_volume", 70)
		assert_equal(unsaved_messages(harness), 0)
	end)

	-- Starts the game again with the same saved settings and audio folder, where settings.txt can be written unless `is_read_only`.
	local function launch_again(harness, is_read_only)
		return in_hub(nil, { settings = harness.settings, audio_files = harness.audio_files,
			read_only_files = { ["settings.txt"] = is_read_only } })
	end

	it("keeps a change settings.txt could not take through Rescan Audio Folders and several launches, and writes it once it can", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { custom_music_volume = 80, shuffle = true }, audio_files = audio_files })
		harness.read_only_files["settings.txt"] = true
		harness:set_setting("custom_music_volume", 70)
		harness.mod.rescan_audio()
		assert_equal(harness.settings.custom_music_volume, 70)

		-- A second failure, at the next launch, keeps the first change and the new one.
		harness = launch_again(harness, true)
		assert_equal(harness.settings.custom_music_volume, 70)
		assert_equal(harness:logged("[settings] settings.txt lacks changes from when it could not be written"), true)
		assert_equal(harness:logged("[settings] wrote settings.txt again"), false)
		harness:set_setting("shuffle", false)
		harness = launch_again(harness, true)
		assert_equal(harness.settings.custom_music_volume, 70)
		assert_equal(harness.settings.shuffle, false)
		assert_equal(setting_line(audio_files["settings.txt"], "custom_music_volume"), "custom_music_volume = 80")

		harness = launch_again(harness, false)
		assert_equal(harness.settings.custom_music_volume, 70)
		assert_equal(setting_line(audio_files["settings.txt"], "custom_music_volume"), "custom_music_volume = 70")
		assert_equal(setting_line(audio_files["settings.txt"], "shuffle"), "shuffle = false")
		assert_equal(harness.settings.outdated_settings_file, nil)
		assert_equal(harness:logged("[settings] wrote settings.txt again, with the changes it lacked"), true)
	end)

	it("applies a settings.txt that changed after it could not be written, such as one from another setup", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 }, audio_files = audio_files })
		harness.read_only_files["settings.txt"] = true
		harness:set_setting("custom_music_volume", 70)
		audio_files["settings.txt"] = "custom_music_volume = 30\n"

		harness = launch_again(harness, false)

		assert_equal(harness.settings.custom_music_volume, 30)
	end)

	it("applies an edit made before the write that failed, since the file is not the one the mod knew", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { custom_music_volume = 80, shuffle = true }, audio_files = audio_files })
		audio_files["settings.txt"] = audio_files["settings.txt"]:gsub("custom_music_volume = 80", "custom_music_volume = 30")
		harness.read_only_files["settings.txt"] = true
		harness:set_setting("shuffle", false)

		harness = launch_again(harness, false)

		assert_equal(harness.settings.custom_music_volume, 30)
	end)

	it("applies an edit again after a failed write was followed by one that worked", function()
		local audio_files = {}
		local harness = in_hub(nil, { settings = { custom_music_volume = 80 }, audio_files = audio_files })
		local first_text = audio_files["settings.txt"]
		harness.read_only_files["settings.txt"] = true
		harness:set_setting("custom_music_volume", 70)
		harness.read_only_files["settings.txt"] = nil
		harness:set_setting("custom_music_volume", 60)
		-- The player puts the first version of the file back, which is no longer marked as outdated.
		audio_files["settings.txt"] = first_text

		harness = launch_again(harness, false)

		assert_equal(harness.settings.custom_music_volume, 80)
	end)

	it("writes the decoder's log lines with Detailed Logging off too", function()
		local harness = MainHarness.new()

		harness.decoder.log("[decoder] a line")

		assert_equal(harness.lines[#harness.lines], "[decoder] a line")
		assert_equal(harness.detail_lines[#harness.detail_lines] == "[decoder] a line", false)
	end)
end)
