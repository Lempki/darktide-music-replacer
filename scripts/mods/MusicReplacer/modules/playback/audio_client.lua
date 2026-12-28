-- Plays the music inside the game through player.lua, one song at a time with crossfades between them.
-- A switch is a true crossfade: the outgoing song fades out while the incoming one fades in.
-- The volume sliders set every stream's gain directly, up or down, so no slider change restarts a song.
-- The Custom Music Volume setting and Lowered Volume scale that gain too, Lowered Volume with a short fade.
-- Each song also has its own level, from evening out its loudness, which it keeps from its start.
-- A file that cannot be opened behaves like a track that ended at once, so situation_playback.lua's quick-end guard handles it.
-- When the audio device is lost and XAudio2 cannot follow, the engine is rebuilt, and every open song moves to it.
--
-- A song that fades out is paused and parked rather than freed.
-- If the mod resumes a parked song, the same stream fades back in from exactly where it stopped.
-- A song that is opened again instead can continue seconds away, since Windows only guesses the place in some files.
-- So a parked song stays open for as long as the mod can still resume it.

local GameEngine = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/game_engine")

local AudioClient = {}

-- The Fade Length setting: how long a switch crossfades, and how long a song that is not looping fades out at its end.
-- That end fade starts this long before the song's end, or halfway through a shorter song, so the song is silent as it ends.
local fade_seconds = 2
local STOP_FADE_SECONDS = 0.5

-- How long the music takes to go down to Lowered Volume, or back up.
local LOWER_FADE_SECONDS = 0.5

-- Parked songs beyond this are freed, oldest first, since each holds memory and keeps its file open.
-- The situations of one mission leave at most 8 songs parked without override folders.
-- Each override folder that has played adds one, so a player with songs in many folders of `menu` reaches this.
local MAX_PARKED = 12

-- Opening a file slower than this is logged, since it stalls the game's thread for that long.
local SLOW_OPEN_MS = 100

-- Recoveries in a row before giving up, until the mod is turned on again or the folders are rescanned.
-- Playing well for HEALTHY_SECONDS resets the count.
local MAX_RECOVERIES = 3
local HEALTHY_SECONDS = 30

-- How often to try again while Windows has no audio output, such as after the only headset was unplugged.
local RETRY_SECONDS = 5

local STATS_LOG_SECONDS = 300

-- An end fade this close to the song's real end is left as it is, since moving it would only bend its curve.
local END_FADE_TOLERANCE_SECONDS = 0.25

local Player = nil
local disk_path = function(file_path) return file_path end
local level_of = function() return 1 end
local is_measured = function() return true end
local resumable_songs = function() return {} end
local log = function() end

-- The current song, or nil.
-- Fields: stream, file_path, loop, effects, speed, level, share, end_fade_seconds, measured, duration, on_finished, elapsed.
-- end_fading tells whether its end fade has begun, and fades_to_real_end whether that fade was checked against the song's real end.
local current = nil
local outgoing = {} -- { stream, file_path, stopped_at, loop, level, share, lowered_level, is_parked } for songs fading out or parked.
local finished_elapsed = 0 -- The last finished track's elapsed time, which on_finished reads through elapsed().
local finished_duration = nil -- The last finished track's length, which on_finished reads through duration().
local gain = 1
local current_master_slider = nil
local current_music_slider = nil
local volume = 1 -- The Custom Music Volume setting, as a linear amplitude scale.
local lowered_target = 1 -- The Lowered Volume while the music is lowered, else 1.
local lowered_level = 1 -- Where the fade toward lowered_target is now.
local lowered_rate = 0 -- How far lowered_level moves per second.
local recoveries = 0
local healthy_elapsed = 0
local retry_elapsed = 0
local broken = nil -- Why playback gave up for the session, or nil.
local engine_suspect = nil -- Why a fading song failed while no song played, which the engine does not always report itself.
local stats_elapsed = 0
local longest_gap = 0
local used = false -- Set by the first play, so the stats only show once music has played.

