-- Plays songs inside the game: each stream is a Media Foundation decoder feeding an XAudio2 voice.
-- A stream decodes into a fixed pool of buffers on the Windows heap, allocated once per stream, so playing never grows the Lua heap.
-- The pool keeps several seconds queued, so the music plays on while the game's thread stalls, as it can during loading.
-- A stream's volume is its gain times its fade. The gain follows settings such as the sliders, and the fade shapes fades and crossfades.
-- A stream outlives the engine it plays on.
-- Stream:detach() gives up its voice, and Stream:resume() then plays on from the same sample through a new one.

local Player = {}

-- The audio each pool slot holds. With SLOT_COUNT it sets how long the queue lasts through a stall.
-- With FILLS_PER_UPDATE it sets how much one update can refill, half a second, far more than one frame plays.
local CHUNK_SECONDS = 0.25
local SLOT_COUNT = 16 -- 4 seconds queued, well under the 64 buffers an XAudio2 voice can queue.
local START_SLOTS = 2 -- Queued before a stream starts, so it never starts starved.
local FILLS_PER_UPDATE = 2 -- Spreads decoding over frames, so no single frame pays for a whole refill.

-- The music's level is measured in blocks this long as it is decoded, for the debug overlay's meter.
-- The ring keeps every block still queued, so the block playing now is always in it.
local METER_BLOCK_SECONDS = 0.05
local METER_RING = math.ceil(SLOT_COUNT * CHUNK_SECONDS / METER_BLOCK_SECONDS) + 2

-- A stream whose voice has queued audio but plays nothing for this long has lost its audio device.
local STALL_SECONDS = 2

local _os = (Mods and Mods.lua and Mods.lua.os) or (not Mods and os) or nil

local NativeFfi = nil
local MediaDecoder = nil
local XAudio = nil
local pool_bytes = 0
local slowest_fill_ms = 0
local last_open_ms = 0

local function clock()
	return _os and _os.clock and _os.clock() or 0
end

-- `native_ffi`, `media_decoder`, and `xaudio` are loaded and initialized modules.
function Player.init(native_ffi, media_decoder, xaudio)
	NativeFfi = native_ffi
	MediaDecoder = media_decoder
	XAudio = xaudio
end

function Player.available()
	return MediaDecoder ~= nil and MediaDecoder.available() and XAudio.available()
end

-- Why Player.available() is false, or nil.
function Player.error()
	if not MediaDecoder then
		return "player.lua is not initialized"
	end
	return MediaDecoder.error() or XAudio.error()
end

-- Recreates the XAudio2 engine on next use, after a stream failed. Detach or destroy every stream first.
function Player.reset()
	XAudio.shutdown()
end

-- True when Player.available() is false only for a reason that can pass, such as having no audio output.
-- Player.reset() followed by Player.available() tries again.
function Player.can_retry()
	return MediaDecoder ~= nil and MediaDecoder.available() and XAudio.can_retry()
end

-- Why the XAudio2 engine stopped working, or nil. It stays set after the stream that ran into it is gone.
function Player.engine_failure()
	return XAudio.failure()
end

-- Sets effect profile `profile`'s reverb, as Reverb.native() gives its parameters.
function Player.set_reverb(profile, parameters)
	return XAudio.set_reverb(profile, parameters)
end

-- Sets effect profile `profile`'s EQ, as Equalizer.native() gives its parameters.
function Player.set_eq(profile, parameters)
	return XAudio.set_eq(profile, parameters)
end

-- Sets effect profile `profile`'s echo, as Echo.native() gives its parameters.
function Player.set_echo(profile, parameters)
	return XAudio.set_echo(profile, parameters)
end

-- Frees the effects voices that no song has used for a while. Call on every update.
function Player.free_idle_effects(dt)
	XAudio.free_idle_effects(dt)
end

-- Why songs with effects play without them, or nil.
function Player.effects_error()
	return XAudio.effects_error()
end

-- Bytes held by every open stream's pool, for logging.
function Player.pool_bytes()
	return pool_bytes
end

-- The slowest refill so far in milliseconds, for logging.
function Player.slowest_fill_ms()
	return slowest_fill_ms
end

-- How long the last Player.open() took in milliseconds, for logging.
-- Opening runs on the game's thread, so a slow drive or a large file can stall a frame.
function Player.last_open_ms()
	return last_open_ms
end

local Stream = {}
Stream.__index = Stream

