-- Pins player.lua's own logic with fake decoders and voices: the buffer pool, refills, ends, loops, fades, and stalls.
-- The Windows calls underneath are checked outside the specs with tools/player_demo.lua.

local FakeEngine = require("tests.helpers.fake_engine")

local BYTES_PER_SECOND = 4000 -- A tiny format, so a quarter-second buffer is 1000 bytes.
local SLOT_BYTES = 1000
local POOL = 100000 -- The fake pool's address.

-- A fake decoder holding `seconds` of audio. A spec can set another `duration`, as Windows gives some files a wrong one.
-- With `duration_is_estimate` set, the player counts the real length with `count`, or finds that the file does not open for it.
local function new_decoder(seconds)
	local decoder = {
		format = { nAvgBytesPerSec = BYTES_PER_SECOND, nBlockAlign = 4, nSamplesPerSec = 1000 },
		duration = seconds,
		remaining = seconds * BYTES_PER_SECOND,
		seeks = {},
		closed = false,
	}

	function decoder.read_into(self, _, capacity)
		local bytes = math.min(capacity, self.remaining)
		self.remaining = self.remaining - bytes
		return bytes
	end
	function decoder.at_end(self) return self.remaining == 0 end
	function decoder.seek(self, position)
		self.seeks[#self.seeks + 1] = position
		if self.refuse_seek then
			return false
		end
		self.remaining = (seconds - position) * BYTES_PER_SECOND
		return true
	end
	function decoder.count_length(self)
		self.counts_started = (self.counts_started or 0) + 1
		return self.count
	end
	function decoder.close(self) self.closed = true end

	return decoder
end

-- A fake voice whose queue only drains when the spec calls voice:play(buffers), which plays no more than is queued.
local function new_voice()
	local voice = { submitted = {}, volumes = {}, queue = 0, played = 0, started = false, destroyed = false }

	function voice.queued(self) return self.queue end
	function voice.samples_played(self) return self.played end
	function voice.submit(self, data, bytes, last)
		if self.refuse_submit then
			self.error = "submitting audio failed with 0x80070057"
			return false
		end
		self.submitted[#self.submitted + 1] = { data = data, bytes = bytes, last = last }
		self.queue = self.queue + 1
		return true
	end
	function voice.set_volume(self, volume)
		self.volumes[#self.volumes + 1] = volume
		return not self.refuse_volume
	end
	function voice.start(self)
		self.started = true
		return true
	end
	function voice.stop(self)
		self.started = false
		return true
	end
	function voice.failure(self) return self.error end
	-- `outputs` keeps every effects setup the voice was switched to, with false for none.
	voice.outputs = {}
	function voice.set_effects(self, setup)
		self.outputs[#self.outputs + 1] = setup or false
		return true
	end
	-- `crossfades` keeps every crossfade's new effects, with false for none, `mixes` every share it was moved to, and `ended` how many ended.
	-- `refuse_crossfade` stands for a crossfade the engine cannot make, as between no effects and an output at another rate.
	voice.crossfades, voice.mixes, voice.ended = {}, {}, 0
	function voice.begin_effects_crossfade(self, setup)
		if self.refuse_crossfade then
			return false
		end
		self.crossfades[#self.crossfades + 1] = setup or false
		return true
	end
	function voice.set_effects_mix(self, share)
		self.mixes[#self.mixes + 1] = share
		return true
	end
	function voice.end_effects_crossfade(self)
		self.ended = self.ended + 1
		return true
	end
	-- `speeds` keeps every speed the voice was set to, and `started_at_speed` the last one set before it started.
	voice.speeds = {}
	function voice.set_speed(self, speed)
		self.speeds[#self.speeds + 1] = speed
		if not self.started then
			self.started_at_speed = speed
		end
		return true
	end
	function voice.destroy(self) self.destroyed = true end
	function voice.play(self, buffers)
		local played = math.min(buffers, self.queue)
		self.queue = self.queue - played
		self.played = self.played + played * 250
	end

	return voice
end

-- Returns player.lua initialized with fakes, and the fakes: the decoder `seconds` long, the voice, and freed pools.
-- `voice_error`, if given, makes XAudio2 refuse the voice with that error.
-- A voice made after the first one was destroyed is a new one, and `xaudio.voices` keeps them all.
-- The returned `xaudio` fake takes `engine_failure`, as XAudio2's engine-wide failure, and `format_error`.
-- `peak`, if given, stands in for NativeFfi.peak_int16(memory, count), so the level meter measures.
local function load_player(seconds, voice_error, peak)
	local engine = FakeEngine.new()
	local Player = engine:load("modules/playback/player")
	local decoder = new_decoder(seconds)
	local voice = new_voice()
	local voices = { voice }
	local freed = {}
	local xaudio
	xaudio = {
		create_voice = function(_, opts)
			if voice_error or xaudio.refuses_voices then
				return nil, voice_error or "creating a voice failed", true
			end
			if voice.destroyed then
				voice = new_voice()
				voices[#voices + 1] = voice
			end
			voice.created_with = opts
			return voice
		end,
		available = function() return true end,
	}
	xaudio.voices = voices
	function xaudio.failure() return xaudio.engine_failure end
	function xaudio.format_error() return xaudio.unplayable end

	Player.init(
		{ alloc = function() return POOL end, free = function(memory) freed[#freed + 1] = memory end, peak_int16 = peak },
		{ open = function() return decoder end, available = function() return true end, error = function() return nil end },
		xaudio
	)

	return Player, decoder, voice, freed, xaudio
end

describe("player.lua level meter", function()
	it("measures the music's peak block by block, and reports the block playing now", function()
		-- Each block's peak is its place in the pool, so the spec can tell the blocks apart.
		local counts = {}
		local function peak(memory, count)
			counts[#counts + 1] = count
			return (memory - POOL + 200) / 100000
		end
		local Player, _, voice = load_player(60, nil, peak)
		local stream = Player.open("a.mp3", { gain = 0.5 })

		assert_equal(stream:level(), 0.002)
		assert_equal(counts[1], 100)

		voice.played = 60
		assert_equal(stream:level(), 0.004)

		voice.played = 250
		assert_equal(stream:level(), 0.012)
		assert_equal(stream:audible_level(), 0.006)

		voice.played = 500
		assert_equal(stream:level(), 0)
	end)

	it("hears nothing from a paused stream", function()
		local Player = load_player(60, nil, function() return 0.5 end)
		local stream = Player.open("a.mp3")

		stream:pause()

		assert_equal(stream:audible_level(), 0)
	end)

	it("reports no level without a peak measurement", function()
		local Player = load_player(60)
		local stream = Player.open("a.mp3")

		assert_equal(stream:level(), 0)
	end)
end)

describe("player.lua", function()
	it("queues two buffers and starts at once, and holds a 16-buffer pool until destroyed", function()
		local Player, decoder, voice, freed = load_player(60)

		local stream = Player.open("a.mp3")

		assert_equal(#voice.submitted, 2)
		assert_equal(voice.started, true)
		assert_equal(Player.pool_bytes(), 16 * SLOT_BYTES)

		stream:destroy()

		assert_equal(voice.destroyed, true)
		assert_equal(decoder.closed, true)
		assert_deep_equal(freed, { POOL })
		assert_equal(Player.pool_bytes(), 0)
	end)

	it("says when XAudio2 refused the voice, and frees what it had opened", function()
		local Player, decoder, _, freed = load_player(60, "creating a voice failed with 0x88960001")

		assert_deep_equal({ Player.open("a.mp3") }, { nil, "creating a voice failed with 0x88960001", true })
		assert_equal(decoder.closed, true)
		assert_deep_equal(freed, { POOL })
		assert_equal(Player.pool_bytes(), 0)
	end)

	it("refills at most two buffers per update, and never queues more than the pool holds", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")

		stream:update(0.016)
		assert_equal(voice.queue, 4)

		for _ = 1, 20 do
			stream:update(0.016)
		end
		assert_equal(voice.queue, 16)
	end)

	it("writes each buffer to the next slot of the pool, wrapping around", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")
		for _ = 1, 7 do
			stream:update(0.016)
		end

		voice:play(1)
		stream:update(0.016)

		assert_equal(voice.submitted[16].data, POOL + 15 * SLOT_BYTES)
		assert_equal(voice.submitted[17].data, POOL)
	end)

	it("stops a looping file that decodes to no audio, as the file's own failure, instead of seeking forever", function()
		local Player, decoder, voice = load_player(0)
		local stream = Player.open("silent.mp3", { loop = true })

		assert_equal(stream:file_failure(), "it decodes to no audio")
		assert_equal(stream:failure(), nil)
		assert_equal(#voice.submitted, 0)

		stream:update(0.016)
		assert_equal(#decoder.seeks, 1)
	end)

	it("stops a looping file that cannot go back to its start, as the file's own failure", function()
		local Player, decoder = load_player(0.5)
		decoder.refuse_seek = true
		local stream = Player.open("a.mp3", { loop = true })

		stream:update(0.016)

		assert_equal(stream:file_failure(), "it could not go back to its start to loop")
		assert_equal(stream:failure(), nil)
	end)

	it("keeps looping a file shorter than one buffer", function()
		local Player, decoder, voice = load_player(0.1)
		local stream = Player.open("short.mp3", { loop = true })

		for _ = 1, 10 do
			voice:play(2)
			stream:update(0.016)
		end

		assert_equal(stream:file_failure(), nil)
		assert_equal(#decoder.seeks > 5, true)
	end)

	it("marks the file's last buffer, and ends once it has played", function()
		local Player, _, voice = load_player(1)
		local stream = Player.open("a.mp3")
		stream:update(0.016)

		assert_equal(#voice.submitted, 4)
		assert_equal(voice.submitted[4].last, true)
		assert_equal(stream:ended(), false)

		voice:play(4)

		assert_equal(stream:ended(), true)
	end)

	it("stands at the song's end once it has ended, although XAudio2 then counts from 0 again", function()
		local Player, _, voice = load_player(0.75)
		local stream = Player.open("a.mp3")
		stream:update(0.1)
		voice:play(3)
		voice.played = 0

		assert_equal(stream:position(), 0.75)
		assert_deep_equal({ stream:queued_seconds() }, { 0, true })
	end)

	it("tells how much of the song is queued, and that its end is among it once the last buffer is", function()
		local Player, _, voice = load_player(5)
		local stream = Player.open("a.mp3", { start_position = 1 })
		for _ = 1, 6 do
			stream:update(0.016)
		end
		voice:play(2)

		assert_deep_equal({ stream:queued_seconds() }, { 3, false })

		stream:update(0.016)

		assert_deep_equal({ stream:queued_seconds() }, { 3.5, true })
	end)

	it("counts what is queued only up to the end of the pass playing now, once looping is turned off", function()
		local Player, _, voice = load_player(1)
		local stream = Player.open("a.mp3", { loop = true })
		voice:play(2)
		stream:update(0.016)
		stream:update(0.016)
		assert_deep_equal({ stream:queued_seconds() }, { 1, false })

		stream:set_loop(false)

		assert_deep_equal({ stream:queued_seconds() }, { 0.5, true })
	end)

	it("loops back to the file's start without ever marking a last buffer", function()
		local Player, decoder, voice = load_player(1)
		local stream = Player.open("a.mp3", { loop = true })

		for _ = 1, 4 do
			voice:play(2)
			stream:update(0.016)
		end

		assert_deep_equal(decoder.seeks, { 0, 0 })
		for _, buffer in ipairs(voice.submitted) do
			assert_equal(buffer.last, false)
		end
		assert_equal(stream:ended(), false)
	end)

	it("starts partway in, and reports positions from there", function()
		local Player, decoder, voice = load_player(60)
		local stream = Player.open("a.mp3", { start_position = 30 })

		voice:play(2)

		assert_deep_equal(decoder.seeks, { 30 })
		assert_equal(stream:position(), 30.5)
	end)

	it("starts a song over when Windows refuses the position it stopped at, and counts from there", function()
		for _, loop in ipairs({ true, false }) do
			local Player, decoder, voice = load_player(60)
			decoder.refuse_seek = true
			local stream = Player.open("a.mp3", { start_position = 30, loop = loop })

			assert_equal(stream.refused_position, 30)
			assert_equal(stream:position(), 0)
			voice:play(2)
			assert_equal(stream:position(), 0.5)
			assert_equal(stream:file_failure(), nil)
			assert_equal(decoder.closed, false)
		end
	end)

	it("still fails a file with no audio to read when Windows refuses the position it stopped at", function()
		local Player, decoder = load_player(0)
		decoder.refuse_seek = true
		assert_equal(Player.open("a.mp3", { start_position = 30, loop = true }):file_failure() ~= nil, true)
		assert_equal(Player.open("a.mp3", { start_position = 30 }):ended(), true)
	end)

	it("sets the voice to gain times fade, and fades on an equal-power curve", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3", { gain = 0.5, fade = 0 })

		stream:fade_to(1, 2)
		stream:update(1)

		assert_equal(math.abs(voice.volumes[#voice.volumes] - 0.5 * math.sqrt(0.5)) < 1e-9, true, tostring(voice.volumes[#voice.volumes]))

		stream:update(1)
		stream:set_gain(0.25)

		assert_equal(voice.volumes[#voice.volumes], 0.25)
		assert_equal(stream:fading(), false)
	end)

	it("counts an underrun when the queue ran dry before the file's end", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")

		voice:play(2)
		stream:update(0.016)

		assert_equal(stream.underruns, 1)
	end)

	it("neither refills nor counts a stall while paused, and plays on after resuming", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")
		local stops = 0
		function voice.stop()
			stops = stops + 1
			return true
		end

		stream:pause()
		for _ = 1, 30 do
			stream:update(0.1)
		end

		assert_equal(stops, 1)
		assert_equal(#voice.submitted, 2)
		assert_equal(stream:failure(), nil)

		stream:resume()
		stream:update(0.1)

		assert_equal(stream.paused, false)
		assert_equal(#voice.submitted, 4)
	end)

	it("reports a failure when queued audio stops playing for 2 seconds", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")

		for _ = 1, 10 do
			voice:play(1)
			stream:update(0.1)
		end
		assert_equal(stream:failure(), nil)

		for _ = 1, 21 do
			stream:update(0.1)
		end

		assert_equal(stream:failure(), "the voice stopped playing with audio queued")
	end)

	it("fails only the song when XAudio2 refuses a buffer while the engine works", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")

		voice.refuse_submit = true
		stream:update(0.016)

		assert_equal(stream:failure(), nil)
		assert_equal(stream:file_failure(), "submitting audio failed with 0x80070057")
	end)

	it("fails only the song when XAudio2 refuses its volume while the engine works", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")

		voice.refuse_volume = true
		stream:set_gain(0.5)

		assert_equal(stream:failure(), nil)
		assert_equal(stream:file_failure(), "XAudio2 refused a call")
	end)

	it("reports the engine's failure when a refused call comes from a failed engine", function()
		local Player, _, voice, _, xaudio = load_player(60)
		local stream = Player.open("a.mp3")

		xaudio.engine_failure = "submitting audio failed with 0x88960004"
		voice.refuse_submit = true
		stream:update(0.016)

		assert_equal(stream:failure(), "submitting audio failed with 0x88960004")
	end)

	it("turns down a format XAudio2 can never play before asking for a voice or a pool", function()
		local Player, decoder, _, _, xaudio = load_player(60)
		local asked = false
		xaudio.unplayable = "XAudio2 cannot play 2 channel(s) at 384000 Hz"
		xaudio.create_voice = function() asked = true end

		assert_deep_equal({ Player.open("a.mp3") }, { nil, "XAudio2 cannot play 2 channel(s) at 384000 Hz" })
		assert_equal(asked, false)
		assert_equal(decoder.closed, true)
		assert_equal(Player.pool_bytes(), 0)
	end)

	it("does not call a voice refused when the engine itself is unavailable", function()
		local Player, _, _, _, xaudio = load_player(60)
		xaudio.create_voice = function() return nil, "creating the output failed", false end

		assert_deep_equal({ Player.open("a.mp3") }, { nil, "creating the output failed", false })
	end)

	it("wraps a looping stream's position at the song's real end, whatever length Windows gives", function()
		for _, windows_duration in ipairs({ 0.75, 1, 1.5 }) do
			local Player, decoder, voice = load_player(1)
			decoder.duration = windows_duration
			local stream = Player.open("a.mp3", { loop = true })

			local positions = {}
			for index = 1, 10 do
				positions[index] = stream:position()
				voice:play(1)
				stream:update(0.016)
			end

			assert_deep_equal(positions, { 0, 0.25, 0.5, 0.75, 0, 0.25, 0.5, 0.75, 0, 0.25 }, "Windows gives " .. windows_duration)
		end
	end)

	it("counts a looping stream's position from the song's start again after it started partway in", function()
		local Player, decoder, voice = load_player(1)
		decoder.duration = 0.75
		local stream = Player.open("a.mp3", { loop = true, start_position = 0.5 })

		local positions = {}
		for index = 1, 4 do
			positions[index] = stream:position()
			voice:play(1)
			stream:update(0.016)
		end

		assert_deep_equal(positions, { 0.5, 0.75, 0, 0.25 })
	end)

	it("knows the song's real length once a whole pass has played, and not after a pass that started partway in", function()
		local Player, decoder, voice = load_player(1)
		decoder.duration = 1.5
		local stream = Player.open("a.mp3", { loop = true, start_position = 0.5 })
		assert_equal(stream.duration, 1.5)

		voice:play(2)
		stream:update(0.016)
		assert_equal(stream.duration, 1.5)

		voice:play(2)
		stream:update(0.016)
		voice:play(2)
		stream:update(0.016)
		assert_equal(stream.duration, 1)
	end)

	it("knows how long a looping stream has to its next pass once that is queued, whatever length Windows gives", function()
		local Player, decoder, voice = load_player(6)
		decoder.duration, decoder.duration_is_estimate = 3, true
		local stream = Player.open("a.mp3", { loop = true })
		for _ = 1, 8 do
			stream:update(0.016)
		end
		assert_equal(stream:seconds_to_next_pass(), nil)

		voice:play(12)
		for _ = 1, 8 do
			stream:update(0.016)
		end
		assert_equal(stream:position(), 3)
		assert_equal(stream:seconds_to_next_pass(), 3)
	end)

	it("knows how long a looping stream has to its next pass at any place once a whole pass has played", function()
		local Player, decoder, voice = load_player(6)
		decoder.duration, decoder.duration_is_estimate = 3, true
		local stream = Player.open("a.mp3", { loop = true })
		for _ = 1, 24 do
			voice:play(1)
			stream:update(0.016)
		end

		assert_equal(stream:position(), 0)
		assert_equal(stream:seconds_to_next_pass(), 6)
	end)

	it("knows how long a song that does not loop has left once its last buffer is queued", function()
		local Player, decoder, voice = load_player(6)
		decoder.duration, decoder.duration_is_estimate = 3, true
		local stream = Player.open("a.mp3")
		assert_equal(stream:seconds_to_next_pass(), nil)

		voice:play(2)
		for _ = 1, 4 do
			stream:update(0.016)
		end
		voice:play(8)
		for _ = 1, 8 do
			stream:update(0.016)
		end
		assert_equal(stream:seconds_to_next_pass(), 6 - stream:position())
	end)

	-- Returns a stream whose length of 3 seconds is an estimate, with its decoder and voice.
	-- Its count is over after `steps` steps and finds `seconds`, or nothing with nil.
	local function open_counting(steps, seconds, opts)
		local Player, decoder, voice = load_player(6)
		local count = { steps = 0, closed = 0 }
		function count.step(self)
			self.steps = self.steps + 1
			if self.steps < steps then
				return false
			end
			return true, seconds
		end
		function count.close(self) self.closed = self.closed + 1 end
		decoder.duration, decoder.duration_is_estimate, decoder.count = 3, true, count
		return Player.open("a.mp3", opts), decoder, voice
	end

	local function update_times(stream, updates)
		for _ = 1, updates do
			stream:update(0.016)
		end
	end

	it("takes the counted length in place of an estimate, one step on each update, and then closes the count", function()
		local stream, decoder = open_counting(2, 6, { loop = true })
		update_times(stream, 2) -- The first one only opens the file.
		assert_deep_equal({ decoder.count.steps, stream.duration, stream.is_counting }, { 1, 3, true })
		assert_equal(stream:seconds_to_next_pass(), nil)

		update_times(stream, 5)

		assert_deep_equal({ decoder.count.steps, stream.duration, stream.is_counting }, { 2, 6, false })
		assert_equal(stream:seconds_to_next_pass(), 6)
		assert_deep_equal({ decoder.counts_started, decoder.count.closed }, { 1, 1 })
	end)

	it("keeps the estimate when the count fails or its file does not open, and does not try again", function()
		local stream, decoder = open_counting(1, nil)
		update_times(stream, 5)
		assert_deep_equal({ stream.duration, stream.duration_is_real, stream.is_counting }, { 3, false, false })
		assert_deep_equal({ decoder.counts_started, decoder.count.steps, decoder.count.closed }, { 1, 1, 1 })

		stream, decoder = open_counting(1, 6)
		decoder.count = nil
		update_times(stream, 5)
		assert_deep_equal({ stream.duration, stream.duration_is_real, stream.is_counting }, { 3, false, false })
		assert_equal(decoder.counts_started, 1)
	end)

	it("counts on where it was after a pause, and after a new voice", function()
		local stream, decoder = open_counting(4, 6)
		update_times(stream, 3)

		stream:pause()
		update_times(stream, 5)
		assert_equal(decoder.count.steps, 2)
		stream:detach()
		update_times(stream, 5)
		assert_deep_equal({ decoder.count.steps, decoder.count.closed }, { 2, 0 })

		assert_equal(stream:resume(), true)
		update_times(stream, 2)
		assert_deep_equal({ decoder.counts_started, stream.duration, decoder.count.closed }, { 1, 6, 1 })
	end)

	it("closes a count under way with its stream", function()
		local stream, decoder = open_counting(100, 6)
		update_times(stream, 2)

		stream:destroy()

		assert_equal(decoder.count.closed, 1)
	end)

	it("goes by a length that is no estimate at once, without a count", function()
		local Player, decoder = load_player(6)
		local stream = Player.open("a.m4a", { loop = true })

		assert_equal(stream:seconds_to_next_pass(), 6)
		update_times(stream, 3)
		assert_equal(decoder.counts_started, nil)
	end)

	it("loops once looping is turned on while it plays", function()
		local Player, decoder, voice = load_player(1)
		local stream = Player.open("a.mp3")

		assert_equal(stream:set_loop(true), true)
		for _ = 1, 4 do
			voice:play(2)
			stream:update(0.016)
		end

		assert_deep_equal(decoder.seeks, { 0, 0 })
		for _, buffer in ipairs(voice.submitted) do
			assert_equal(buffer.last, false)
		end
		assert_equal(stream:position(), 0)
	end)

	it("refuses to loop once the file's last buffer is queued, and ends as before", function()
		local Player, _, voice = load_player(1)
		local stream = Player.open("a.mp3")
		stream:update(0.016)

		assert_equal(stream:set_loop(true), false)
		voice:play(4)

		assert_equal(stream:ended(), true)
	end)

	it("plays to its end once looping is turned off, with positions still within the file", function()
		local Player, _, voice = load_player(1)
		local stream = Player.open("a.mp3", { loop = true })
		voice:play(2)
		stream:update(0.016)
		voice:play(4)
		stream:update(0.016)

		assert_equal(stream:set_loop(false), true)
		for _ = 1, 4 do
			voice:play(2)
			stream:update(0.016)
		end

		assert_equal(voice.submitted[#voice.submitted].last, true)
		assert_equal(stream:ended(), true)
		assert_equal(stream:position(), 1)
	end)

	it("ends at the end of the pass it is in once looping is turned off after its next pass was queued", function()
		local Player, _, voice = load_player(1)
		local stream = Player.open("a.mp3", { loop = true })
		voice:play(2)
		stream:update(0.016)
		stream:update(0.016)
		local submitted = #voice.submitted

		assert_equal(stream:set_loop(false), true)
		voice:play(1)
		stream:update(0.016)
		assert_equal(stream:ended(), false)

		voice:play(1)
		stream:update(0.016)
		assert_equal(stream:ended(), true)
		assert_equal(#voice.submitted, submitted)
	end)

	it("loops on when looping is turned back on before the pass it is in ends", function()
		local Player, _, voice = load_player(1)
		local stream = Player.open("a.mp3", { loop = true })
		voice:play(2)
		stream:update(0.016)
		stream:update(0.016)
		local submitted = #voice.submitted

		stream:set_loop(false)
		assert_equal(stream:set_loop(true), true)
		voice:play(2)
		stream:update(0.016)

		assert_equal(stream:ended(), false)
		assert_equal(#voice.submitted > submitted, true)
	end)

	it("asks for a voice that plays through the song's effects setup, or through none", function()
		local Player, _, voice = load_player(60)

		Player.open("a.mp3")
		assert_deep_equal(voice.created_with, {})

		Player.open("b.mp3", { effects = "eq+reverb" })
		assert_deep_equal(voice.created_with, { effects = "eq+reverb" })
	end)

	it("sets a voice's speed before it starts, and leaves a song at its own speed untouched", function()
		local Player, _, voice = load_player(60)
		Player.open("a.mp3")
		assert_deep_equal(voice.speeds, {})

		local FasterPlayer, _, faster_voice = load_player(60)
		local stream = FasterPlayer.open("b.mp3", { speed = 1.25 })
		assert_equal(faster_voice.started_at_speed, 1.25)
		assert_equal(stream:speed(), 1.25)
	end)

	it("changes a stream's speed only when it differs", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")

		stream:set_speed(1)
		stream:set_speed(1.5)
		stream:set_speed(1.5)

		assert_deep_equal(voice.speeds, { 1.5 })
	end)

	it("moves a stream to another effects setup only when its setup changes", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3", { effects = "reverb" })

		stream:set_effects("reverb")
		stream:set_effects("eq")
		stream:set_effects("eq")
		stream:set_effects(nil)

		assert_deep_equal(voice.outputs, { "eq", false })
		assert_equal(stream:effects_setup(), nil)
	end)

	it("crossfades to another effects setup over the seconds given, and ends the crossfade once they have passed", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3", { effects = "1/reverb" })

		stream:set_effects("2/echo", 2)
		assert_deep_equal(voice.crossfades, { "2/echo" })
		assert_equal(stream:effects_setup(), "2/echo")

		stream:update(1)
		assert_deep_equal(voice.mixes, { 0.5 })
		assert_equal(voice.ended, 0)

		stream:update(1)
		assert_equal(voice.ended, 1)
		assert_deep_equal(voice.outputs, {})
	end)

	it("ends a crossfade under way before the next one starts", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3", { effects = "1/reverb" })
		stream:set_effects("2/echo", 2)
		stream:update(0.5)

		stream:set_effects("1/reverb", 2)

		assert_equal(voice.ended, 1)
		assert_deep_equal(voice.crossfades, { "2/echo", "1/reverb" })
	end)

	it("switches effects at once when the engine cannot crossfade them, without failing the song", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")
		voice.refuse_crossfade = true

		stream:set_effects("2/echo", 2)

		assert_deep_equal(voice.outputs, { "2/echo" })
		assert_equal(stream:file_failure(), nil)
		assert_equal(stream:failure(), nil)
	end)

	it("glides to a new speed over the seconds given", function()
		local Player, _, voice = load_player(60)
		local stream = Player.open("a.mp3")

		stream:set_speed(1.5, 2)
		assert_deep_equal(voice.speeds, {})
		assert_equal(stream:speed(), 1.5)

		stream:update(1)
		stream:update(1)
		stream:update(1)

		assert_deep_equal(voice.speeds, { 1.25, 1.5 })
	end)

	it("reports a fade's level, the level it moves to, and its seconds left, and no target once it is still", function()
		local Player = load_player(60)
		local stream = Player.open("a.mp3", { fade = 0 })
		stream:fade_to(1, 2)
		stream:update(0.5)

		local level, target, seconds_left = stream:fade_state()
		assert_equal(level > 0 and level < 1, true, tostring(level))
		assert_equal(target, 1)
		assert_equal(seconds_left, 1.5)

		stream:update(2)
		level, target, seconds_left = stream:fade_state()
		assert_equal(level, 1)
		assert_equal(target, nil)
		assert_equal(seconds_left, 0)
	end)

	it("finishes a fade at once after a frame gap longer than the fade", function()
		local Player = load_player(60)
		local stream = Player.open("a.mp3", { fade = 1 })

		stream:fade_to(0, 2)
		stream:update(1000)

		assert_equal(stream.fade, 0)
		assert_equal(stream:fading(), false)
	end)

	describe("on a rebuilt engine", function()
		-- Opens a stream of `seconds`, fills its queue, plays `frames` of it, and moves it to a new voice.
		-- Returns the stream, the new voice, the player's fakes, and the decoder.
		local function moved_stream(seconds, frames, opts)
			local Player, decoder, voice, freed, xaudio = load_player(seconds)
			local stream = Player.open("a.mp3", opts)
			for _ = 1, 7 do
				stream:update(0.1)
			end
			voice.played = frames
			voice.queue = voice.queue - math.floor(frames / 250)
			stream:detach()
			assert_equal(voice.destroyed, true)
			assert_equal(stream:position(), frames / 1000 + (opts and opts.start_position or 0))
			assert_equal(stream:resume(), true)
			return stream, xaudio.voices[2], xaudio, decoder, freed
		end

		it("queues what it had left from the very sample it stopped at, in the middle of a buffer and on its edge", function()
			for _, case in ipairs({ { 600, 2, 400 }, { 500, 2, 0 }, { 0, 0, 0 } }) do
				local frames, first_slot, skipped_bytes = case[1], case[2], case[3]
				local stream, voice, _, decoder = moved_stream(60, frames)

				assert_equal(#voice.submitted, 16 - first_slot, frames)
				assert_equal(voice.submitted[1].data, POOL + first_slot * SLOT_BYTES + skipped_bytes, frames)
				assert_equal(voice.submitted[1].bytes, SLOT_BYTES - skipped_bytes, frames)
				assert_equal(voice.submitted[2].data, POOL + (first_slot + 1) * SLOT_BYTES, frames)
				assert_equal(voice.submitted[2].bytes, SLOT_BYTES, frames)
				assert_equal(voice.started, true)
				assert_deep_equal(decoder.seeks, {})
				assert_equal(stream:position(), frames / 1000)
			end
		end)

		it("goes on counting its position, its passes, and its real length from the song's start", function()
			-- Windows gives this 3-second song a length of 2 seconds.
			local Player, decoder, voice, _, xaudio = load_player(3)
			decoder.duration = 2
			local stream = Player.open("a.mp3", { loop = true })
			for _ = 1, 7 do
				stream:update(0.1)
			end
			voice:play(5)
			for _ = 1, 3 do
				stream:detach()
				assert_equal(stream:resume(), true)
			end
			assert_equal(#xaudio.voices, 4)
			assert_equal(stream:position(), 1.25)
			assert_equal(stream:seconds_to_next_pass(), 1.75)

			xaudio.voices[4]:play(9)

			assert_equal(stream:position(), 0.5)
			assert_equal(stream.duration, 3)
		end)

		it("still ends with the file's last buffer, or with the pass it was in once looping is off", function()
			local stream, voice = moved_stream(1, 500)
			assert_equal(voice.submitted[#voice.submitted].last, true)
			assert_equal(voice.submitted[1].last, false)
			assert_equal(stream:ended(), false)
			assert_deep_equal({ stream:queued_seconds() }, { 0.5, true })
			voice:play(2)
			assert_equal(stream:ended(), true)

			local looping, new_voice_of_it = moved_stream(3, 1000, { loop = true })
			looping:set_loop(false)
			new_voice_of_it:play(7)
			assert_equal(looping:ended(), false)
			new_voice_of_it:play(1)
			assert_equal(looping:ended(), true)
		end)

		it("starts silent at its speed and without effects, and forgets the old engine's failure", function()
			local Player, _, voice, _, xaudio = load_player(60)
			local stream = Player.open("a.mp3", { gain = 0.5, speed = 1, effects = "2/eq" })
			stream:fade_to(0.5, 10)
			stream:set_speed(1.5, 10)
			xaudio.engine_failure = "submitting audio failed with 0x88960004"
			stream:update(0.1)
			assert_equal(stream:failure(), xaudio.engine_failure)

			stream:detach()
			xaudio.engine_failure = nil
			stream:set_gain(0.8)
			stream:resume()

			local moved = xaudio.voices[2]
			assert_equal(voice.destroyed, true)
			assert_equal(stream:failure(), nil)
			assert_deep_equal(moved.volumes, { 0 })
			assert_equal(moved.started_at_speed, 1.5)
			assert_equal(moved.created_with, nil)
			assert_equal(stream:effects_setup(), nil)
			assert_equal(stream:fading(), false)

			stream:fade_to(1, 0)
			assert_equal(moved.volumes[2], 0.8)
		end)

		it("queues the buffer that the dead engine refused, so none of the song is skipped", function()
			for _, seconds in ipairs({ 60, 0.75 }) do
				local Player, _, voice, _, xaudio = load_player(seconds)
				local stream = Player.open("a.mp3")
				local submit = voice.submit
				voice.submit = function(self, data, bytes, last)
					if #self.submitted == 2 then
						xaudio.engine_failure = "submitting audio failed with 0x88960004"
						return false
					end
					return submit(self, data, bytes, last)
				end
				stream:update(0.1)
				assert_equal(stream:failure(), xaudio.engine_failure)
				voice:play(1)

				stream:detach()
				xaudio.engine_failure = nil
				stream:resume()

				local moved = xaudio.voices[2].submitted
				assert_equal(#moved, 2, seconds)
				assert_deep_equal(moved[2], { data = POOL + 2 * SLOT_BYTES, bytes = SLOT_BYTES, last = seconds == 0.75 }, seconds)
			end
		end)

		-- A voice that starts after the audio output was lost counts from 0 again, with its queue as it was.
		local function start_on_dead_engine(stream, voice)
			local start = voice.start
			voice.start = function(self)
				self.played = 0
				return start(self)
			end
			assert_equal(stream:resume(), true)
		end

		it("keeps the place of a paused stream that starts on a dead engine, on its first voice and on a later one", function()
			for _, has_moved in ipairs({ false, true }) do
				local Player, _, voice, _, xaudio = load_player(60)
				local stream = Player.open("a.mp3")
				for _ = 1, 7 do
					stream:update(0.1)
				end
				if has_moved then
					stream:detach()
					stream:resume()
					voice = xaudio.voices[2]
				end
				voice:play(5)
				stream:pause()

				start_on_dead_engine(stream, voice)

				assert_equal(stream:position(), 1.25)
				assert_equal(stream:failure(), "the voice lost count of what it played")
				local submitted = #voice.submitted
				stream:update(0.1)
				assert_equal(#voice.submitted, submitted)

				stream:detach()
				stream:resume()
				local moved = xaudio.voices[#xaudio.voices]
				assert_equal(stream:position(), 1.25)
				assert_equal(stream:failure(), nil)
				assert_equal(moved.submitted[1].data, POOL + 5 * SLOT_BYTES)
				assert_equal(#moved.submitted, 11)
				moved:play(1)
				assert_equal(stream:position(), 1.5)
			end
		end)

		it("keeps everything that goes by the place when a voice starts on a dead engine", function()
			local Player, _, voice = load_player(3, nil, function(memory) return (memory - POOL + 200) / 100000 end)
			local stream = Player.open("a.mp3", { loop = true })
			for _ = 1, 7 do
				stream:update(0.1)
			end
			voice:play(13)
			assert_equal(stream:position(), 0.25)
			local level, seconds_left, queued = stream:level(), stream:seconds_to_next_pass(), stream:queued_seconds()
			stream:pause()

			start_on_dead_engine(stream, voice)

			assert_equal(stream:position(), 0.25)
			assert_equal(stream:level(), level)
			assert_equal(stream:seconds_to_next_pass(), seconds_left)
			assert_equal(stream:queued_seconds(), queued)
			assert_equal(stream.duration, 3)
			assert_equal(stream:ended(), false)
		end)

		it("counts a voice that lost count as failed, also when the song had queued its end or was to stop looping", function()
			for _, loop in ipairs({ false, true }) do
				local Player, _, voice = load_player(3)
				local stream = Player.open("a.mp3", { loop = loop })
				for _ = 1, 7 do
					stream:update(0.1)
				end
				voice:play(8)
				stream:set_loop(false)
				stream:pause()

				start_on_dead_engine(stream, voice)
				stream:update(0.1)

				assert_equal(stream:ended(), false, loop)
				assert_equal(stream:position(), 2, loop)
				assert_equal(stream:queued_seconds(), 1, loop)
				assert_equal(stream:failure(), "the voice lost count of what it played", loop)
			end
		end)

		it("does nothing while it has no voice, and stays as it was when it is refused one", function()
			local Player, _, voice, freed, xaudio = load_player(60)
			local stream = Player.open("a.mp3")
			voice:play(1)
			stream:detach()
			stream:detach()
			stream:update(5)
			xaudio.refuses_voices = true

			local resumed, reason, refused_voice = stream:resume()

			assert_deep_equal({ resumed, reason, refused_voice }, { false, "creating a voice failed", true })
			assert_equal(stream:position(), 0.25)
			assert_equal(stream:audible_level(), 0)
			assert_equal(stream:failure() or stream:file_failure(), nil)
			assert_equal(#freed, 0)

			stream:destroy()
			assert_deep_equal(freed, { POOL })
			assert_equal(Player.pool_bytes(), 0)
		end)
	end)

	it("frees everything once when destroyed twice", function()
		local Player, _, _, freed = load_player(60)
		local stream = Player.open("a.mp3")

		stream:destroy()
		stream:destroy()

		assert_deep_equal(freed, { POOL })
		assert_equal(Player.pool_bytes(), 0)
	end)
end)