-- `options.player` is an initialized player.lua.
-- `options.disk_path(file_path)` turns a library path into a path on disk.
-- `options.level_of(file_path)` gives a song's own volume scale, 1 by default.
-- `options.is_measured(file_path)` tells whether that scale comes from a measurement, true by default.
-- `options.resumable_songs()` lists the songs that can still resume, each with a file_path and the position it stopped at.
-- A song leaves that list before AudioClient.play() resumes it.
function AudioClient.init(logger, options)
	log = logger or log
	Player = options.player
	disk_path = options.disk_path or disk_path
	level_of = options.level_of or level_of
	is_measured = options.is_measured or is_measured
	resumable_songs = options.resumable_songs or resumable_songs
end

function AudioClient.available()
	return Player ~= nil and broken == nil and Player.available()
end

-- True when playback is unavailable only for a reason that can pass, such as having no audio output.
-- AudioClient.update() tries again every few seconds, and AudioClient.available() turns true once it works.
function AudioClient.can_retry()
	return Player ~= nil and broken == nil and Player.can_retry()
end

-- Lets playback try again after it gave up for the session, as when the player turns the mod on again or rescans the folders.
function AudioClient.try_again()
	if broken then
		log("[player] trying playback again after giving up")
	end
	broken = nil
	recoveries = 0
end

-- Why playback is unavailable, or nil.
function AudioClient.error()
	return broken or (Player and Player.error())
end

-- Seconds since the current track started. After a track ends, its time until the next play or stop.
function AudioClient.elapsed()
	return current and current.elapsed or finished_elapsed
end

-- Seconds into the current file.
function AudioClient.position()
	return current and current.stream and current.stream:position() or 0
end

function AudioClient.is_playing()
	return current ~= nil
end

local function duration_of(entry)
	return (entry.stream and entry.stream.duration) or entry.duration
end

-- The current song's length in seconds, from its decoder or the library, or nil, and whether it is the real one and no estimate.
-- Once a song's real end is queued, that end gives the length, since the stream's own can still be an estimate.
-- After a track ends, its length until the next play or stop.
function AudioClient.duration()
	local stream = current and current.stream
	if stream then
		local queued, end_is_queued = stream:queued_seconds()
		if end_is_queued then
			return stream:position() + queued, true
		end
	end
	if current then
		return duration_of(current), stream ~= nil and stream.duration_is_real
	end
	return finished_duration
end

-- The Custom Music Volume, the lowering where its fade is now, and the current song's own level, as linear scales.
-- The fourth value tells whether the current song's level came from a measurement, and is nil while no song plays.
function AudioClient.levels()
	return volume, lowered_level, current and current.level or 1, current and current.measured
end

-- How loud the music sounds now, as a share of full scale, for the debug overlay's meter.
-- During a crossfade it is the louder of the two songs.
function AudioClient.meter()
	local loudest = current and current.stream and current.stream:audible_level() or 0
	for _, entry in ipairs(outgoing) do
		if entry.stream then
			loudest = math.max(loudest, entry.stream:audible_level())
		end
	end
	return loudest
end

-- The fades under way, for the debug overlay, read from each stream's own fade, so they follow whichever fade length applies.
-- Returns the song playing now while it fades in, as { level, seconds_left }.
-- It also returns the loudest song fading out, as { file_path, level, seconds_left, more }.
-- `more` counts the other songs fading out with it, as after quick key presses. Either is nil when nothing fades that way.
-- A parked song has already faded out, so it is left out.
function AudioClient.fades()
	local fading_in, fading_out, more = nil, nil, 0

	local function add_fading_out(file_path, stream)
		local level, target, seconds_left = stream:fade_state()
		if not target or target >= level then
			return
		end
		if fading_out then
			more = more + 1
			if fading_out.level >= level then
				return
			end
		end
		fading_out = { file_path = file_path, level = level, seconds_left = seconds_left }
	end

	if current and current.stream then
		local level, target, seconds_left = current.stream:fade_state()
		if target and target > level then
			fading_in = { level = level, seconds_left = seconds_left }
		else
			-- A song's own end fade.
			add_fading_out(current.file_path, current.stream)
		end
	end

	for _, entry in ipairs(outgoing) do
		if not entry.is_parked then
			add_fading_out(entry.file_path, entry.stream)
		end
	end

	if fading_out then
		fading_out.more = more
	end
	return fading_in, fading_out