-- Equal power: a fade out and a fade in of the same length keep the combined loudness steady.
local function shaped(from, to, progress)
	if to > from then
		return from + (to - from) * math.sin(progress * math.pi / 2)
	end
	return from + (to - from) * (1 - math.cos(progress * math.pi / 2))
end

-- Takes the result of a voice call. A failed call fails the stream for an engine failure, and otherwise only this song.
local function voice_ok(self, ok)
	if ok then
		return true
	end

	if XAudio.failure() then
		self.failed = self.failed or XAudio.failure()
	else
		self.file_failed = self.file_failed or self.voice:failure() or "XAudio2 refused a call"
	end
	return false
end

-- A detached stream has no voice to set, and gets its volume with its next one.
local function apply_volume(self)
	if self.voice then
		voice_ok(self, self.voice:set_volume(self.gain * self.fade))
	end
end

-- Samples played since the stream started, across every voice it has had. It never goes back.
local function samples_played(self)
	if not self.voice then
		return self.furthest_played
	end
	-- XAudio2 counts from 0 again once the file's last buffer has played, so the count is read before the queue tells whether it has.
	local played = self.detached_at + self.voice:samples_played()
	if self.finishing and self.voice:queued() == 0 then
		played = self.queued_frames
	end
	-- A voice started after its audio output was lost counts from 0 again too, while its queue stays where it was.
	-- Its count tells nothing about the song's place any more, so the stream needs a new voice.
	if played < self.furthest_played then
		self.failed = self.failed or "the voice lost count of what it played"
		return self.furthest_played
	end
	self.furthest_played = played
	return played
end

-- Measures a decoded buffer's peaks block by block, continuing the block the last buffer left open.
-- Blocks are counted in frames since the stream started, the same count the voice reports as played.
local function measure(self, memory, bytes)
	if not NativeFfi.peak_int16 then
		return
	end

	local frames = math.floor(bytes / self.block_align)
	local done = 0
	while done < frames do
		local take = math.min(frames - done, self.meter_block_frames - self.meter_frames)
		local peak = NativeFfi.peak_int16(memory + done * self.block_align, take * self.channels)
		self.meter_peak = math.max(self.meter_peak, peak)
		self.meter_frames = self.meter_frames + take
		done = done + take

		if self.meter_frames == self.meter_block_frames then
			self.meter_ring[self.meter_blocks % METER_RING + 1] = self.meter_peak
			self.meter_blocks = self.meter_blocks + 1
			self.meter_peak = 0
			self.meter_frames = 0
		end
	end
end

-- Follows the voice into the pass playing now. Returns the samples played.
-- Frames count from the stream's start, as the voice's samples played do.
-- A pass read from the file's start to its end gives the song's real length, also when that could not be counted.
local function follow_passes(self)
	local played = samples_played(self)
	while self.pass_ends[1] and self.pass_ends[1] <= played do
		local pass_end = table.remove(self.pass_ends, 1)
		if self.pass_start_position == 0 then
			self.duration = (pass_end - self.pass_start_frame) / self.sample_rate
			self.duration_is_real = true
		end
		self.pass_start_frame = pass_end
		self.pass_start_position = 0
	end
	return played
end

-- The frame at which the pass playing now ends, if that end is queued already, else nil.
local function queued_pass_end(self)
	follow_passes(self)
	return self.pass_ends[1]
end

