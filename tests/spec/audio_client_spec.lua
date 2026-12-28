-- Pins audio_client.lua against a fake player.lua: crossfades, sliders, endings, failed files, and recovery.

local FakeEngine = require("tests.helpers.fake_engine")

-- A fake stream. A fade completes once updates have covered its length.
local function new_stream(path, opts)
	local stream = {
		path = path,
		opts = opts,
		fade = opts.fade or 1,
		gains = { opts.gain },
		fades = {},
		ramp_left = 0,
		current_position = opts.start_position or 0,
		is_ended = false,
		failed = nil,
		destroyed = false,
		paused = false,
		duration = 200,
		duration_is_real = true,
		effects = opts.effects,
		current_speed = opts.speed or 1,
		queued = 0,
		end_is_queued = false,
		is_counting = false,
	}

	function stream.set_effects(self, setup) self.effects = setup end
	function stream.set_speed(self, speed) self.current_speed = speed end
	function stream.speed(self) return self.current_speed end
	function stream.pause(self) self.paused = true end
	-- `refused_voices` is how many voices XAudio2 refuses the stream once it is detached.
	function stream.detach(self)
		self.detached, self.paused, self.failed, self.fade, self.ramp_left, self.effects = true, true, nil, 0, 0, nil
	end
	function stream.resume(self)
		if self.detached and (self.refused_voices or 0) > 0 then
			self.refused_voices = self.refused_voices - 1
			return false, "creating a voice failed", true
		end
		self.detached, self.paused = false, false
		return true
	end

	function stream.fade_to(self, target, seconds)
		self.fades[#self.fades + 1] = { target, seconds }
		self.fade_before = self.fade
		self.fade = target
		self.ramp_left = seconds
	end
	function stream.fading(self) return self.ramp_left > 0 end
	-- A fade reports the level it started from until it is over, which is enough to tell its direction.
	function stream.fade_state(self)
		if self.ramp_left > 0 then
			return self.fade_before, self.fade, self.ramp_left
		end
		return self.fade, nil, 0
	end
	function stream.set_gain(self, gain) self.gains[#self.gains + 1] = gain end
	function stream.update(self, dt) self.ramp_left = math.max(0, self.ramp_left - dt) end
	function stream.position(self) return self.current_position end
	function stream.ended(self) return self.is_ended end
	-- `queued` is how many seconds of the song are decoded ahead, and `end_is_queued` tells whether they reach its real end.
	function stream.queued_seconds(self) return self.queued, self.end_is_queued end
	-- `real_seconds_left` is nil while the stream does not know its real end.
	function stream.seconds_to_next_pass(self) return self.real_seconds_left end
	function stream.failure(self) return self.failed end
	function stream.file_failure(self) return self.file_failed end
	function stream.destroy(self) self.destroyed = true end
	-- `finishing` stands for a stream that queued its file's last buffer, which can no longer loop.
	function stream.set_loop(self, on)
		if on and self.finishing then
			return false
		end
		self.loop = on
		return true
	end

	return stream
end

-- Returns a loaded audio_client.lua, the fake player, the streams it opened, the fake sliders, and the logged lines.
-- `levels` maps a file path to its own measured level.
-- Any other path is not measured and plays at level 1.
local function load_client(levels)
	local sliders = { option_master_slider = 80, options_music_slider = 50 }
	local engine = FakeEngine.new({ user_settings = sliders })
	local AudioClient = engine:load("modules/playback/audio_client")
	local streams = {}
	local lines = {}
	-- `output` is false while Windows has no audio output. Like XAudio2, a failed start stays failed until reset.
	-- `engine_failure_reason` is a failure left behind by a stream.
	-- `refuse` maps a path to why it cannot be opened, and `refuse_voice` maps a path to how many voices XAudio2 refuses it.
	-- `refusal_failure`, when set, is the engine failure a refused voice records, as a dead engine's error code does.
	-- `refuse_position` maps a path on disk to the position from which Windows refuses to open it, so the song starts over.
	-- `durations` maps a path on disk to the length its decoder finds, which is 200 seconds for any other.
	-- `resumable` lists the songs the mod can still resume, each with a file_path and a position.
	local player = { resumable = {}, resets = 0, refuse = {}, refuse_voice = {}, refuse_position = {}, durations = {}, output = true, start_failed = false, engine_failure_reason = nil }

	function player.available()
		if not player.start_failed and not player.output then
			player.start_failed = true
		end
		return not player.start_failed
	end
	function player.can_retry() return player.start_failed end
	function player.error() return player.start_failed and "creating the output failed" or nil end
	function player.engine_failure() return player.engine_failure_reason end
	function player.open(path, opts)
		if player.refuse[path] then
			return nil, player.refuse[path]
		end
		if (player.refuse_voice[path] or 0) > 0 then
			player.refuse_voice[path] = player.refuse_voice[path] - 1
			player.engine_failure_reason = player.engine_failure_reason or player.refusal_failure
			return nil, "creating a voice failed", true
		end
		local stream = new_stream(path, opts)
		stream.duration = player.durations[path] or stream.duration
		if player.refuse_position[path] and stream.current_position >= player.refuse_position[path] then
			stream.refused_position = stream.current_position
			stream.current_position = 0
		end
		streams[#streams + 1] = stream
		return stream
	end
	function player.reset()
		player.resets = player.resets + 1
		player.start_failed = false
		player.engine_failure_reason = nil
	end
	function player.pool_bytes() return 0 end
	-- `effects_unavailable` is why the effects could not be made.
	-- `reverb`, `eq`, and `echo` keep the last profile and parameters of each set.
	function player.effects_error() return player.effects_unavailable end
	function player.set_reverb(profile, parameters) player.reverb = { profile, parameters } end
	function player.set_eq(profile, parameters) player.eq = { profile, parameters } end
	function player.set_echo(profile, parameters) player.echo = { profile, parameters } end
	-- `idle_time` adds up the time the client passed on for freeing idle effects voices.
	player.idle_time = 0
	function player.free_idle_effects(dt) player.idle_time = player.idle_time + dt end
	function player.last_open_ms() return player.open_ms or 0 end
	function player.slowest_fill_ms() return 0 end

	AudioClient.init(function(line) lines[#lines + 1] = line end, {
		player = player,
		disk_path = function(file_path) return "audio/" .. file_path end,
		level_of = function(file_path) return levels and levels[file_path] or 1 end,
		is_measured = function(file_path) return levels ~= nil and levels[file_path] ~= nil end,
		resumable_songs = function() return player.resumable end,
	})

	return AudioClient, player, streams, sliders, lines
end

describe("audio_client.lua", function()
	it("opens the file on disk at the sliders' gain and fades it in", function()
		local AudioClient, _, streams = load_client()

		AudioClient.play("hub/a.mp3", { fade_in = true, start_position = 30 })

		assert_equal(streams[1].path, "audio/hub/a.mp3")
		assert_equal(streams[1].opts.gain, 0.4)
		assert_equal(streams[1].opts.fade, 0)
		assert_equal(streams[1].opts.start_position, 30)
		assert_deep_equal(streams[1].fades, { { 1, 2 } })
		assert_equal(AudioClient.is_playing(), true)
	end)

	it("crossfades a real switch, and parks the outgoing song once it has faded for as long as it can resume", function()
		local AudioClient, player, streams = load_client()
		player.resumable = { { file_path = "explore/a.mp3", position = 0 } }
		AudioClient.play("explore/a.mp3", { fade_in = true })

		AudioClient.play("combat/b.mp3", { fade_in = true })

		assert_deep_equal(streams[1].fades[#streams[1].fades], { 0, 2 })
		assert_deep_equal(streams[2].fades, { { 1, 2 } })

		AudioClient.update(1)
		assert_equal(streams[1].paused, false)

		AudioClient.update(1.1)
		assert_equal(streams[1].paused, true)

		AudioClient.update(3600)
		assert_equal(streams[1].destroyed, false)

		player.resumable = {}
		AudioClient.update(0.1)
		assert_equal(streams[1].destroyed, true)
		assert_equal(streams[2].destroyed, false)
	end)

	it("frees a song that cannot resume once it has faded out, and not before", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.play("combat/b.mp3", { fade_in = true })

		AudioClient.update(1)
		assert_equal(streams[1].destroyed, false)
		AudioClient.update(1.1)
		assert_equal(streams[1].destroyed, true)
	end)

	it("takes a parked song off its effects, which would run on for nothing, and puts it through its situation's own when it resumes", function()
		local AudioClient, player, streams = load_client()
		player.resumable = { { file_path = "explore/a.mp3", position = 0 } }
		AudioClient.play("explore/a.mp3", { fade_in = true, effects = "2/reverb" })
		AudioClient.play("combat/b.mp3", { fade_in = true })
		AudioClient.update(1)
		assert_equal(streams[1].effects, "2/reverb")
		AudioClient.update(1.1)
		assert_equal(streams[1].effects, nil)

		player.resumable = {}
		AudioClient.play("explore/a.mp3", { fade_in = true, start_position = 0, effects = "2/eq" })
		assert_equal(streams[1].effects, "2/eq")
	end)

	it("continues a parked song where it faded out when the mod resumes it", function()
		local AudioClient, player, streams, _, lines = load_client()
		player.resumable = { { file_path = "explore/a.mp3", position = 93 } }
		AudioClient.play("explore/a.mp3", { fade_in = true })
		streams[1].current_position = 93
		AudioClient.play("combat/b.mp3", { fade_in = true })
		AudioClient.update(2.1)
		streams[1].current_position = 95

		player.resumable = {}
		AudioClient.play("explore/a.mp3", { fade_in = true, start_position = 93 })

		assert_equal(#streams, 2)
		assert_equal(streams[1].paused, false)
		assert_deep_equal(streams[1].fades[#streams[1].fades], { 1, 2 })
		assert_deep_equal(streams[2].fades[#streams[2].fades], { 0, 2 })
		assert_equal(AudioClient.position(), 95)
		assert_equal(lines[#lines], "[player] continuing explore/a.mp3 from 95.0s, where it stopped")
	end)

	it("continues the copy of a song that stopped where it resumes, and frees one it was started over from", function()
		local AudioClient, player, streams, _, lines = load_client()
		AudioClient.play("loading/a.mp3", { fade_in = true, loop = true })
		streams[1].current_position = 23
		AudioClient.play("loading/a.mp3", { fade_in = true, fade_seconds = 0.1, loop = true })
		streams[2].current_position = 2.5
		AudioClient.stop(0.5)
		player.resumable = { { file_path = "loading/a.mp3", position = 2.5 } }
		AudioClient.update(0.6)
		assert_equal(streams[1].destroyed, true)
		assert_equal(streams[2].paused, true)

		player.resumable = {}
		AudioClient.play("loading/a.mp3", { fade_in = true, loop = true, start_position = 2.5 })

		assert_equal(#streams, 2)
		assert_equal(AudioClient.position(), 2.5)
		assert_equal(lines[#lines], "[player] continuing loading/a.mp3 from 2.5s, where it stopped")
	end)

	it("keeps two copies of a file apart that two situations stopped at different places", function()
		local AudioClient, player, streams = load_client()
		player.resumable = { { file_path = "boss/a.mp3", position = 80 }, { file_path = "boss/a.mp3", position = 15 } }
		AudioClient.play("boss/a.mp3", { fade_in = true })
		streams[1].current_position = 80
		AudioClient.play("horde/b.mp3", { fade_in = true })
		AudioClient.play("boss/a.mp3", { fade_in = true })
		streams[3].current_position = 15
		AudioClient.play("event/c.mp3", { fade_in = true })
		AudioClient.update(2.1)

		table.remove(player.resumable, 1)
		AudioClient.play("boss/a.mp3", { fade_in = true, start_position = 80 })
		assert_equal(streams[1].paused, false)
		assert_equal(streams[3].paused, true)

		player.resumable = {}
		AudioClient.play("boss/a.mp3", { fade_in = true, start_position = 15 })
		assert_equal(streams[3].paused, false)
		assert_equal(#streams, 4)
	end)

	it("continues a song in the stream it was parked in under another folder's path, while other situations still share it", function()
		local AudioClient, player, streams = load_client()
		player.resumable = { { file_path = "combat/a.mp3", position = 50 } }
		AudioClient.play("combat/a.mp3", { fade_in = true, loop = true })
		streams[1].current_position = 50
		streams[1].real_seconds_left = 53
		AudioClient.play("horde/h.mp3", { fade_in = true })
		AudioClient.update(2.1)
		assert_equal(AudioClient.seconds_left_on_resume("combat/a.mp3", 50, 212), 53)

		player.resumable = {}
		AudioClient.play("explore/a.mp3", { fade_in = true, loop = true, start_position = 50, parked_path = "combat/a.mp3" })

		assert_equal(#streams, 2)
		assert_equal(streams[1].paused, false)
		assert_equal(AudioClient.position(), 50)
	end)

	it("tells what is left of a looping song by its real end while it is open, and by the library's length once it is not", function()
		local AudioClient, player, streams = load_client()
		player.resumable = { { file_path = "explore/a.mp3", position = 250 } }
		AudioClient.play("explore/a.mp3", { fade_in = true, loop = true })
		streams[1].current_position = 250
		AudioClient.play("combat/b.mp3", { fade_in = true })
		AudioClient.update(2.1)

		player.resumable = {}
		assert_equal(AudioClient.seconds_left_on_resume("explore/a.mp3", 250, 212), nil)
		streams[1].real_seconds_left = 53
		assert_equal(AudioClient.seconds_left_on_resume("explore/a.mp3", 250, 212), 53)

		AudioClient.update(0.1)
		assert_equal(streams[1].destroyed, true)
		assert_equal(AudioClient.seconds_left_on_resume("explore/a.mp3", 200, 212), 12)
		assert_equal(AudioClient.seconds_left_on_resume("explore/a.mp3", 200, nil), nil)
	end)

	it("takes back a parked song whose Repeat Song changed since, which then loops or ends as it says now", function()
		for _, loops_now in ipairs({ true, false }) do
			local AudioClient, player, streams = load_client()
			player.resumable = { { file_path = "explore/a.mp3", position = 0 } }
			AudioClient.play("explore/a.mp3", { fade_in = true, loop = not loops_now })
			AudioClient.play("combat/b.mp3", { fade_in = true })
			AudioClient.update(2.1)

			player.resumable = {}
			AudioClient.play("explore/a.mp3", { fade_in = true, start_position = 0, loop = loops_now, duration_seconds = 200 })

			assert_equal(#streams, 2)
			assert_equal(streams[1].loop, loops_now)
			assert_equal(streams[1].paused, false)
		end
	end)

	it("plays a song that resumes too close to its end to loop to that end", function()
		local AudioClient, player, streams = load_client()
		player.resumable = { { file_path = "explore/a.mp3", position = 0 } }
		AudioClient.play("explore/a.mp3", { fade_in = true })
		AudioClient.play("combat/b.mp3", { fade_in = true })
		AudioClient.update(2.1)
		streams[1].finishing = true

		player.resumable = {}
		AudioClient.play("explore/a.mp3", { fade_in = true, start_position = 0, loop = true })
		streams[1].queued, streams[1].end_is_queued = 1.5, true
		AudioClient.update(0.1)

		assert_equal(#streams, 2)
		assert_deep_equal(streams[1].fades[#streams[1].fades], { 0, 1.5 })
	end)

	it("keeps at most 12 parked songs, and logs each one it closes, the oldest first", function()
		local AudioClient, player, streams, _, lines = load_client()
		for index = 1, 15 do
			player.resumable[index] = { file_path = "explore/" .. index .. ".mp3", position = 0 }
			AudioClient.play("explore/" .. index .. ".mp3", { fade_in = true })
			AudioClient.update(2.1)
		end

		for index, stream in ipairs(streams) do
			assert_equal(stream.destroyed, index <= 2)
		end
		assert_equal(lines[#lines],
			"[player] closing explore/2.mp3, since more than 12 songs are kept open, so it is opened again when it continues")
	end)

	it("reports a song's length by its real end once that is queued, and by its decoder until then", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("explore/a.mp3", { fade_in = true, duration_seconds = 200 })
		streams[1].current_position, streams[1].queued = 250, 4
		assert_equal(AudioClient.duration(), 200)

		streams[1].current_position, streams[1].queued, streams[1].end_is_queued = 300, 3, true
		assert_equal(AudioClient.duration(), 303)
	end)

	it("tells whether a song's length is the real one, which its queued end always gives", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("explore/a.mp3", { fade_in = true, duration_seconds = 200 })
		streams[1].duration_is_real = false
		assert_deep_equal({ AudioClient.duration() }, { 200, false })

		streams[1].current_position, streams[1].queued, streams[1].end_is_queued = 300, 3, true
		assert_deep_equal({ AudioClient.duration() }, { 303, true })

		streams[1].end_is_queued, streams[1].duration, streams[1].duration_is_real = false, 303, true
		assert_deep_equal({ AudioClient.duration() }, { 303, true })
	end)

	it("treats a song that stops for its own reasons as a file that could not be played, without rebuilding", function()
		local AudioClient, player, streams, _, lines = load_client()
		local failed_after = nil
		AudioClient.play("hub/silent.mp3", { loop = true, on_finished = function(failed) failed_after = failed end })
		streams[1].file_failed = "it decodes to no audio"

		AudioClient.update(0.1)

		assert_equal(failed_after, true)
		assert_equal(player.resets, 0)
		assert_equal(streams[1].destroyed, true)
		assert_equal(lines[#lines], "[player] hub/silent.mp3 could not be played: it decodes to no audio")
	end)

	it("logs a slow file open, since it stalls the game's thread", function()
		local AudioClient, player, _, _, lines = load_client()
		player.open_ms = 250

		AudioClient.play("hub/a.mp3", { fade_in = true })

		assert_equal(lines[1], "[timing] opening hub/a.mp3 took 250 ms")
	end)

	it("takes back a song still fading out, fading it up from where it is", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("explore/a.mp3", { fade_in = true })
		AudioClient.play("combat/b.mp3", { fade_in = true })
		AudioClient.update(1)

		AudioClient.play("explore/a.mp3", { fade_in = true, start_position = 10 })

		assert_equal(#streams, 2)
		assert_deep_equal(streams[1].fades[#streams[1].fades], { 1, 2 })
	end)

	it("starts a fresh pick of a parked file over, since only a resume continues it", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("horde/a.mp3", { fade_in = true })
		AudioClient.play("combat/b.mp3", { fade_in = true })
		AudioClient.update(2.1)

		AudioClient.play("horde/a.mp3", { fade_in = true })

		assert_equal(#streams, 3)
		assert_equal(streams[3].path, "audio/horde/a.mp3")
		assert_equal(streams[1].destroyed, true)
	end)

	it("starts a continuation at full level after freeing the track that ended", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })

		AudioClient.play("hub/b.mp3", { fade_in = false })

		assert_equal(streams[1].destroyed, true)
		assert_equal(streams[2].opts.fade, 1)
		assert_deep_equal(streams[2].fades, {})
	end)

	it("plays at the Custom Music Volume alone when the game's sliders cannot be read any more", function()
		local AudioClient, _, streams = load_client()
		rawset(Application, "user_setting", nil)

		AudioClient.set_volume(0.5)
		AudioClient.play("hub/a.mp3")
		AudioClient.update(0.1)

		assert_equal(streams[1].gains[#streams[1].gains], 0.5)
	end)

	it("follows the sliders up and down on every stream, with no reopening", function()
		local AudioClient, _, streams, sliders = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.play("hub/b.mp3", { fade_in = true })

		sliders.options_music_slider = 100
		AudioClient.update(0.1)
		sliders.options_music_slider = 25
		AudioClient.update(0.1)

		assert_equal(#streams, 2)
		assert_deep_equal(streams[2].gains, { 0.4, 0.8, 0.2 })
		assert_deep_equal(streams[1].gains, { 0.4, 0.8, 0.2 })
	end)

	it("calls on_finished once a track ends, after letting go of it, so the callback can play the next one", function()
		local AudioClient, _, streams = load_client()
		local calls = 0
		AudioClient.play("hub/a.mp3", {
			fade_in = true,
			on_finished = function()
				calls = calls + 1
				assert_equal(AudioClient.is_playing(), false)
				AudioClient.play("hub/b.mp3", { fade_in = false })
			end,
		})

		streams[1].is_ended = true
		AudioClient.update(0.1)
		AudioClient.update(0.1)

		assert_equal(calls, 1)
		assert_equal(streams[1].destroyed, true)
		assert_equal(streams[2].path, "audio/hub/b.mp3")
	end)

	-- situation_playback.lua's quick-end guard reads elapsed() inside on_finished, so a song that played out must not look like a broken one.
	it("reports the finished track's elapsed time during on_finished", function()
		local AudioClient, _, streams = load_client()
		local finished_after, finished_failed = nil, nil
		AudioClient.play("hub/a.mp3", {
			fade_in = true,
			on_finished = function(failed)
				finished_after = AudioClient.elapsed()
				finished_failed = failed
			end,
		})

		for _ = 1, 50 do
			AudioClient.update(0.1)
		end
		streams[1].is_ended = true
		AudioClient.update(0.1)

		assert_equal(math.abs(finished_after - 5.1) < 1e-9, true, tostring(finished_after))
		assert_equal(finished_failed, false)
	end)

	it("fades out 2 seconds before the file's own end when given a duration", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = false, duration_seconds = 199 })

		streams[1].current_position = 197.5
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, {})

		streams[1].current_position = 198.2
		AudioClient.update(0.1)
		local fade = streams[1].fades[1]
		assert_equal(fade[1], 0)
		assert_equal(math.abs(fade[2] - 1.8) < 1e-9, true, tostring(fade[2]))
	end)

	it("starts the end fade by the real seconds left, so a faster song still fades out over the whole Fade Length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = false, duration_seconds = 199, speed = 2 })

		streams[1].current_position = 195.5
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, {})

		streams[1].current_position = 196.4
		AudioClient.update(0.1)
		local fade = streams[1].fades[1]
		assert_equal(fade[1], 0)
		assert_equal(math.abs(fade[2] - 1.8) < 1e-9, true, tostring(fade[2]))
	end)

	-- Windows gives some files a length that is seconds off, while the stream knows the real end once it has queued it.
	it("starts the end fade by the song's real end when Windows gives too long a length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.aac", { fade_in = false })
		streams[1].queued, streams[1].end_is_queued = 2.5, true
		streams[1].current_position = 190
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, {})

		streams[1].queued = 1.5
		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades, { { 0, 1.5 } })
	end)

	it("does not start the end fade early when Windows gives too short a length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.flac", { fade_in = false })
		streams[1].queued = 3.75

		for _, position in ipairs({ 198.5, 200, 207 }) do
			streams[1].current_position = position
			AudioClient.update(0.1)
		end
		assert_deep_equal(streams[1].fades, {})

		streams[1].queued, streams[1].end_is_queued = 2, true
		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades, { { 0, 2 } })
	end)

	it("starts no end fade by an estimated length while the real one is still counted, so the song does not go silent early", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(10)
		AudioClient.play("hub/a.mp3", { fade_in = false, start_position = 195 })
		streams[1].queued, streams[1].is_counting = 3.75, true
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, {})

		streams[1].duration, streams[1].is_counting = 290, false
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, {})

		streams[1].current_position = 280.5
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, { { 0, 9.5 } })
	end)

	it("fades a song out at its real end even while its length is still counted", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = false })
		streams[1].is_counting, streams[1].queued, streams[1].end_is_queued = true, 1.5, true

		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades, { { 0, 1.5 } })
	end)

	it("moves an end fade longer than the queue to the song's real end once that is queued", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(10)
		AudioClient.play("hub/a.flac", { fade_in = false })
		streams[1].queued = 3.75
		streams[1].current_position = 190.5
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, { { 0, 9.5 } })

		streams[1].current_position = 197
		streams[1].queued, streams[1].end_is_queued = 4, true
		AudioClient.update(0.1)
		streams[1].queued = 3.5
		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades, { { 0, 9.5 }, { 0, 4 } })
	end)

	it("leaves a long end fade alone when Windows gave the right length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(10)
		AudioClient.play("hub/a.mp3", { fade_in = false })
		streams[1].queued = 3.75
		streams[1].current_position = 190
		AudioClient.update(0.1)

		streams[1].current_position = 196
		streams[1].queued, streams[1].end_is_queued = 4.1, true
		AudioClient.update(5.9)
		streams[1].queued = 3
		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades, { { 0, 10 } })
	end)

	it("moves the end fade to the song's real end again after the song looped in between", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(10)
		AudioClient.play("hub/a.flac", { fade_in = false })
		streams[1].queued, streams[1].end_is_queued = 4, true
		AudioClient.update(0.1)
		AudioClient.update(0.1)
		AudioClient.set_loop(true)
		AudioClient.set_loop(false)

		streams[1].queued, streams[1].end_is_queued = 3.75, false
		streams[1].current_position = 190.5
		AudioClient.update(0.1)
		streams[1].queued, streams[1].end_is_queued = 4, true
		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades, { { 0, 4 }, { 1, 10 }, { 0, 9.5 }, { 0, 4 } })
	end)

	it("goes by the real seconds left to the song's real end at another speed too", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.aac", { fade_in = false, speed = 2 })
		streams[1].queued, streams[1].end_is_queued = 3, true
		streams[1].current_position = 150

		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades, { { 0, 1.5 } })
	end)

	it("fades a song out at its real end when nothing gives its length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = false })
		streams[1].duration = nil
		streams[1].queued = 3.75
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, {})

		streams[1].queued, streams[1].end_is_queued = 2, true
		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades, { { 0, 2 } })
	end)

	it("opens a song at the speed it asks for, and changes the speed of the song playing now and of one kept for another context", function()
		local AudioClient, _, streams = load_client()

		AudioClient.play("hub/a.mp3", { fade_in = false, speed = 1.5 })
		assert_equal(streams[1].opts.speed, 1.5)

		AudioClient.set_speed(0.8)
		assert_equal(streams[1].current_speed, 0.8)

		AudioClient.retarget("hub/a.mp3", {})
		assert_equal(streams[1].current_speed, 1)
	end)

	it("does not fade out while looping", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/b.mp3", { fade_in = false, duration_seconds = 199, loop = true })

		streams[1].current_position = 199
		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades, {})
		assert_equal(streams[1].opts.loop, true)
	end)

	it("stops a song's end fade and brings it back up once it loops", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = false, duration_seconds = 199 })
		streams[1].current_position = 198.2
		AudioClient.update(0.1)

		assert_equal(AudioClient.set_loop(true, nil), true)
		streams[1].current_position = 198.9
		AudioClient.update(0.1)

		assert_equal(streams[1].loop, true)
		assert_deep_equal(streams[1].fades[2], { 1, 2 })
		assert_equal(#streams[1].fades, 2)
	end)

	it("fades a song out at its end once it stops looping", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/b.mp3", { fade_in = false, loop = true })

		assert_equal(AudioClient.set_loop(false, 199), true)
		streams[1].current_position = 198.2
		AudioClient.update(0.1)

		assert_equal(streams[1].loop, false)
		assert_equal(streams[1].fades[1][1], 0)
	end)

	it("loops a song kept for another context, or plays it to its end, as that context's Repeat Song says", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("boss/b.mp3", { fade_in = false, loop = true })

		AudioClient.retarget("boss/b.mp3", { duration_seconds = 199 })
		assert_equal(streams[1].loop, false)
		streams[1].current_position = 198.2
		AudioClient.update(0.1)
		assert_equal(streams[1].fades[1][1], 0)

		AudioClient.play("boss/c.mp3", { fade_in = false, duration_seconds = 199 })
		AudioClient.retarget("boss/c.mp3", { loop = true })
		assert_equal(streams[2].loop, true)
	end)

	it("opens a song through the effects setup it asks for, and moves the song playing now to another setup or none", function()
		local AudioClient, _, streams = load_client()

		AudioClient.play("hub/a.mp3", { fade_in = false, effects = "reverb" })
		assert_equal(streams[1].opts.effects, "reverb")

		AudioClient.set_effects("eq")
		assert_equal(streams[1].effects, "eq")

		AudioClient.set_effects(nil)
		assert_equal(streams[1].effects, nil)

		AudioClient.play("hub/b.mp3", { fade_in = true })
		assert_equal(streams[2].opts.effects, nil)
		assert_equal(streams[1].effects, nil)
	end)

	it("moves a song kept for another context to that context's effects setup", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("boss/b.mp3", { fade_in = false })

		AudioClient.retarget("boss/b.mp3", { effects = "eq+reverb" })
		assert_equal(streams[1].effects, "eq+reverb")

		AudioClient.retarget("boss/b.mp3", {})
		assert_equal(streams[1].effects, nil)
	end)

	it("lets the player free idle effects voices on every update", function()
		local AudioClient, player = load_client()

		AudioClient.update(0.25)
		AudioClient.update(0.5)

		assert_equal(player.idle_time, 0.75)
	end)

	it("passes the EQ and the echo on to the player", function()
		local AudioClient, player = load_client()

		AudioClient.set_eq(2, { Gain0 = 2 })
		AudioClient.set_echo(3, { Delay = 300 })

		assert_deep_equal(player.eq, { 2, { Gain0 = 2 } })
		assert_deep_equal(player.echo, { 3, { Delay = 300 } })
	end)

	it("logs once why songs play without effects, and passes the reverb on", function()
		local AudioClient, player, _, _, lines = load_client()
		player.effects_unavailable = "creating the reverb failed with 0x80004005"

		AudioClient.play("hub/a.mp3", { fade_in = false, effects = "1/reverb" })
		AudioClient.play("hub/b.mp3", { fade_in = false, effects = "1/reverb" })
		AudioClient.set_reverb(1, { WetDryMix = 30 })

		local logged = 0
		for _, line in ipairs(lines) do
			if line == "[player] songs play without effects: creating the reverb failed with 0x80004005" then
				logged = logged + 1
			end
		end
		assert_equal(logged, 1)
		assert_deep_equal(player.reverb, { 1, { WetDryMix = 30 } })
	end)

	it("cannot make a song loop once its last buffer is queued, or while nothing plays", function()
		local AudioClient, _, streams = load_client()
		assert_equal(AudioClient.set_loop(true, nil), false)

		AudioClient.play("hub/a.mp3", { fade_in = false, duration_seconds = 199 })
		streams[1].finishing = true

		assert_equal(AudioClient.set_loop(true, nil), false)
		streams[1].current_position = 198.2
		AudioClient.update(0.1)
		assert_equal(streams[1].fades[1][1], 0)
	end)

	-- Right after the folders are listed again, a song can start before the library has measured it.
	it("fades out at the decoder's own length when the library has not measured the file", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = false })

		streams[1].current_position = 197
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, {})

		streams[1].current_position = 198.5
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, { { 0, 1.5 } })
	end)

	it("still reports a song's length from its decoder once it ended, until the next play", function()
		local AudioClient, _, streams = load_client()
		local length_at_end = nil
		AudioClient.play("hub/a.mp3", { on_finished = function() length_at_end = AudioClient.duration() end })

		streams[1].is_ended = true
		AudioClient.update(0.1)

		assert_equal(length_at_end, 200)
		AudioClient.play("hub/b.mp3", {})
		assert_equal(AudioClient.duration(), 200)
		AudioClient.stop()
		assert_equal(AudioClient.duration(), nil)
	end)

	it("treats a file it cannot open as a track that ended at once", function()
		local AudioClient, player, _, _, lines = load_client()
		player.refuse["audio/hub/broken.mp3"] = "unsupported format"
		local finished_after = nil
		AudioClient.play("hub/broken.mp3", {
			fade_in = true,
			on_finished = function(failed) finished_after = failed and AudioClient.elapsed() end,
		})

		AudioClient.update(0.1)

		assert_equal(finished_after, 0.1)
		assert_equal(lines[1], "[player] hub/broken.mp3 could not be played: unsupported format")
	end)

	it("fades out quickly on stop", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })

		AudioClient.stop()

		assert_equal(AudioClient.is_playing(), false)
		assert_deep_equal(streams[1].fades[#streams[1].fades], { 0, 0.5 })

		AudioClient.update(0.6)
		assert_equal(streams[1].destroyed, true)
	end)

	it("rebuilds the engine after a failure and plays the song on in the same stream", function()
		local AudioClient, player, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 199 })
		streams[1].current_position = 42
		streams[1].failed = "the voice stopped playing with audio queued"

		AudioClient.update(0.1)

		assert_equal(player.resets, 1)
		assert_equal(#streams, 1)
		assert_equal(streams[1].destroyed, false)
		assert_equal(streams[1].paused, false)
		assert_deep_equal(streams[1].fades[#streams[1].fades], { 1, 2 })
		assert_equal(AudioClient.position(), 42)
		assert_equal(AudioClient.is_playing(), true)
	end)

	it("starts a song over that Windows cannot open where it stopped, but plays it on there after rebuilding the engine", function()
		local AudioClient, player, streams, _, lines = load_client()
		local finished = 0
		local opts = { fade_in = true, loop = true, start_position = 250, on_finished = function() finished = finished + 1 end }
		player.refuse_position["audio/hub/a.mp3"] = 212

		AudioClient.play("hub/a.mp3", opts)
		AudioClient.update(0.1)

		assert_equal(AudioClient.position(), 0)
		assert_equal(lines[#lines], "[player] hub/a.mp3 starts over, since Windows cannot open it at 250.0s")

		streams[1].current_position = 230
		streams[1].failed = "the voice stopped playing with audio queued"
		AudioClient.update(0.1)
		AudioClient.update(0.1)

		assert_equal(#streams, 1)
		assert_equal(AudioClient.position(), 230)
		assert_equal(finished, 0)
	end)

	it("resumes a song through the effects after rebuilding the engine, if it played through them", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 199, effects = true })
		streams[1].failed = "the voice stopped playing with audio queued"

		AudioClient.update(0.1)

		assert_equal(#streams, 1)
		assert_equal(streams[1].effects, true)
	end)

	it("resumes the song at its situation's share and with its own end fade", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(5)
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 199, share = 0.5, end_fade_seconds = 1 })
		streams[1].current_position = 42
		streams[1].failed = "the voice stopped playing with audio queued"

		AudioClient.update(0.1)

		assert_equal(streams[1].gains[#streams[1].gains], streams[1].opts.gain)
		streams[1].current_position = 198.5
		AudioClient.update(0.1)
		assert_equal(#streams[1].fades, 2)
		streams[1].current_position = 199.5
		AudioClient.update(0.1)
		assert_equal(streams[1].fades[#streams[1].fades][1], 0)
	end)

	it("gives up for the session after 3 recoveries in a row", function()
		local AudioClient, _, streams, _, lines = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })

		for _ = 1, 4 do
			streams[#streams].failed = "lost"
			AudioClient.update(0.1)
		end

		assert_equal(AudioClient.available(), false)
		assert_equal(AudioClient.is_playing(), false)
		assert_equal(lines[#lines]:find("gave up after 3 recoveries", 1, true) ~= nil, true, lines[#lines])
	end)

	it("plays again after giving up, once asked to try again", function()
		local AudioClient, _, streams, _, lines = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		for _ = 1, 4 do
			streams[#streams].failed = "lost"
			AudioClient.update(0.1)
		end
		assert_equal(AudioClient.available(), false)

		AudioClient.try_again()

		assert_equal(AudioClient.available(), true)
		assert_equal(lines[#lines], "[player] trying playback again after giving up")
		assert_equal(AudioClient.play("hub/b.mp3", { fade_in = true }), true)
	end)

	it("rebuilds the engine before the next song when a fading song fails while no song plays", function()
		local AudioClient, player, streams, _, lines = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.stop()

		streams[1].failed = "the voice stopped playing with audio queued"
		AudioClient.update(0.1)
		assert_equal(player.resets, 0)

		AudioClient.play("hub/b.mp3", { fade_in = true })

		assert_equal(player.resets, 1)
		assert_equal(lines[1], "[player] the engine stopped working (the voice stopped playing with audio queued), rebuilding it")
		assert_equal(streams[2].path, "audio/hub/b.mp3")
	end)

	it("tries for an audio output every 5 seconds, without counting it as a recovery, and plays once there is one", function()
		local AudioClient, player, streams, _, lines = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		streams[1].failed = "the voice stopped playing with audio queued"
		player.output = false

		AudioClient.update(0.1)

		assert_equal(player.resets, 1)
		assert_equal(AudioClient.available(), false)
		assert_equal(AudioClient.can_retry(), true)
		assert_equal(lines[#lines], "[player] no audio output (creating the output failed), trying again every 5s")

		for _ = 1, 10 do
			AudioClient.update(5)
		end

		assert_equal(player.resets, 11)
		assert_equal(AudioClient.can_retry(), true)

		player.output = true
		AudioClient.update(5)

		assert_equal(AudioClient.available(), true)
		assert_equal(lines[#lines], "[player] the audio output is back")

		AudioClient.update(5)
		assert_equal(player.resets, 12)
	end)

	it("rebuilds the engine before opening a song when a failure outlived its stream", function()
		local AudioClient, player, streams, _, lines = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.stop()
		AudioClient.update(1)
		player.engine_failure_reason = "submitting a buffer failed with 0x88960001"

		AudioClient.play("hub/b.mp3", { fade_in = true })

		assert_equal(player.resets, 1)
		assert_equal(streams[1].destroyed, true)
		assert_equal(streams[2].path, "audio/hub/b.mp3")
		assert_equal(lines[1], "[player] the engine stopped working (submitting a buffer failed with 0x88960001), rebuilding it")
	end)

	it("rebuilds the engine and tries once more when a voice is refused with no song fading out", function()
		local AudioClient, player, streams = load_client()
		player.refuse_voice["audio/hub/a.mp3"] = 1

		AudioClient.play("hub/a.mp3", { fade_in = true })

		assert_equal(player.resets, 1)
		assert_equal(streams[1].path, "audio/hub/a.mp3")
		assert_equal(AudioClient.is_playing(), true)
	end)

	it("treats a file refused again after the rebuild as one that cannot be played, without counting a recovery", function()
		local AudioClient, player = load_client()
		local failures = 0
		player.refuse_voice["audio/hub/a.mp3"] = 100

		for _ = 1, 5 do
			AudioClient.play("hub/a.mp3", { on_finished = function(failed) failures = failures + (failed and 1 or 0) end })
			AudioClient.update(0.1)
		end

		assert_equal(failures, 5)
		assert_equal(AudioClient.available(), true)
	end)

	it("does not rebuild for a refused voice while another song fades out, since the engine plays", function()
		local AudioClient, player, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		player.refuse_voice["audio/hub/b.mp3"] = 1
		local failed_open = nil

		AudioClient.play("hub/b.mp3", { fade_in = true, on_finished = function(failed) failed_open = failed end })
		AudioClient.update(0.1)

		assert_equal(player.resets, 0)
		assert_equal(streams[1].destroyed, false)
		assert_equal(failed_open, true)
	end)

	it("rebuilds the engine and tries once more when a dead engine refuses a voice while another song fades out", function()
		local AudioClient, player, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		player.refuse_voice["audio/hub/b.mp3"] = 1
		player.refusal_failure = "creating a voice failed with 0x88960004"
		local failed_open = nil

		AudioClient.play("hub/b.mp3", { fade_in = true, on_finished = function(failed) failed_open = failed end })
		AudioClient.update(0.1)

		assert_equal(player.resets, 1)
		assert_equal(streams[1].destroyed, true)
		assert_equal(streams[2].path, "audio/hub/b.mp3")
		assert_equal(AudioClient.is_playing(), true)
		assert_equal(failed_open, nil)
	end)

	-- The time a song played before the engine failed must not count as good playback of the engines after it.
	it("gives up on an engine that keeps failing after a song played well for long", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.update(60)

		for _ = 1, 4 do
			streams[#streams].failed = "lost"
			AudioClient.update(2)
		end

		assert_equal(AudioClient.available(), false)
	end)

	it("starts counting recoveries afresh after 30 seconds of healthy playing", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })

		for _ = 1, 3 do
			streams[#streams].failed = "lost"
			AudioClient.update(0.1)
		end
		AudioClient.update(30)

		for _ = 1, 3 do
			streams[#streams].failed = "lost"
			AudioClient.update(0.1)
		end

		assert_equal(AudioClient.available(), true)
		assert_equal(AudioClient.is_playing(), true)
	end)

	it("frees a song that fails while fading out, without rebuilding the engine", function()
		local AudioClient, player, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.play("hub/b.mp3", { fade_in = true })

		streams[1].failed = "lost"
		AudioClient.update(0.1)

		assert_equal(streams[1].destroyed, true)
		assert_equal(streams[2].destroyed, false)
		assert_equal(player.resets, 0)
	end)

	it("takes back a parked song whose voice failed on a new voice, but not one that has ended or whose file failed", function()
		for _, case in ipairs({ "failed", "file_failed", "is_ended" }) do
			local AudioClient, player, streams = load_client()
			player.resumable = { { file_path = "explore/a.mp3", position = 0 } }
			AudioClient.play("explore/a.mp3", { fade_in = true })
			AudioClient.play("combat/b.mp3", { fade_in = true })
			AudioClient.update(2.1)
			streams[1][case] = case == "is_ended" or "lost"

			player.resumable = {}
			AudioClient.play("explore/a.mp3", { fade_in = true, start_position = 93 })

			assert_equal(#streams, case == "failed" and 2 or 3, case)
			assert_equal(case == "failed" or streams[3].opts.start_position == 93, true, case)
			assert_equal(streams[1].failed, nil, case)
		end
	end)

	it("fades out at once when a song resumes within its last 2 seconds", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true, start_position = 199, duration_seconds = 200 })

		AudioClient.update(0.1)

		assert_deep_equal(streams[1].fades[#streams[1].fades], { 0, 1 })
	end)

	it("plays nothing and says so while playback is unavailable", function()
		local AudioClient, player, streams = load_client()
		player.output = false

		assert_equal(AudioClient.play("hub/a.mp3", { fade_in = true }), false)
		assert_equal(#streams, 0)
		assert_equal(AudioClient.is_playing(), false)
	end)

	it("stops everything at once on shutdown", function()
		local AudioClient, player, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.play("hub/b.mp3", { fade_in = true })

		AudioClient.shutdown()

		assert_equal(streams[1].destroyed, true)
		assert_equal(streams[2].destroyed, true)
		assert_equal(player.resets, 1)
	end)
end)

-- A fake stream keeps its place across engines by itself, so these check which streams are kept, moved, and freed.
describe("audio_client.lua open songs and a rebuilt engine", function()
	local STALL = "the voice stopped playing with audio queued"

	-- Explore's song is parked, Boss's still fades out, and Combat's plays. The mod can resume the songs in `resumable`.
	local function with_three_songs(resumable)
		local AudioClient, player, streams, sliders, lines = load_client()
		player.resumable = resumable or { { file_path = "explore/a.mp3", position = 70 }, { file_path = "boss/b.mp3", position = 80 } }
		AudioClient.play("explore/a.mp3", { fade_in = true })
		streams[1].current_position = 70
		AudioClient.play("boss/b.mp3", { fade_in = true })
		AudioClient.update(2.1)
		streams[2].current_position = 80
		AudioClient.play("combat/c.mp3", { fade_in = true, loop = true, speed = 1.5, effects = "2/eq" })
		streams[3].current_position = 90
		return AudioClient, player, streams, sliders, lines
	end

	local function open_streams(streams)
		local paths = {}
		for _, stream in ipairs(streams) do
			if not stream.destroyed then
				paths[#paths + 1] = stream.path:match("[^/]+$")
			end
		end
		return table.concat(paths, " ")
	end

	it("keeps the parked and the fading songs, and continues each in its own stream", function()
		local AudioClient, player, streams = with_three_songs()
		streams[3].failed = STALL

		AudioClient.update(0.1)
		AudioClient.update(0.1)

		assert_equal(player.resets, 1)
		assert_equal(open_streams(streams), "a.mp3 b.mp3 c.mp3")
		assert_equal(streams[1].detached and streams[2].detached, true)
		assert_equal(streams[3].detached, false)

		player.resumable = {}
		AudioClient.play("boss/b.mp3", { fade_in = true, start_position = 80, effects = "1/reverb", speed = 1.2 })
		assert_equal(#streams, 3)
		assert_equal(AudioClient.position(), 80)
		assert_equal(streams[2].effects, "1/reverb")
		assert_equal(streams[2].current_speed, 1.2)
		assert_equal(streams[2].paused, false)
	end)

	it("frees the songs that cannot resume, and those that ended or whose own file failed", function()
		for _, case in ipairs({ "cannot resume", "ended", "file failed" }) do
			local AudioClient, _, streams = with_three_songs(case == "cannot resume" and {} or nil)
			if case == "ended" then
				streams[2].is_ended = true
			elseif case == "file failed" then
				streams[2].file_failed = "it decodes to no audio"
			end
			streams[3].failed = STALL

			AudioClient.update(0.1)
			AudioClient.update(0.1)

			assert_equal(streams[2].destroyed, true, case)
			assert_equal(streams[3].destroyed, false, case)
		end
	end)

	it("keeps every song through minutes without an audio output, and frees them once the mod can resume none", function()
		local AudioClient, player, streams = with_three_songs()
		streams[3].failed = STALL
		player.output = false

		AudioClient.update(0.1)
		-- The mod lists the lost song as soon as it finds that playback stopped.
		player.resumable[3] = { file_path = "combat/c.mp3", position = 90 }
		for _ = 1, 120 do
			AudioClient.update(5)
		end
		assert_equal(open_streams(streams), "a.mp3 b.mp3 c.mp3")
		assert_equal(AudioClient.is_playing(), false)

		player.output = true
		AudioClient.update(5)
		player.resumable[3] = nil
		AudioClient.play("combat/c.mp3", { fade_in = true, start_position = 90 })
		assert_equal(#streams, 3)
		assert_equal(AudioClient.position(), 90)

		streams[3].failed = STALL
		player.output = false
		AudioClient.update(0.1)
		player.resumable = {}
		AudioClient.update(0.1)
		assert_equal(open_streams(streams), "")
	end)

	it("keeps a song that was to resume when there turns out to be no output, under the path it was to play from", function()
		for _, sign in ipairs({ "refused voice", "engine failure" }) do
			local AudioClient, player, streams = load_client()
			player.resumable = { { file_path = "explore/a.mp3", position = 70 } }
			AudioClient.play("explore/a.mp3", { fade_in = true })
			streams[1].current_position = 70
			AudioClient.stop()
			AudioClient.update(1)
			-- The mod only learns that the output is gone as it makes the engine again.
			local reset = player.reset
			player.reset = function()
				player.output = false
				reset()
			end
			if sign == "refused voice" then
				streams[1].detached, streams[1].refused_voices = true, 1
			else
				player.engine_failure_reason = "submitting audio failed with 0x88960004"
			end

			player.resumable = {}
			assert_equal(AudioClient.play("combat/a.mp3", { fade_in = true, start_position = 70, parked_path = "explore/a.mp3" }), false, sign)
			player.resumable = { { file_path = "combat/a.mp3", position = 70 } }
			AudioClient.update(0.1)
			assert_equal(streams[1].destroyed, false, sign)
			assert_equal(AudioClient.is_playing(), false, sign)
		end
	end)

	it("rebuilds the engine once more for a parked song that is refused a voice, and frees it when it is refused again", function()
		for refusals = 1, 2 do
			local AudioClient, player, streams = with_three_songs()
			streams[3].failed = STALL
			AudioClient.update(0.1)
			AudioClient.stop(0)
			AudioClient.update(0.1)
			streams[1].refused_voices = refusals
			local failed = nil

			player.resumable = {}
			AudioClient.play("explore/a.mp3", { fade_in = true, start_position = 70, on_finished = function(has_failed) failed = has_failed end })
			AudioClient.update(0.1)

			assert_equal(player.resets, 2, refusals)
			assert_equal(failed, refusals == 2 or nil, refusals)
			assert_equal(streams[1].destroyed, refusals == 2, refusals)
		end
	end)

	it("keeps the place of a fading song whose voice fails while another one plays, and moves it off that voice", function()
		local AudioClient, player, streams = with_three_songs()
		streams[2].failed = STALL

		AudioClient.update(0.1)

		assert_equal(player.resets, 0)
		assert_equal(streams[2].destroyed, false)
		assert_equal(streams[2].detached, true)
	end)

	it("opens the song that failed on every engine again after giving up, and keeps the others", function()
		local AudioClient, player, streams = with_three_songs()
		for _ = 1, 4 do
			streams[3].failed = STALL
			AudioClient.update(0.1)
		end
		assert_equal(AudioClient.available(), false)
		AudioClient.update(0.1)
		assert_equal(open_streams(streams), "a.mp3 b.mp3")

		AudioClient.try_again()
		player.resumable = {}
		AudioClient.play("combat/c.mp3", { fade_in = true, start_position = 90 })
		assert_equal(#streams, 4)
		assert_equal(streams[4].opts.start_position, 90)
	end)

	it("plays the next song when the engine fails as a song ends", function()
		local AudioClient, _, streams = load_client()
		local ended = 0
		AudioClient.play("hub/a.mp3", { fade_in = true, on_finished = function() ended = ended + 1 end })
		streams[1].failed, streams[1].is_ended = STALL, true

		AudioClient.update(0.1)

		assert_equal(ended, 1)
		assert_equal(streams[1].destroyed, true)
	end)

	it("frees every open song on shutdown, also those without a voice", function()
		local AudioClient, _, streams = with_three_songs()
		streams[3].failed = STALL
		AudioClient.update(0.1)

		AudioClient.shutdown()

		assert_equal(open_streams(streams), "")
	end)
end)

describe("audio_client.lua fades for the debug overlay", function()
	it("reports the song fading in and the loudest song fading out, with how many more fade out", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.play("hub/b.mp3", { fade_in = true })
		-- a was still partway into its fade in when b took over.
		streams[1].fade_before = 0.6
		AudioClient.play("hub/c.mp3", { fade_in = true })

		local fading_in, fading_out = AudioClient.fades()

		assert_deep_equal(fading_in, { level = 0, seconds_left = 2 })
		assert_deep_equal(fading_out, { file_path = "hub/b.mp3", level = 1, seconds_left = 2, more = 1 })
	end)

	it("reports a song's own end fade as fading out", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = false, duration_seconds = 199 })
		streams[1].current_position = 198.2
		AudioClient.update(0.1)

		local fading_in, fading_out = AudioClient.fades()

		assert_equal(fading_in, nil)
		assert_equal(fading_out.file_path, "hub/a.mp3")
		assert_equal(fading_out.more, 0)
	end)

	it("reports nothing once the fades are over, and leaves out the parked song", function()
		local AudioClient, player, streams = load_client()
		player.resumable = { { file_path = "hub/a.mp3", position = 0 } }
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.play("hub/b.mp3", { fade_in = true })
		for _ = 1, 30 do
			AudioClient.update(0.1)
		end

		local fading_in, fading_out = AudioClient.fades()

		assert_equal(streams[1].paused, true)
		assert_equal(fading_in, nil)
		assert_equal(fading_out, nil)
	end)
end)

describe("audio_client.lua fade length", function()
	it("crossfades a switch and fades a song's end over the Fade Length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(5)
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 199 })
		AudioClient.play("combat/b.mp3", { fade_in = true, duration_seconds = 199 })

		assert_deep_equal(streams[1].fades[#streams[1].fades], { 0, 5 })
		assert_deep_equal(streams[2].fades, { { 1, 5 } })

		-- The fake stream's own length is 200 seconds, which wins over the library's.
		streams[2].current_position = 194.5
		AudioClient.update(0.1)
		assert_deep_equal(streams[2].fades, { { 1, 5 } })

		streams[2].current_position = 195.5
		AudioClient.update(0.1)
		assert_equal(streams[2].fades[2][1], 0)
	end)

	it("fades a song's end over its own end fade instead of the Fade Length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(5)
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 199, end_fade_seconds = 1 })

		streams[1].current_position = 198.5
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, { { 1, 5 } })

		streams[1].current_position = 199.5
		AudioClient.update(0.1)
		assert_equal(streams[1].fades[2][1], 0)
	end)

	it("fades a song's end over an end fade set while it plays", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(5)
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 199 })

		AudioClient.set_end_fade_seconds(1)
		streams[1].current_position = 198.5
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, { { 1, 5 } })

		streams[1].current_position = 199.5
		AudioClient.update(0.1)
		assert_equal(streams[1].fades[2][1], 0)
	end)

	-- Fades longer than half a song would overlap, and the song would never reach full level.
	it("fades a song shorter than two fades in over its first half and out over its second", function()
		local AudioClient, player, streams = load_client()
		AudioClient.set_fade_seconds(10)
		player.durations["audio/hub/a.mp3"] = 6
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 6 })

		streams[1].current_position = 2.9
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades, { { 1, 3 } })

		streams[1].current_position = 3
		AudioClient.update(0.1)
		assert_deep_equal(streams[1].fades[2], { 0, 3 })
	end)

	it("fades a short song that continues where it faded out in over its first half too", function()
		local AudioClient, player, streams = load_client()
		AudioClient.set_fade_seconds(10)
		player.durations["audio/hub/a.mp3"] = 6
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 6 })
		AudioClient.play("combat/b.mp3", { fade_in = true, duration_seconds = 199 })

		AudioClient.play("hub/a.mp3", { fade_in = true, start_position = 1, duration_seconds = 6 })

		assert_equal(#streams, 2)
		assert_deep_equal(streams[1].fades[#streams[1].fades], { 1, 3 })
	end)

	it("fades a looping song in over the whole Fade Length, since it never fades out", function()
		local AudioClient, player, streams = load_client()
		AudioClient.set_fade_seconds(10)
		player.durations["audio/hub/a.mp3"] = 6
		AudioClient.play("hub/a.mp3", { fade_in = true, loop = true })

		assert_deep_equal(streams[1].fades, { { 1, 10 } })
	end)

	it("switches at once with a Fade Length of 0", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(0)
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.play("combat/b.mp3", { fade_in = true })

		assert_deep_equal(streams[1].fades[#streams[1].fades], { 0, 0 })
		assert_deep_equal(streams[2].fades, { { 1, 0 } })
	end)

	it("crossfades over a play's own fade length, while the song's end still fades over the Fade Length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(5)
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 199 })
		AudioClient.play("hub/b.mp3", { fade_in = true, fade_seconds = 0.5, duration_seconds = 199 })

		assert_deep_equal(streams[1].fades[#streams[1].fades], { 0, 0.5 })
		assert_deep_equal(streams[2].fades, { { 1, 0.5 } })

		streams[2].current_position = 195.5
		AudioClient.update(0.1)
		assert_equal(streams[2].fades[2][1], 0)
		assert_equal(streams[2].fades[2][2] > 4, true)
	end)

	it("fades a continued song back in over a play's own fade length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_fade_seconds(5)
		AudioClient.play("hub/a.mp3", { fade_in = true, duration_seconds = 199 })
		AudioClient.stop(0.5)

		AudioClient.play("hub/a.mp3", { fade_in = true, fade_seconds = 0.5, start_position = 40, duration_seconds = 199 })

		assert_equal(#streams, 1)
		assert_deep_equal(streams[1].fades[#streams[1].fades - 1], { 0, 0.5 })
		assert_deep_equal(streams[1].fades[#streams[1].fades], { 1, 0.5 })
	end)

	it("fades out over a stop's own fade length", function()
		local AudioClient, _, streams = load_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })

		AudioClient.stop(3)

		assert_deep_equal(streams[1].fades[#streams[1].fades], { 0, 3 })
	end)
end)

describe("audio_client.lua volume", function()
	-- Loads a client with full sliders, so a stream's gain is the volume settings alone.
	local function load_full_client()
		local AudioClient, player, streams, sliders, lines = load_client()
		sliders.option_master_slider = 100
		sliders.options_music_slider = 100
		return AudioClient, player, streams, sliders, lines
	end

	it("opens a song at the Custom Music Volume, on top of the sliders", function()
		local AudioClient, _, streams = load_client()
		AudioClient.set_volume(0.5)

		AudioClient.play("hub/a.mp3", { fade_in = true })

		assert_equal(streams[1].opts.gain, 0.2)
	end)

	it("follows a changed Custom Music Volume on every stream at once", function()
		local AudioClient, _, streams = load_full_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.play("hub/b.mp3", { fade_in = true })

		AudioClient.set_volume(0.25)

		assert_deep_equal(streams[1].gains, { 1, 0.25 })
		assert_deep_equal(streams[2].gains, { 1, 0.25 })
	end)

	it("plays each song at its situation's share, which a song fading out keeps", function()
		local AudioClient, _, streams = load_full_client()
		AudioClient.play("hub/a.mp3", { fade_in = true, share = 0.5 })
		AudioClient.play("boss/b.mp3", { fade_in = true, share = 0.8 })

		AudioClient.set_volume(0.5)

		assert_equal(streams[1].opts.gain, 0.5)
		assert_equal(streams[2].opts.gain, 0.8)
		assert_deep_equal(streams[1].gains, { 0.5, 0.25 })
		assert_deep_equal(streams[2].gains, { 0.8, 0.4 })
	end)

	it("follows a changed share on the song playing now, and on a song kept for another situation", function()
		local AudioClient, _, streams = load_full_client()
		AudioClient.play("boss/b.mp3", { fade_in = true, share = 1 })

		AudioClient.set_share(0.5)
		AudioClient.retarget("boss/b.mp3", { share = 0.75 })

		assert_deep_equal(streams[1].gains, { 1, 0.5, 0.75 })
	end)

	it("fades down to the lowered level over half a second, and back up once the music is no longer lowered", function()
		local AudioClient, _, streams = load_full_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })

		AudioClient.set_lowered_target(0.5)
		AudioClient.update(0.25)
		AudioClient.update(0.25)
		AudioClient.update(0.25)
		AudioClient.set_lowered_target(1)
		AudioClient.update(0.25)
		AudioClient.update(0.25)
		AudioClient.update(0.25)

		assert_deep_equal(streams[1].gains, { 1, 0.75, 0.5, 0.75, 1 })
	end)

	it("keeps a song that fades out at the lowered level it had, while the song playing now follows the level back up", function()
		local AudioClient, _, streams = load_full_client()
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.set_lowered_target(0.5)
		AudioClient.update(0.5)

		AudioClient.play("menu/m.mp3", { fade_in = true })
		AudioClient.set_lowered_target(1)
		AudioClient.update(0.25)
		AudioClient.update(0.25)

		assert_deep_equal(streams[1].gains, { 1, 0.5, 0.5, 0.5 })
		assert_deep_equal(streams[2].gains, { 0.5, 0.75, 1 })
	end)

	it("opens each song at its own level, and keeps it through slider changes", function()
		local levels = { ["hub/a.mp3"] = 0.5 }
		local AudioClient, _, streams, sliders = load_client(levels)
		sliders.option_master_slider = 100
		sliders.options_music_slider = 100
		AudioClient.play("hub/a.mp3", { fade_in = true })
		AudioClient.play("hub/b.mp3", { fade_in = true })

		sliders.options_music_slider = 50
		AudioClient.update(0.1)

		assert_deep_equal(streams[1].gains, { 0.5, 0.25 })
		assert_deep_equal(streams[2].gains, { 1, 0.5 })
	end)

	it("keeps a song's level from its start until the levels are refreshed", function()
		local levels = {}
		local AudioClient, _, streams, sliders = load_client(levels)
		sliders.option_master_slider = 100
		sliders.options_music_slider = 100
		AudioClient.play("hub/a.mp3", { fade_in = true })

		levels["hub/a.mp3"] = 0.5
		AudioClient.set_volume(0.5)
		AudioClient.refresh_levels()

		assert_deep_equal(streams[1].gains, { 1, 0.5, 0.25 })
	end)

	it("reports whether the playing song's level came from a measurement, and nothing while no song plays", function()
		local AudioClient = load_client({ ["hub/a.mp3"] = 0.5 })
		assert_equal(select(4, AudioClient.levels()), nil)

		AudioClient.play("hub/a.mp3", { fade_in = true })
		assert_equal(select(4, AudioClient.levels()), true)

		AudioClient.play("hub/b.mp3", { fade_in = true })
		assert_equal(select(4, AudioClient.levels()), false)

		AudioClient.stop()
		assert_equal(select(4, AudioClient.levels()), nil)
	end)

	it("keeps a song not measured at its start reported as such until the levels are refreshed", function()
		local levels = {}
		local AudioClient = load_client(levels)
		AudioClient.play("hub/a.mp3", { fade_in = true })

		levels["hub/a.mp3"] = 0.5
		local _, _, level, measured = AudioClient.levels()
		assert_equal(level, 1)
		assert_equal(measured, false)

		AudioClient.refresh_levels()
		_, _, level, measured = AudioClient.levels()
		assert_equal(level, 0.5)
		assert_equal(measured, true)
	end)

	it("keeps the song's level and whether it was measured when it plays on for another context", function()
		local levels = {}
		local AudioClient = load_client(levels)
		AudioClient.play("hub/a.mp3", { fade_in = true })

		levels["explore/a.mp3"] = 0.5
		AudioClient.retarget("explore/a.mp3", {})

		local _, _, level, measured = AudioClient.levels()
		assert_equal(level, 1)
		assert_equal(measured, false)
	end)

	it("gives a parked song that continues the level it has by then, and reports it as measured", function()
		local levels = {}
		local AudioClient, player, streams, sliders = load_client(levels)
		player.resumable = { { file_path = "explore/a.mp3", position = 0 } }
		sliders.option_master_slider = 100
		sliders.options_music_slider = 100
		AudioClient.play("explore/a.mp3", { fade_in = true })
		AudioClient.play("combat/b.mp3", { fade_in = true })
		AudioClient.update(2.1)

		levels["explore/a.mp3"] = 0.5
		player.resumable = {}
		AudioClient.play("explore/a.mp3", { fade_in = true, start_position = 93 })

		local _, _, level, measured = AudioClient.levels()
		assert_equal(#streams, 2)
		assert_equal(level, 0.5)
		assert_equal(measured, true)
		assert_equal(streams[1].gains[#streams[1].gains], 0.5)
	end)

	it("opens a song at the lowered level while the music is lowered", function()
		local AudioClient, _, streams = load_full_client()
		AudioClient.set_lowered_target(0.5)
		AudioClient.update(0.5)

		AudioClient.play("hub/a.mp3", { fade_in = true })

		assert_equal(streams[1].opts.gain, 0.5)
	end)
end)