end

-- The keys are spelled as the game's sound_settings.lua spells them, "option_" for the master slider and "options_" for music.
-- A slider that was never moved has no value, and neither has one that cannot be read any more, so both count as 100.
local function read_sliders()
	local master = GameEngine.user_setting("sound_settings", "option_master_slider") or 100
	local music = GameEngine.user_setting("sound_settings", "options_music_slider") or 100
	return master, music
end

-- The game's master and music sliders and the Custom Music Volume setting, as a linear amplitude scale.
local function base_gain()
	return current_master_slider * current_music_slider / 10000 * volume
end

-- The base gain with the lowering fade, which only the song playing now follows.
local function current_gain()
	return base_gain() * lowered_level
end

-- Reads the sliders and sets every stream's gain at once.
-- A song fading out keeps the lowering it had when it began, so the music rising as Menu's song takes over does not raise it.
local function apply_gain()
	current_master_slider, current_music_slider = read_sliders()
	gain = current_gain()

	if current and current.stream then
		current.stream:set_gain(gain * current.level * current.share)
	end
	local base = base_gain()
	for _, entry in ipairs(outgoing) do
		entry.stream:set_gain(base * entry.lowered_level * entry.level * entry.share)
	end
end

-- Moves lowered_level toward lowered_target. Returns true while it moves.
local function move_lowered_level(dt)
	if lowered_level == lowered_target then
		return false
	end

	local step = lowered_rate * dt
	if math.abs(lowered_target - lowered_level) <= step then
		lowered_level = lowered_target
	elseif lowered_target > lowered_level then
		lowered_level = lowered_level + step
	else
		lowered_level = lowered_level - step
	end
	return true
end

-- Sets the Fade Length, in seconds. 0 switches at once.
function AudioClient.set_fade_seconds(seconds)
	fade_seconds = math.max(0, seconds)
end

-- Sets the Custom Music Volume, as a linear amplitude scale, at once.
function AudioClient.set_volume(scale)
	if scale ~= volume then
		volume = scale
		apply_gain()
	end
end

-- Sets the share of the volume that the song playing now gets from its situation's Volume, as a linear scale, at once.
-- A song fading out keeps the share of the situation it played for.
function AudioClient.set_share(share)
	if current and current.share ~= share then
		current.share = share
		apply_gain()
	end
end

-- Sets how long the song playing now fades out at its end, or the Fade Length when nil, as when its situation's Fade Length changes.
-- An end fade that has begun keeps its length.
function AudioClient.set_end_fade_seconds(seconds)
	if current then
		current.end_fade_seconds = seconds
	end
end

-- Asks every song for its own level again, as when evening out is turned on or off, and applies it at once.
function AudioClient.refresh_levels()
	if current then
		current.level = level_of(current.file_path)
		current.measured = is_measured(current.file_path)
	end
	for _, entry in ipairs(outgoing) do
		entry.level = level_of(entry.file_path)
	end
	apply_gain()
end

-- Sets the level to fade to while the music is lowered, or 1 while it is not. Call every tick.
function AudioClient.set_lowered_target(target)
	if target ~= lowered_target then
		lowered_target = target
		lowered_rate = math.abs(lowered_target - lowered_level) / LOWER_FADE_SECONDS
	end
end

-- Moves the current song to the outgoing list.
local function let_go_of_current()
	outgoing[#outgoing + 1] = {
		stream = current.stream, file_path = current.file_path, stopped_at = current.stream:position(), loop = current.loop,
		level = current.level, share = current.share, lowered_level = lowered_level, is_parked = false,
	}
	current = nil
end

local function fade_out_current(seconds)
	current.stream:fade_to(0, seconds)
	let_go_of_current()
end