-- Decodes up to `max_fills` buffers into free pool slots and queues them.
local function fill(self, max_fills)
	local started = clock()
	local fills = 0

	while fills < max_fills and not self.finishing and not self.end_frame and not self.failed and not self.file_failed do
		-- A slot is free once the buffer last written to it has played, which holds while the queue is not full.
		if self.voice:queued() >= SLOT_COUNT then
			break
		end

		local slot = self.pool + (self.submitted % SLOT_COUNT) * self.slot_bytes
		local bytes = self.decoder:read_into(slot, self.slot_bytes)
		local pass_end = nil

		if self.loop and self.decoder:at_end() then
			pass_end = self.queued_frames + bytes / self.block_align
			-- The rest of this buffer continues from the file's start, so looping adds no gap between the file's end and its start.
			-- Silence the file carries itself, such as an MP3's encoder padding, still plays.
			if not self.decoder:seek(0) then
				self.file_failed = "it could not go back to its start to loop"
				break
			end
			if bytes < self.slot_bytes then
				bytes = bytes + self.decoder:read_into(slot + bytes, self.slot_bytes - bytes)
			end

			-- A whole pass with nothing to queue means the file decodes to no audio, which would loop here forever in silence.
			if bytes == 0 then
				self.file_failed = "it decodes to no audio"
				break
			end
		end

		local last = not self.loop and self.decoder:at_end()

		if bytes > 0 then
			measure(self, slot, bytes)
			-- The buffer counts as queued even when a dead engine refuses it, since the next voice gets it then.
			local queued_slot = self.slots[self.submitted % SLOT_COUNT + 1]
			queued_slot.frame, queued_slot.bytes, queued_slot.last = self.queued_frames, bytes, last
			self.submitted = self.submitted + 1
			self.queued_frames = self.queued_frames + bytes / self.block_align
			if pass_end then
				-- Dropping the ends already played keeps the list short however long a song loops.
				follow_passes(self)
				self.pass_ends[#self.pass_ends + 1] = pass_end
			end
		end
		self.finishing = last

		if bytes == 0 or not voice_ok(self, self.voice:submit(slot, bytes, last)) then
			break
		end

		fills = fills + 1
	end

	slowest_fill_ms = math.max(slowest_fill_ms, (clock() - started) * 1000)
end

local function open_stream(path, opts)
	local decoder, err = MediaDecoder.open(path)
	if not decoder then
		return nil, err
	end

	-- Windows refuses a position past the length it gives, which is too short for some files, so the song can really have stopped there.
	-- The decoder still stands at the file's start then, so the song starts over instead of failing.
	local start_position = opts.start_position or 0
	local refused_position = nil
	if start_position > 0 and not decoder:seek(start_position) then
		refused_position = start_position
		start_position = 0
	end

	-- Checked before asking for a voice, since XAudio2 refuses such a voice every time, which would look like a failed engine.
	local format = decoder.format
	local format_error = XAudio.format_error(format)
	if format_error then
		decoder:close()
		return nil, format_error
	end

	-- Each slot holds whole frames, since Decoder:read_into() wants a multiple of the block size.
	local slot_bytes = math.floor(CHUNK_SECONDS * format.nAvgBytesPerSec / format.nBlockAlign) * format.nBlockAlign
	local pool = NativeFfi.alloc(slot_bytes * SLOT_COUNT)
	if not pool then
		decoder:close()
		return nil, "allocating the buffer pool failed"
	end

	local voice, refused_voice
	voice, err, refused_voice = XAudio.create_voice(format, { effects = opts.effects })
	if not voice then
		NativeFfi.free(pool)
		decoder:close()
		return nil, err, refused_voice
	end

	pool_bytes = pool_bytes + slot_bytes * SLOT_COUNT

	local slots = {}
	for index = 1, SLOT_COUNT do
		slots[index] = { frame = 0, bytes = 0, last = false }
	end

	local meter_ring = {}
	for index = 1, METER_RING do
		meter_ring[index] = 0
	end

	local self = setmetatable({
		decoder = decoder,
		voice = voice,
		pool = pool,
		slot_bytes = slot_bytes,
		slots = slots, -- What each pool slot holds: the frame it starts at, its bytes, and whether it is the file's last buffer.
		detached_at = 0, -- The samples played through earlier voices.
		furthest_played = 0, -- The most samples played that samples_played() has found.
		sample_rate = format.nSamplesPerSec,
		block_align = format.nBlockAlign,
		channels = format.nChannels or 2,
		meter_block_frames = math.max(1, math.floor(format.nSamplesPerSec * METER_BLOCK_SECONDS)),
		meter_ring = meter_ring,
		meter_blocks = 0,
		meter_peak = 0,
		meter_frames = 0,
		duration = decoder.duration, -- For some files an estimate, until count_length() or a whole pass gives the real length.
		duration_is_real = decoder.duration ~= nil and not decoder.duration_is_estimate,
		is_counting = decoder.duration_is_estimate == true, -- Whether count_length() is still to give the real length.
		length_count = nil, -- The decoder's count of that length, once its file is open.
		refused_position = refused_position, -- The position asked for when Windows refused it, so the song started over, or nil.
		loop = opts.loop == true,
		submitted = 0,
		queued_frames = 0,
		pass_ends = {}, -- The frames at which the queued passes end.
		pass_start_frame = 0, -- The frame at which the pass playing now began.
		pass_start_position = start_position, -- Where in the file that pass began, in seconds. Every pass but the first begins at 0.
		end_frame = nil,
		finishing = false,
		failed = nil,
		paused = false,
		gain = opts.gain or 1,
		fade = opts.fade or 1,
		effects = opts.effects,
		speed_ratio = opts.speed or 1, -- The speed it plays at, or glides to.
		speed_now = opts.speed or 1, -- The speed it plays at this moment.
		speed_ramp = nil, -- { from, seconds, elapsed } while the speed glides.
		effects_ramp = nil, -- { seconds, elapsed } while the effects crossfade.
		ramp = nil,
		underruns = 0,
		last_samples_played = 0,
		stalled_seconds = 0,
	}, Stream)

	-- The volume is set before the voice starts, since a new XAudio2 voice plays at volume 1 until told otherwise.
	-- The speed is too, so a song never starts at its normal speed for a moment.
	apply_volume(self)
	if self.speed_ratio ~= 1 then
		voice_ok(self, voice:set_speed(self.speed_ratio))
	end
	fill(self, START_SLOTS)
	voice_ok(self, voice:start())

	return self
end

local function stop_counting(self)
	self.is_counting = false
	if self.length_count then
		self.length_count:close()
		self.length_count = nil
	end
end

-- Counts a little further on each update, for a song whose length Windows only estimates.
-- Opening the file for the count takes an update of its own.
local function count_length(self)
	if not self.is_counting then
		return
	end

	if not self.length_count then
		self.length_count = self.decoder:count_length()
		self.is_counting = self.length_count ~= nil
		return
	end

	local is_over, seconds = self.length_count:step()
	if is_over then
		stop_counting(self)
	end
	if seconds then
		self.duration = seconds
		self.duration_is_real = true
	end
end

-- Opens `path` and starts it playing.
-- Returns the stream, or nil, why, and whether XAudio2 refused the voice, which a dead engine also does.
-- opts.start_position starts partway in, in seconds, or at the file's start when Windows refuses that position.
-- opts.loop repeats the file with no gap added between its end and its start.
-- opts.gain and opts.fade set the starting levels, 1 by default.
-- opts.effects names the effects it plays through, a profile and a setup such as "2/eq+reverb", or is nil for none.
-- opts.speed plays it that many times faster, 1 by default, which raises or lowers its pitch with it.
function Player.open(path, opts)
	local started = clock()
	local stream, err, refused_voice = open_stream(path, opts or {})
	last_open_ms = (clock() - started) * 1000
	return stream, err, refused_voice
end

-- Ends a crossfade of effects under way, with the stream playing through its new effects alone.
local function finish_effects_ramp(self)
	if self.effects_ramp then
		self.effects_ramp = nil
		voice_ok(self, self.voice:end_effects_crossfade())
	end
end

-- Plays the stream through the effects named `setup`, such as "2/eq+reverb", or without effects with nil.
-- With `seconds`, it crossfades from the effects it plays through now over that long, and otherwise it switches at once.
-- A crossfade the engine cannot make, as between no effects and an output that does not run at the effects' rate, switches at once too.
function Stream:set_effects(setup, seconds)
	if self.effects == setup then
		return
	end
	self.effects = setup
	finish_effects_ramp(self)

	if seconds and seconds > 0 then
		if self.voice:begin_effects_crossfade(setup) then
			self.effects_ramp = { seconds = seconds, elapsed = 0 }
			return
		end
		if XAudio.failure() or self.voice:failure() then
			voice_ok(self, false)
			return
		end
	end
	voice_ok(self, self.voice:set_effects(setup))
end

-- The name of the effects the stream plays through, such as "2/eq+reverb", or nil.
function Stream:effects_setup()
	return self.effects
end

-- Plays the stream `speed` times faster, which raises or lowers its pitch with it.
-- With `seconds`, it glides there from the speed it plays at now over that long, like a tape, and otherwise it changes at once.
-- Its position stays in the song's own time, so a song still ends and resumes where its file says.
function Stream:set_speed(speed, seconds)
	if self.speed_ratio == speed then
		return
	end
	self.speed_ratio = speed

	if seconds and seconds > 0 then
		self.speed_ramp = { from = self.speed_now, seconds = seconds, elapsed = 0 }
		return
	end
	self.speed_ramp = nil
	self.speed_now = speed
	voice_ok(self, self.voice:set_speed(speed))
end

-- How many times faster than recorded the stream plays.
function Stream:speed()
	return self.speed_ratio
end

-- Sets the gain at once, for slider changes.
function Stream:set_gain(gain)
	self.gain = gain
	apply_volume(self)
end

-- Fades to `target` over `seconds` on an equal-power curve. Zero seconds sets it at once.
function Stream:fade_to(target, seconds)
	if not seconds or seconds <= 0 then
		self.ramp = nil
		self.fade = target
		apply_volume(self)
		return
	end

	self.ramp = { from = self.fade, to = target, seconds = seconds, elapsed = 0 }
end

-- True while a fade is still moving.
function Stream:fading()
	return self.ramp ~= nil
end

-- The fade level now, and while a fade moves, the level it moves to and its seconds left. A still fade gives nil and 0.
function Stream:fade_state()
	local ramp = self.ramp
	if not ramp then
		return self.fade, nil, 0
	end
	return self.fade, ramp.to, math.max(0, ramp.seconds - ramp.elapsed)
end

-- Stops playing but keeps the queue and the position, so the song can continue later exactly where it stopped.
function Stream:pause()
	if not self.paused then
		voice_ok(self, self.voice:stop())
		self.paused = true
		samples_played(self) -- Keeps the place where it stopped, since the engine can die unnoticed while the stream is paused.
	end
end

-- Takes a stream off its voice, so the engine can be made again. It stays paused and silent until Stream:resume().
-- Its engine's failure goes with the voice, and so do its effects and the fades under way.
function Stream:detach()
	if not self.voice then
		return
	end

	self.detached_at = samples_played(self)
	self.voice:destroy()
	self.voice = nil
	self.paused = true
	self.failed = nil
	self.fade = 0
	self.ramp = nil
	self.effects = nil
	self.effects_ramp = nil
	self.speed_ramp = nil
	self.speed_now = self.speed_ratio
end

-- Gives a detached stream a voice, and queues what its pool still holds from the sample it stopped at.
-- Returns whether it worked, and if not, why and whether XAudio2 refused the voice.
local function attach(self)
	local voice, err, refused_voice = XAudio.create_voice(self.decoder.format)
	if not voice then
		return false, err, refused_voice
	end

	self.voice = voice
	apply_volume(self)
	if self.speed_now ~= 1 then
		voice_ok(self, voice:set_speed(self.speed_now))
	end
	for index = math.max(0, self.submitted - SLOT_COUNT), self.submitted - 1 do
		local slot = self.slots[index % SLOT_COUNT + 1]
		local played_bytes = math.max(0, self.detached_at - slot.frame) * self.block_align
		if played_bytes < slot.bytes then
			local memory = self.pool + (index % SLOT_COUNT) * self.slot_bytes
			voice_ok(self, voice:submit(memory + played_bytes, slot.bytes - played_bytes, slot.last))
		end
	end
	return true
end

-- Plays a paused stream on from where it stopped, on a new voice when it was detached.
-- Returns false, why, and whether XAudio2 refused the voice when it gets none, and the stream then stays as it was.
function Stream:resume()
	if not self.voice then
		local attached, err, refused_voice = attach(self)
		if not attached then
			return false, err, refused_voice
		end
	end

	if self.paused then
		voice_ok(self, self.voice:start())
		self.paused = false
		self.stalled_seconds = 0
	end
	return true
end

-- Makes the stream loop or play to its end from the buffer it queues next.
-- Returns false once the file's last buffer is queued, up to 4 seconds before its end, since that pass can no longer loop.
-- Turned off, a stream that already queued its next pass from the file's start still ends where the pass playing now ends.
function Stream:set_loop(on)
	if on and self.finishing then
		return false
	end

	self.loop = on

	if on then
		self.end_frame = nil
	else
		self.end_frame = queued_pass_end(self)
	end
	return true
end

-- Seconds into the file. A stream that loops, or looped before, counts from where the pass playing now began.
-- The song's length can be an estimate, and wrapping by a wrong one would drift further with each repeat.
function Stream:position()
	local played = follow_passes(self)
	return self.pass_start_position + (played - self.pass_start_frame) / self.sample_rate
end

-- The peak of the music playing now, as a share of full scale, before the stream's volume.
-- It is 0 for a block not measured yet, such as the last part of a song.
function Stream:level()
	local block = math.floor(samples_played(self) / self.meter_block_frames)
	if block >= self.meter_blocks or block < self.meter_blocks - METER_RING then
		return 0
	end
	return self.meter_ring[block % METER_RING + 1]
end

-- How loud the stream sounds now: its music's peak times its gain and fade, or 0 while it is paused.
function Stream:audible_level()
	if self.paused or not self.voice then
		return 0
	end
	return self:level() * self.gain * self.fade
end

-- Seconds of the song that are queued and still to play, and whether its end is among them.
-- With the end among them, this is exactly how long the song still plays at its own speed, whatever its length is taken to be.
function Stream:queued_seconds()
	local last_frame = self.end_frame or self.queued_frames
	local seconds = math.max(0, last_frame - samples_played(self)) / self.sample_rate
	return seconds, self.finishing or self.end_frame ~= nil
end

-- Seconds left of the pass playing now, or nil while that is not known.
-- It is known once the pass's end is queued, up to 4 seconds ahead, or once the song's real length is known.
-- An estimate does not count, since it is seconds off for some files.
function Stream:seconds_to_next_pass()
	local pass_end = queued_pass_end(self)
	if pass_end then
		return (pass_end - samples_played(self)) / self.sample_rate
	end
	if self.finishing then
		return (self:queued_seconds())
	end
	return self.duration_is_real and self.duration - self:position() or nil
end

-- True once a stream that does not loop has played its last sample. An ended stream is never detached, since it has nothing left to play.
-- A stream whose looping was turned off after its next pass was queued ends with the pass it was in, and the queued rest does not play.
function Stream:ended()
	if self.end_frame then
		return samples_played(self) >= self.end_frame
	end
	return self.finishing and self.voice ~= nil and self.voice:queued() == 0
end

-- Why the stream stopped working, or nil. The engine has failed, so recovering means rebuilding it.
function Stream:failure()
	return self.failed
end

-- Why the file itself stopped playing, such as a looping file that decodes to no audio, or nil.
-- The engine is fine, so this counts as a file that could not be played.
function Stream:file_failure()
	return self.file_failed
end

-- Call every tick: moves the fade, refills the queue, and watches for a lost device.
function Stream:update(dt)
	if self.failed or self.paused then
		return
	end

	local ramp = self.ramp
	if ramp then
		ramp.elapsed = ramp.elapsed + dt
		local progress = math.min(1, ramp.elapsed / ramp.seconds)
		-- The curve's last step lands a hair off its target, so a finished fade takes the target itself, and a fade to 0 is silent.
		self.fade = progress >= 1 and ramp.to or shaped(ramp.from, ramp.to, progress)
		apply_volume(self)
		if progress >= 1 then
			self.ramp = nil
		end
	end

	local effects_ramp = self.effects_ramp
	if effects_ramp then
		effects_ramp.elapsed = effects_ramp.elapsed + dt
		local progress = math.min(1, effects_ramp.elapsed / effects_ramp.seconds)
		if progress >= 1 then
			finish_effects_ramp(self)
		else
			voice_ok(self, self.voice:set_effects_mix(progress))
		end
	end

	local speed_ramp = self.speed_ramp
	if speed_ramp then
		speed_ramp.elapsed = speed_ramp.elapsed + dt
		local progress = math.min(1, speed_ramp.elapsed / speed_ramp.seconds)
		self.speed_now = progress >= 1 and self.speed_ratio or speed_ramp.from + (self.speed_ratio - speed_ramp.from) * progress
		voice_ok(self, self.voice:set_speed(self.speed_now))
		if progress >= 1 then
			self.speed_ramp = nil
		end
	end

	local queued = self.voice:queued()
	if queued == 0 and not self.finishing then
		self.underruns = self.underruns + 1
	end

	-- This comes before the refill, so a voice that has lost count gets no more audio.
	local played = follow_passes(self)
	fill(self, FILLS_PER_UPDATE)
	count_length(self)

	if queued > 0 and played == self.last_samples_played then
		self.stalled_seconds = self.stalled_seconds + dt
		if self.stalled_seconds >= STALL_SECONDS then
			self.failed = XAudio.failure() or "the voice stopped playing with audio queued"
		end
	else
		self.stalled_seconds = 0
	end
	self.last_samples_played = played

	if not self.failed and XAudio.failure() then
		self.failed = XAudio.failure()
	end
end

-- Stops the stream at once and frees everything it holds.
function Stream:destroy()
	if not self.pool then
		return
	end

	if self.voice then
		self.voice:destroy()
		self.voice = nil
	end
	stop_counting(self)
	self.decoder:close()
	NativeFfi.free(self.pool)
	self.pool = nil
	pool_bytes = pool_bytes - self.slot_bytes * SLOT_COUNT
end

return Player