-- Frees the oldest parked songs beyond MAX_PARKED. The list is in the order the songs faded out.
local function free_extra_parked()
	local parked = 0
	for index = #outgoing, 1, -1 do
		local entry = outgoing[index]
		if entry.is_parked then
			parked = parked + 1
			if parked > MAX_PARKED then
				log(string.format("[player] closing %s, since more than %d songs are kept open, so it is opened again when it continues",
					entry.file_path, MAX_PARKED))
				entry.stream:destroy()
				table.remove(outgoing, index)
			end
		end
	end
end

local function destroy_all()
	if current and current.stream then
		current.stream:destroy()
	end
	current = nil

	for _, entry in ipairs(outgoing) do
		entry.stream:destroy()
	end
	outgoing = {}
end

-- Parks a song without a voice, so it needs no engine until it resumes. A fade under way is cut short.
local function detach(entry)
	entry.stream:detach()
	entry.is_parked = true
end

-- Lets go of the engine, which is made again on next use.
-- Every open song is parked, the current one too, and gets a voice on the new engine as it resumes.
-- A song that has ended or whose own file failed is freed instead, since a new engine would not help it.
local function release_engine()
	if current and current.stream then
		let_go_of_current()
	end
	for index = #outgoing, 1, -1 do
		local entry = outgoing[index]
		if entry.stream:ended() or entry.stream:file_failure() then
			entry.stream:destroy()
			table.remove(outgoing, index)
		else
			detach(entry)
		end
	end
	Player.reset()
	engine_suspect = nil
end

-- Releases the engine after a failure, to be made again on next use.
-- Returns false once that has happened more than MAX_RECOVERIES times in a row, and playback gives up until AudioClient.try_again().
local function rebuild_engine(reason)
	recoveries = recoveries + 1
	healthy_elapsed = 0 -- The time played before a failure does not show that the next engine works.
	local gives_up = recoveries > MAX_RECOVERIES
	-- The song that failed on every engine can be the cause, so it is opened again if playback is tried again.
	if gives_up and current and current.stream then
		current.stream:destroy()
		current = nil
	end
	release_engine()

	if gives_up then
		broken = string.format("gave up after %d recoveries in a row, the last after: %s", MAX_RECOVERIES, reason)
		log("[player] " .. broken)
		return false
	end

	return true
end

-- True while a song is fading out, which shows the engine still plays.
local function has_live_stream()
	for _, entry in ipairs(outgoing) do
		if not entry.is_parked and not entry.stream:failure() and not entry.stream:file_failure() then
			return true
		end
	end
	return false
end

-- Where the fading or parked song that a resume of `file_path` at `position` continues is in the outgoing list, or nil.
-- The list can hold several copies of a song, as after it started over, so the copy that stopped closest to `position` is the one meant.
local function find_outgoing(file_path, position)
	local closest, closest_distance = nil, math.huge
	for index = #outgoing, 1, -1 do
		local entry = outgoing[index]
		local stream = entry.stream
		local distance = math.abs(entry.stopped_at - position)
		if entry.file_path == file_path and distance < closest_distance and not stream:ended() and not stream:file_failure() then
			closest, closest_distance = index, distance
		end
	end
	return closest
end

-- The outgoing entries that a song which can still resume would continue, as entry -> true.
local function find_resumable_entries()
	local entries = {}
	for _, song in ipairs(resumable_songs()) do
		local index = find_outgoing(song.file_path, song.position)
		if index then
			entries[outgoing[index]] = true
		end
	end
	return entries
end

-- Seconds of the looping song `file_path` left until it repeats if it resumed at `position`, or nil while that is not known.
-- A song still open continues where it stopped, so only its own real end counts.
-- One that has to be opened again goes by `duration`, the library's length, which can be nil.
function AudioClient.seconds_left_on_resume(file_path, position, duration)
	local index = find_outgoing(file_path, position)
	if index then
		return outgoing[index].stream:seconds_to_next_pass()
	end
	return duration and duration - position
end

-- How long a song plays in real seconds, which its fades go by.
-- It is nil for a looping song, which never fades out, or one whose length is not known.
-- The stream's own length counts first, since it becomes the real one soon after the song starts.
-- It is also there before the library has measured the file.
-- A song at another speed plays its length in that much less or more time, while its fades take real seconds.
local function song_seconds(stream, loop, library_duration)
	if loop then
		return nil
	end
	local length = stream.duration or library_duration
	return length and length / stream:speed()
end

-- How long a song fades in, and out at its end: `seconds`, the Fade Length by default, or half the song when it is shorter than two fades.
-- Longer fades would overlap, so the song would never reach full level, or play silent throughout.
local function song_fade_seconds(duration, seconds)
	seconds = seconds or fade_seconds
	if duration then
		return math.min(seconds, duration / 2)
	end
	return seconds
end

-- Logs why songs play without effects, once for each reason.
local logged_effects_error = nil
local function log_effects_error()
	local err = Player.effects_error()
	if err and err ~= logged_effects_error then
		logged_effects_error = err
		log(string.format("[player] songs play without effects: %s", err))
	end
end

-- Plays file_path, crossfading with whatever was playing.
-- opts: fade_in, fade_seconds, end_fade_seconds, loop, start_position, duration_seconds, share, effects, and on_finished(failed).
-- effects names the effects the song plays through, a profile and a setup such as "2/eq+reverb", or is nil for none.
-- speed plays the song that many times faster, 1 by default, which raises or lowers its pitch with it.
-- share is the situation's Volume, as a linear scale, 1 when not given.
-- end_fade_seconds is how long the song fades out at its end, the Fade Length when not given.
-- parked_path is the path a resumed song last played from, when a copy of it in another folder played last.
-- fade_seconds sets this switch's crossfade instead of the Fade Length, as for the playback keys.
-- The song's own fade at its end still takes the Fade Length.
-- Returns false when playback is unavailable. A song that was to resume then stays open for as long as the mod lists it.
function AudioClient.play(file_path, opts)
	if not AudioClient.available() then
		return false
	end

	opts = opts or {}

	-- Only a resume continues a parked song. A fresh pick of the same file starts it over, as the resume rules want.
	-- It takes its new path first, which the mod lists it by if there turns out to be no engine to play it.
	local resuming_index = opts.start_position and find_outgoing(opts.parked_path or file_path, opts.start_position)
	local revived = resuming_index and outgoing[resuming_index]
	if revived then
		revived.file_path = file_path
		if revived.stream:failure() then
			detach(revived)
		end
	end

	-- A failure that outlived its stream means the engine stopped working while no song needed it, so it is rebuilt first.
	local engine_failure = Player.engine_failure() or engine_suspect
	if engine_failure then
		log(string.format("[player] the engine stopped working (%s), rebuilding it", engine_failure))
		if not rebuild_engine(engine_failure) or not AudioClient.available() then
			return false
		end
	end

	local switch_seconds = opts.fade_seconds or fade_seconds

	if current and current.stream then
		if opts.fade_in then
			fade_out_current(switch_seconds)
		else
			current.stream:destroy() -- A continuation follows a track that has already ended.
		end
	end
	current = nil

	used = true
	finished_elapsed = 0
	finished_duration = nil
	current_master_slider, current_music_slider = read_sliders()
	gain = current_gain()
	local level = level_of(file_path)
	local share = opts.share or 1
	local measured = is_measured(file_path)

	local loop = opts.loop == true
	local effects = opts.effects
	local speed = opts.speed or 1

	-- Repeat Song can have changed since the song stopped.
	-- A song whose last buffer is queued can no longer loop, so it plays to its end.
	if revived and loop ~= revived.loop then
		loop = revived.stream:set_loop(loop) and loop
		revived.loop = loop
	end

	local open_opts = {
		start_position = opts.start_position,
		loop = loop,
		gain = gain * level * share,
		fade = opts.fade_in and 0 or 1,
		effects = effects,
		speed = speed,
	}
	-- Resumes the revived song or opens the file. Returns the stream, or nil, why, and whether XAudio2 refused the voice.
	local function start_stream()
		if not revived then
			return Player.open(disk_path(file_path), open_opts)
		end
		local resumed, reason, refused_voice = revived.stream:resume()
		return resumed and revived.stream or nil, reason, refused_voice
	end

	local stream, err, refused_voice = start_stream()

	-- A dead engine refuses every voice, and so can one file's format.
	-- The engine is rebuilt and the file gets one more try when the refusal was an engine failure.
	-- It also is with no song fading out, since a fading song that plays on shows the engine works.
	-- That is not counted as a recovery, since a file the engine refuses again was the cause.
	if not stream and refused_voice and (Player.engine_failure() or not has_live_stream()) then
		log(string.format("[player] %s was refused a voice (%s), rebuilding the engine and trying once more", file_path, tostring(err)))
		release_engine()
		-- Without an audio output, the song waits with the others, and update() tries again.
		if not AudioClient.available() then
			return false
		end
		stream, err = start_stream()
	end

	if revived then
		for index, entry in ipairs(outgoing) do
			if entry == revived then
				table.remove(outgoing, index)
				break
			end
		end
		if not stream then
			revived.stream:destroy()
		end
	end

	if revived and stream then
		stream:set_effects(effects)
		stream:set_speed(speed)
		stream:set_gain(gain * level * share)
		stream:fade_to(1, opts.fade_in and song_fade_seconds(song_seconds(stream, loop, opts.duration_seconds), switch_seconds) or 0)
		log(string.format("[player] continuing %s from %.1fs, where it stopped", file_path, stream:position()))
	elseif stream then
		if Player.last_open_ms() >= SLOW_OPEN_MS then
			log(string.format("[timing] opening %s took %d ms", file_path, Player.last_open_ms()))
		end
		if stream.refused_position then
			log(string.format("[player] %s starts over, since Windows cannot open it at %.1fs", file_path, stream.refused_position))
		end
		if opts.fade_in then
			stream:fade_to(1, song_fade_seconds(song_seconds(stream, loop, opts.duration_seconds), switch_seconds))
		end
	else
		log(string.format("[player] %s could not be played: %s", file_path, tostring(err)))
	end

	if effects then
		log_effects_error()
	end

	current = {
		stream = stream,
		file_path = file_path,
		loop = loop,
		effects = effects,
		speed = speed,
		level = level,
		share = share,
		end_fade_seconds = opts.end_fade_seconds,
		measured = measured,
		duration = opts.duration_seconds,
		on_finished = opts.on_finished,
		elapsed = 0,
		end_fading = false,
		fades_to_real_end = false,
	}

	return true
end

-- Lets the current song play on as `file_path` for a new context, with that context's own ending in `opts.on_finished`.
-- For a copy of the song that is playing, so it continues instead of starting over. Returns false when nothing plays.
-- The song loops on or stops looping as `opts.loop` says, since the new context's own Repeat Song decides that.
function AudioClient.retarget(file_path, opts)
	if not current then
		return false
	end

	current.file_path = file_path
	current.on_finished = opts.on_finished
	current.duration = opts.duration_seconds
	current.end_fade_seconds = opts.end_fade_seconds
	AudioClient.set_share(opts.share or 1)

	local loop = opts.loop == true
	if loop ~= current.loop then
		AudioClient.set_loop(loop, opts.duration_seconds)
	end

	-- The new context's own effects and speed decide too, so the song moves to its effects and speed as it plays on.
	AudioClient.set_effects(opts.effects)
	AudioClient.set_speed(opts.speed or 1)
	return true
end

-- Plays the current song `speed` times faster, gliding there over `seconds` when given. A song fading out keeps the speed it had.
function AudioClient.set_speed(speed, seconds)
	if not current then
		return
	end
	current.speed = speed
	if current.stream then
		current.stream:set_speed(speed, seconds)
	end
end

-- Plays the current song through the effects named `setup`, such as "2/eq+reverb", or without effects with nil.
-- With `seconds`, it crossfades from its effects now over that long, and otherwise it switches at once.
-- A song fading out keeps what it had.
function AudioClient.set_effects(setup, seconds)
	if not current then
		return
	end
	current.effects = setup
	if current.stream then
		current.stream:set_effects(setup, seconds)
	end
	if setup then
		log_effects_error()
	end
end

-- Sets effect profile `profile`'s reverb, as Reverb.native() gives its parameters.
function AudioClient.set_reverb(profile, parameters)
	Player.set_reverb(profile, parameters)
end

-- Sets effect profile `profile`'s EQ, as Equalizer.native() gives its parameters.
function AudioClient.set_eq(profile, parameters)
	Player.set_eq(profile, parameters)
end

-- Sets effect profile `profile`'s echo, as Echo.native() gives its parameters.
function AudioClient.set_echo(profile, parameters)
	Player.set_echo(profile, parameters)
end

-- Makes the current song loop, or play to its end and fade out over its last stretch, with `duration_seconds` as the library's length.
-- A looping song never ends, so its on_finished only runs when its file fails.
-- Returns false when nothing plays, or the song is too close to its end to loop.
function AudioClient.set_loop(on, duration_seconds)
	if not current or not current.stream or not current.stream:set_loop(on) then
		return false
	end

	current.loop = on
	current.duration = duration_seconds

	-- A song whose end fade had begun comes back up, since it no longer ends.
	if on and current.end_fading then
		current.end_fading = false
		current.stream:fade_to(1, fade_seconds)
	end
	return true
end

-- Fades the current track out quickly, for falling back to the game's music.
-- `seconds` sets the fade instead, as for the Pause key and for silence.
function AudioClient.stop(seconds)
	if current and current.stream then
		fade_out_current(seconds or STOP_FADE_SECONDS)
	end
	current = nil
	finished_elapsed = 0
	finished_duration = nil
end

-- Calls on_finished with true when the file could not be played at all, or `file_failed` says it stopped for its own reasons.
local function finish(file_failed)
	local on_finished = current.on_finished
	local failed = file_failed == true or current.stream == nil
	finished_elapsed = current.elapsed
	finished_duration = duration_of(current)
	if current.stream then
		current.stream:destroy()
	end
	current = nil

	if on_finished then
		on_finished(failed)
	end
end

-- Rebuilds the engine after a failure and plays the current song on from the same sample.
-- With no audio output, the song waits with the parked ones instead, for as long as the mod lists it as one that can resume.
local function recover(reason)
	local resume = current
	local position = resume and resume.stream and resume.stream:position() or 0

	if not rebuild_engine(reason) then
		return
	end

	log(string.format("[player] playback failed (%s), rebuilding the engine and resuming at %.1fs", reason, position))

	if resume then
		local resumed = AudioClient.play(resume.file_path, {
			start_position = position,
			loop = resume.loop,
			duration_seconds = resume.duration,
			on_finished = resume.on_finished,
			share = resume.share,
			end_fade_seconds = resume.end_fade_seconds,
			effects = resume.effects,
			speed = resume.speed,
			fade_in = true,
		})

		if not resumed and AudioClient.can_retry() then
			log(string.format("[player] no audio output (%s), trying again every %ds", tostring(Player.error()), RETRY_SECONDS))
		end
	end
end

-- The real seconds until the current song ends, and whether they are exact.
-- It is nil for a looping song, and while the end is not known.
-- The length can be an estimate that is seconds off, so the song's own end counts once the stream has queued it.
-- Until then the song plays on for at least what is queued, so a length that ends sooner is wrong and does not count.
-- An estimate does not count either while the stream still counts the real length, since a fade that starts too early stays silent.
local function seconds_to_end(stream)
	if current.loop then
		return nil
	end

	local queued, end_is_queued = stream:queued_seconds()
	if end_is_queued then
		return queued / stream:speed(), true
	end
	if stream.is_counting then
		return nil
	end

	local length = duration_of(current)
	local seconds_left = length and length - stream:position()
	if not seconds_left or seconds_left <= queued then
		return nil
	end
	return seconds_left / stream:speed(), false
end

-- Fades the current song out as its end comes near.
-- A fade that started by an estimated length moves to the song's real end once that is queued.
local function update_end_fade(stream)
	local seconds_left, is_exact = seconds_to_end(stream)
	if not seconds_left then
		return
	end

	if current.end_fading then
		if current.fades_to_real_end or not is_exact then
			return
		end
		current.fades_to_real_end = true
		local _, _, fade_seconds_left = stream:fade_state()
		if math.abs(seconds_left - fade_seconds_left) <= END_FADE_TOLERANCE_SECONDS then
			return
		end
	elseif seconds_left > song_fade_seconds(song_seconds(stream, current.loop, current.duration), current.end_fade_seconds) then
		return
	end

	current.end_fading = true
	current.fades_to_real_end = is_exact
	stream:fade_to(0, math.max(0.1, seconds_left))
end

local function update_current(dt)
	current.elapsed = current.elapsed + dt
	local stream = current.stream

	if not stream then
		finish()
		return
	end

	stream:update(dt)

	if stream:failure() and not stream:ended() then
		recover(stream:failure())
		return
	end

	if stream:file_failure() then
		log(string.format("[player] %s could not be played: %s", current.file_path, stream:file_failure()))
		finish(true)
		return
	end

	if stream:ended() then
		finish()
		return
	end

	update_end_fade(stream)
end

local function log_stats(dt)
	if not used then
		return
	end

	longest_gap = math.max(longest_gap, dt)
	stats_elapsed = stats_elapsed + dt
	if stats_elapsed >= STATS_LOG_SECONDS then
		stats_elapsed = 0
		log(string.format("[player] pools %d KB, Lua heap %d KB, slowest refill %.1f ms, longest update gap %.2fs",
			Player.pool_bytes() / 1024, collectgarbage("count"), Player.slowest_fill_ms(), longest_gap))
		longest_gap = 0
	end
end

-- Call every tick: follows the sliders and the lowering, moves fades, refills queues, and finishes ended tracks.
function AudioClient.update(dt)
	if not Player then
		return
	end

	-- A lost audio output leaves no engine to rebuild until Windows has an output again.
	-- Retrying does not count as a recovery, so a headset that stays unplugged for long never gives up playback.
	if AudioClient.can_retry() then
		retry_elapsed = retry_elapsed + dt
		if retry_elapsed >= RETRY_SECONDS then
			retry_elapsed = 0
			Player.reset()
			if Player.available() then
				log("[player] the audio output is back")
			end
		end
	else
		retry_elapsed = 0
	end

	log_stats(dt)
	Player.free_idle_effects(dt)

	local master, music = read_sliders()
	if move_lowered_level(dt) or master ~= current_master_slider or music ~= current_music_slider then
		apply_gain()
	end

	local resumable_entries = #outgoing > 0 and find_resumable_entries()
	for index = #outgoing, 1, -1 do
		local entry = outgoing[index]
		local stream = entry.stream
		stream:update(dt)

		-- A song that plays on shows the engine works, so a fading song's failure only counts against the engine without one.
		-- A stall, the usual sign of a lost device, is never reported by the engine itself.
		local current_plays = current and current.stream and not current.stream:failure()
		if stream:failure() and not current_plays then
			engine_suspect = engine_suspect or stream:failure()
		end

		-- A song that cannot resume any more still finishes its fade first.
		local is_done = not stream:fading() and not resumable_entries[entry]
		if stream:ended() or stream:file_failure() or is_done or (stream:failure() and not resumable_entries[entry]) then
			stream:destroy()
			table.remove(outgoing, index)
		elseif stream:failure() then
			-- Its voice is lost, not its place, so it continues on a new voice.
			detach(entry)
		elseif not entry.is_parked and not stream:fading() then
			stream:pause()
			-- XAudio2 runs a voice's effects for as long as a stream sends to them, even a paused one.
			-- A resume sets the effects its situation has by then.
			stream:set_effects(nil)
			entry.is_parked = true
		end
	end

	-- The current song comes last, so a song that a lost output parks here is on the mod's list before the loop above looks at it.
	if current then
		update_current(dt)
	end

	if current and current.stream and not current.stream:failure() then
		healthy_elapsed = healthy_elapsed + dt
		if healthy_elapsed >= HEALTHY_SECONDS then
			recoveries = 0
		end
	else
		healthy_elapsed = 0
	end

	free_extra_parked()
end

-- Call from mod.on_unload. Stops everything at once and releases XAudio2.
function AudioClient.shutdown()
	destroy_all()

	if Player then
		Player.reset()
	end
end

return AudioClient
