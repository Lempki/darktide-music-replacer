-- Combines "what context" (context.lua) with "is there a file for it" (library.lua) to decide what audio_client.lua does.
-- Apart from Silence and a pause, the game's music is only silenced once a replacement is available.
-- So a context with no file falls back to the game's music by construction.
-- The keys that act on the song playing now are here too.

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")

local SituationPlayback = {}

local log = function() end -- It does nothing unless SituationPlayback.init is given a real logger.
local mod = nil
local notify_control = nil
local Context = nil
local Library = nil
local Suppression = nil
local VanillaVolume = nil
local AudioClient = nil
local Playlist = nil
local ResumePoints = nil
local SituationSettings = nil
local SituationFolders = nil
local SituationEffects = nil
local Loudness = nil
local Lowering = nil
local Messages = nil
local OnScreenMessage = nil
local RemovedSongs = nil

local current_context = nil

-- False while the mod is turned off in the mod options.
-- DMF then disables the mod's hooks but keeps calling update, so nothing must start playing while this is false.
local enabled = true

-- True while playback is unavailable: before it has started, while Windows has no audio output, and once it gives up for the session.
local playback_lost = true

-- A track that ends within QUICK_END_SECONDS of starting did not really play, for example because Windows could not decode the file.
-- situation_folders.lua counts such ends, and leaves out a folder with too many in a row.
local QUICK_END_SECONDS = 3

-- The custom track AudioClient was last asked to play, so a context change can remember where it stopped.
-- Its fields are context_name, file_path, duration, is_only_file, and position, its last known position.
-- While it is paused, song_length holds the length AudioClient knew for it, and song_length_is_real whether that is no estimate.
local playing_track = nil

-- True while the Pause / Resume key keeps all music silent, whichever situations come and go, until a key ends the pause.
-- playing_track then holds the paused song or marker's pick, with its `position` and its `folder`, or nil when the pause has none.
-- current_folder is nil in every situation but the paused song's own, so a key finds no song to act on there.
local paused = false

-- The situation that takes over once the song playing now ends, while Let Songs Finish holds the change back, else nil.
-- The current context stays the one whose song plays, so the keys and the overlay still speak about that song.
local context_after_song = nil

-- Whether a custom song played on the last tick or has started since, so a song that had already stopped is never taken as lost.
local was_playing = false

-- The folder the current context's songs come from: its own, or an override folder inside it, such as "boss/chaos_spawn".
-- Nil while the context plays no custom music by its setting, so no override is looked for.
local current_folder = nil

-- How often to check whether another override folder applies, such as once the game names the boss.
local OVERRIDE_CHECK_SECONDS = 0.5
local override_check_elapsed = 0

-- What the current context plays, for the debug overlay: a choice's name, or why the game's music plays.
local context_status = "Vanilla"

local SOURCE_NAMES = { custom = "Custom", game = "Vanilla", silence = "Silence" }
local NO_OUTPUT_STATUS = "Vanilla, no audio output"
local VANILLA_PICK_STATUS = "Vanilla, marker"
local SILENCE_PICK_STATUS = "Silence, marker"
local NOT_SILENCEABLE_STATUS = "Vanilla, cannot be silenced"

-- The situation whose game music gives way while `context_name` plays a song or silence.
-- Menu plays over another situation, so it silences that one's music.
-- With no situation underneath, that is nil, which silences only the combat and event music, as every situation does.
local function silenced_context(context_name)
	if Contexts.is_on_top(context_name) then
		return Context.under_menu()
	end
	return context_name
end

-- Silences the game's music for a song or silence that `context_name` plays.
local function silence_game_music(context_name)
	Suppression.engage(silenced_context(context_name))
end

-- What a context plays, from its setting: "custom", "game", or "silence".
-- Any other stored value plays as "custom", so a value from an option the dropdown does not offer still plays custom songs.
-- A context that borrows its fallback's folders plays what its fallback is set to.
local function source_of(context_name)
	local source = mod:get("source_" .. context_name)
	source = SOURCE_NAMES[source] and source or "custom"
	if source == "custom" and SituationFolders.borrows(context_name) then
		return source_of(Contexts.fallback(context_name))
	end
	return source
end

-- How much of a resumed looping song has to be left after its fade-in, or it starts over from its beginning.
local LOOP_RESUME_MARGIN_SECONDS = 1

-- True when a song that starts or changes now loops.
-- A song that Let Songs Finish waits for has to end, so the waiting situation can take over, and so does a key's song in its place.
local function plays_looping(is_only_file, context_name)
	return SituationSettings.loops(is_only_file, context_name) and not context_after_song
end

-- Plays the song playing now with the effects and speed its situation plays with now, and logs them.
-- With `seconds`, the song crossfades into the effects and glides to the speed over that long, and otherwise it changes at once.
-- With no song playing, as during a pause, there is nothing to change, since the next song starts with the effects it needs then.
local function follow_effects(seconds)
	if not enabled or not current_context or not AudioClient.is_playing() then
		return
	end

	local effects, speed = SituationEffects.effects_for(current_context), SituationEffects.speed_for(current_context)
	AudioClient.set_effects(effects, seconds)
	AudioClient.set_speed(speed, seconds)
	local described = SituationEffects.describe(effects, speed)
	if described == "" then
		described = ", no effects"
	end
	-- The description starts with ", " to follow a song's other details, which this line has none of.
	log(string.format("[playback] %s: the song playing now plays with %s", current_context, described:sub(3)))
end

-- Moves Horde's or Event's song to the effects of the intensity it has now, over the situation's Intensity Fade.
-- Without an intensity, or in another situation, the song keeps its effects.
local function follow_intensity_effects()
	if SituationEffects.intensity_of(current_context) then
		follow_effects(mod:get(current_context .. "_intensity_fade_seconds"))
	end
end

-- Sets the playlist's order by the situation playing now, since Shuffle can differ per situation.
local function follow_shuffle(context_name)
	Playlist.set_shuffle(SituationSettings.is_on("shuffle", context_name))
end

-- "vanilla" or "silence" while a marker is the pick of the folder playing now, and nil otherwise.
-- The pick lasts until the situation changes, with the game's music for a Vanilla marker and silence for a Silence marker.
local function marker_pick()
	return current_folder ~= nil and playing_track ~= nil and playing_track.marker or nil
end

-- Where the song in playing_track stops now, and its length if known, or nil when it has already ended.
local function stopping_point()
	-- AudioClient no longer plays a paused song, so it stops where it was paused.
	if paused then
		return playing_track.position, playing_track.song_length
	elseif AudioClient.is_playing() then
		return AudioClient.position(), AudioClient.duration() or playing_track.duration
	elseif marker_pick() then
		-- A marker's pick has no position, so only the pick is kept, and the situation plays it again.
		return 0
	end
	return nil
end

-- Remembers the song playing now as its situation gives way to `next_context_name`, or to another of its own folders when that is the same.
local function remember_playing_track(next_context_name)
	local stopped_at, song_length = nil, nil
	if playing_track then
		stopped_at, song_length = stopping_point()
	end
	if not stopped_at then
		return
	end

	local position = ResumePoints.remember(playing_track.context_name, playing_track.file_path,
		stopped_at, song_length, SituationSettings.loops(playing_track.is_only_file, playing_track.context_name), next_context_name)

	if position then
		log(string.format("[resume] %s: remembering %s at %.1fs", playing_track.context_name, playing_track.file_path, position))
	end
end

-- The songs that can still continue where they stopped, which AudioClient keeps open: the remembered ones and the paused one.
function SituationPlayback.resumable_songs()
	local songs = ResumePoints.all()
	if paused and playing_track and not playing_track.marker then
		songs[#songs + 1] = { file_path = playing_track.file_path, position = playing_track.position }
	end
	return songs
end

-- The remembered song if `folder` still has that file, else the next song from Playlist.next().
-- Returns file_path, duration, is_only_file, and the place a resumed song starts from.
-- A song that a rescan took out of the folder gives way to a new pick.
local function choose_file(folder, resume_path, resume_place)
	if resume_path then
		local file_path, duration, is_only_file = Library.find_file(folder, resume_path)
		if file_path then
			return file_path, duration, is_only_file, resume_place
		end
	end

	return Playlist.next(folder, playing_track and playing_track.file_path)
end

-- Stops any custom song and hands the music back to the game.
-- `status`, when given, is the reason the debug overlay shows.
local function hand_back(status)
	if status then
		context_status = status
	end
	AudioClient.stop()
	Suppression.release()
end

-- Stops any custom song for `context_name`'s silence.
-- Nothing comes in after the song, so it fades out as long as a switch to another song would, over `key_fade_seconds` for a key.
local function fade_to_silence(context_name, key_fade_seconds)
	AudioClient.stop(key_fade_seconds or SituationSettings.fade_seconds(context_name) or mod:get("fade_seconds"))
end

-- Plays the game's music or silence as the pick `file_path`, a marker, for `context_name`.
-- A marker that is its folder's only file keeps the game's music or silence there for good.
-- `key_fade_seconds` is the fade of a key that picked a Silence marker, else nil.
local function play_marker_pick(context_name, file_path, is_only_file, key_fade_seconds)
	local marker = Library.marker(file_path)
	ResumePoints.start(file_path)
	playing_track = { context_name = context_name, file_path = file_path, is_only_file = is_only_file, marker = marker }
	if marker == "silence" then
		log(string.format("[playback] %s: %s is the pick, playing silence", context_name, file_path))
		fade_to_silence(context_name, key_fade_seconds)
		silence_game_music(context_name)
		context_status = SILENCE_PICK_STATUS
		return
	end
	log(string.format("[playback] %s: %s is the pick, playing the game's music", context_name, file_path))
	hand_back(VANILLA_PICK_STATUS)
end

local function song_name(file_path)
	return file_path:match("[^/]+$")
end

-- The name a message gives a pick: its file name, the game's music for a Vanilla marker, or silence for a Silence marker.
local function pick_name(file_path)
	local marker = Library.marker(file_path)
	if marker then
		return mod:localize(marker .. "_pick_name")
	end
	return song_name(file_path)
end

local play_context
local play_track
local hold_pause

-- Ends the wait that Let Songs Finish held a change back for, so the situation that waited takes over now.
-- The caller logs why, since each reason reads differently in the log.
-- `ends_pause` is play_context()'s.
local function hand_over_to_waiting_situation(ends_pause)
	current_context = context_after_song
	play_context(current_context, true, ends_pause)
end

-- The AudioClient.play options for `track` from `folder`, whose on_finished plays the context's next song.
-- `track` holds file_path, duration, is_only_file, start_position, fade_in, and fade_seconds, which only the keys set.
-- Its place, when it has one, is the ResumePoints place it resumes from.
local function track_opts(context_name, folder, track)
	local duration = track.duration
	local is_looping = plays_looping(track.is_only_file, context_name)
	local speed = SituationEffects.speed_for(context_name)

	-- A looping song loops from its first play, with no seam, so it needs no end fade.
	return {
		duration_seconds = not is_looping and duration or nil,
		share = SituationSettings.volume_share(context_name),
		effects = SituationEffects.effects_for(context_name),
		speed = speed,
		fade_in = track.fade_in,
		-- A key's own fade wins, and otherwise the situation's own Fade Length, if it has one, sets the crossfade into it.
		fade_seconds = track.fade_seconds or SituationSettings.fade_seconds(context_name),
		end_fade_seconds = SituationSettings.fade_seconds(context_name),
		loop = is_looping,
		start_position = track.start_position,
		parked_path = track.place and track.place.file_path,
		on_finished = function(failed)
			-- A loop only gets here if its file could not be played.
			-- After a context change, whatever triggered it already called play_context for the new context.
			if current_context ~= context_name then
				return
			end

			-- The song Let Songs Finish held the change back for has ended, so the situation that waited takes over.
			if context_after_song then
				log(string.format("[playback] %s: the song finished, so %s takes over", context_name, tostring(context_after_song)))
				hand_over_to_waiting_situation()
				return
			end

			-- A file that could not be played is left out, so the folder's other songs play on, and the folder gives up once none is left.
			-- Any other track counts against the folder when it ended within QUICK_END_SECONDS and before half its length.
			-- So a short song that plays through does not count.
			-- An unmeasured file has its decoder's length instead, and without either, ending within QUICK_END_SECONDS is enough.
			-- So a file that ends at once cannot reopen every frame.
			-- The time elapsed is real time, so the length is too: a song at twice its speed plays in half its length.
			local elapsed = AudioClient.elapsed()
			local length = duration or AudioClient.duration()
			local real_length = length and length / speed
			local quick = failed or (elapsed < QUICK_END_SECONDS and (not real_length or elapsed < real_length / 2))
			local why_gave_up = nil
			if failed then
				Library.leave_out(track.file_path)
				if not Library.has_files(folder) then
					SituationFolders.give_up(folder)
					why_gave_up = string.format("none of the songs in the %s folder would play", folder)
				end
			elseif not quick then
				SituationFolders.reset_quick_ends(folder)
			elseif SituationFolders.count_quick_end(folder) then
				why_gave_up = string.format("%d tracks in a row from the %s folder ended within %ds", SituationFolders.MAX_QUICK_ENDS, folder, QUICK_END_SECONDS)
			end

			if why_gave_up then
				-- An override folder gives way to the next folder, and Boss Near's own to Boss's, which play_context picks below.
				-- Menu's own folder gives way to the situation underneath, which play_context hands over to below.
				if SituationFolders.folder_for(context_name) ~= folder or Contexts.is_on_top(context_name) then
					log(string.format("[playback] %s: %s, trying the next folder until the folders are rescanned", context_name, why_gave_up))
				else
					log(string.format("[playback] %s: %s, playing the game's music until the game restarts or the folders are rescanned", context_name, why_gave_up))
					hand_back("Vanilla, its songs would not play")
					return
				end
			end

			-- Repeat Song turned on too late for the stream to loop still repeats this song, from a new start.
			-- A song that ended at once is left to the checks above, so a broken file cannot repeat forever.
			if not quick and SituationSettings.is_on("repeat", context_name) then
				local file_path, file_duration, is_only_file = Library.find_file(folder, track.file_path)
				if file_path then
					log(string.format("[playback] %s: repeating %s", context_name, file_path))
					play_track(context_name, folder, { file_path = file_path, duration = file_duration, is_only_file = is_only_file })
					return
				end
			end

			-- A file that could not play is left out, so Previous Song never goes back to it.
			if not failed then
				Playlist.add_played(track.file_path)
			end

			play_context(context_name, false)
		end,
	}
end

-- Starts `track` from `folder` for `context_name`, as track_opts() describes it.
play_track = function(context_name, folder, track)
	local file_path, start_position = track.file_path, track.start_position
	local opts = track_opts(context_name, folder, track)

	local loudness = Loudness.describe(file_path)
	log(string.format("[playback] %s: %s %s%s (duration=%s%s%s%s)",
		context_name, start_position and "resuming" or "playing", file_path,
		start_position and string.format(" at %.1fs", start_position) or "",
		tostring(track.duration), plays_looping(track.is_only_file, context_name) and ", looping" or "", loudness and (", " .. loudness) or "",
		SituationEffects.describe(opts.effects, opts.speed)))

	ResumePoints.start(file_path, track.is_only_file, track.place)
	playing_track = { context_name = context_name, file_path = file_path, duration = track.duration, is_only_file = track.is_only_file,
		position = start_position }

	was_playing = AudioClient.play(file_path, opts)
	-- The engine can turn out to be gone as a song resumes, and the song then waits for playback to work again.
	if not was_playing and start_position then
		ResumePoints.interrupt(context_name, file_path, start_position)
	end
end

-- is_new_context separates a real context change from advancing within the same context.
-- Advancing means a playlist continuation, and only a real change should fade in again.
-- A pause keeps every context silent, so only a key that ends it plays one, with `ends_pause`.
play_context = function(context_name, is_new_context, ends_pause)
	-- Whatever plays now is decided afresh, so no change waits for a song any more.
	context_after_song = nil

	if paused and not ends_pause then
		hold_pause()
		-- Only a change of situation ends a loading screen here, since the one before it can stay for a moment after the loading starts.
		if is_new_context and ResumePoints.enter(context_name) then
			Messages.show_notice("music_paused")
		end
		return
	end

	if is_new_context then
		-- The same situation plays again, as when it is set to Vanilla or its song was removed, so it does not continue the song itself.
		if playing_track and playing_track.context_name == context_name then
			ResumePoints.stop(stopping_point())
		else
			remember_playing_track(context_name)
		end
		ResumePoints.enter(context_name)
		-- Previous Song stays within one situation, and a switch to an override folder or a replay starts the situation afresh too.
		Playlist.forget_history()
		follow_shuffle(context_name)
	end

	-- Whatever the context plays now replaces a paused song.
	local was_paused = paused
	local playing_folder = current_folder
	paused = false
	current_folder = nil

	if not context_name then
		hand_back("Vanilla")
		return
	end

	local source = source_of(context_name)
	context_status = SOURCE_NAMES[source]

	if source == "game" then
		hand_back()
		log(string.format("[playback] %s: set to the game's music", context_name))
		return
	end

	-- A song would play over the game's music, and Silence would not be silent, so the game's music plays alone.
	if not Suppression.can_silence(silenced_context(context_name)) then
		hand_back(NOT_SILENCEABLE_STATUS)
		log(string.format("[playback] %s: the game's music cannot be silenced any more, so it plays", context_name))
		return
	end

	if source == "silence" then
		fade_to_silence(context_name)
		silence_game_music(context_name)
		log(string.format("[playback] %s: set to silence", context_name))
		return
	end

	-- Playback that could not start, or gave up after repeated audio device failures, leaves the game's music alone.
	if not AudioClient.available() then
		hand_back(NO_OUTPUT_STATUS)
		return
	end

	local candidates = SituationFolders.folders_for(context_name)

	-- A song from the folder the new situation plays too keeps playing, as when Boss takes over Boss Near that played Boss's songs.
	-- The situations then sound like one piece of music, with only the new situation's ending.
	if is_new_context and not was_paused and playing_track and candidates[1] == playing_folder and AudioClient.is_playing() then
		local kept_path, kept_duration, kept_only = Library.find_file(playing_folder, playing_track.file_path)
		local kept = { file_path = kept_path, duration = kept_duration, is_only_file = kept_only }
		if kept_path and AudioClient.retarget(kept_path, track_opts(context_name, playing_folder, kept)) then
			silence_game_music(context_name)
			current_folder = playing_folder
			ResumePoints.start(kept_path, kept_only)
			playing_track = { context_name = context_name, file_path = kept_path, duration = kept_duration, is_only_file = kept_only }
			log(string.format("[playback] %s: continuing %s from the %s folder", context_name, kept_path, playing_folder))
			return
		end
	end

	-- The first folder with a song to play wins, so an override folder whose files are gone gives way to the next.
	-- The last folder is the situation's main one, or its fallback's, which gives way to the game's music.
	local folder, file_path, duration, is_only_file, start_place
	for index, candidate in ipairs(candidates) do
		folder = candidate
		if SituationFolders.gave_up(folder) then
			break
		end

		-- Each folder of the situation continues its own song.
		local resume_path, resume_place = nil, nil
		if is_new_context then
			resume_path, resume_place = ResumePoints.take(context_name, folder)
		end
		file_path, duration, is_only_file, start_place = choose_file(folder, resume_path, resume_place)
		if file_path or index == #candidates then
			break
		end

		SituationFolders.leave_out_empty(folder)
		log(string.format("[playback] %s: the %s folder has no songs left, trying the next folder", context_name, folder))
	end
	current_folder = folder

	-- Menu with no songs left to play leaves the situation underneath playing, as if no menu were open.
	if Contexts.is_on_top(context_name) and (SituationFolders.gave_up(folder) or not file_path) then
		log(string.format("[playback] %s: no songs left to play, so the situation underneath plays", context_name))
		-- Its own song stops now, since the situation underneath takes over only once the change settles, and a removed song must not play on.
		if playing_track and playing_track.context_name == context_name then
			AudioClient.stop()
		end
		Context.refresh(mod)
		return
	end

	-- Only the context's own folder gets here, since an override folder that gave up is left out.
	if SituationFolders.gave_up(folder) then
		hand_back("Vanilla, its songs would not play")
		log(string.format("[playback] %s: its tracks would not play earlier, playing the game's music", context_name))
		return
	end

	if not file_path then
		-- No replacement is available, as with no folder, an empty folder, or a scan that has not finished.
		hand_back("Vanilla, no songs")
		log(string.format("[playback] %s: no file available, playing the game's music", context_name))
		return
	end

	-- A lone marker keeps the folder on the game's music or silence, as a situation set to Vanilla or Silence does, so no message names it.
	if Library.marker(file_path) then
		if mod:get("song_change_messages") and not is_only_file then
			Messages.show("song_now_playing", pick_name(file_path))
		end
		play_marker_pick(context_name, file_path, is_only_file)
		return
	end

	silence_game_music(context_name)

	-- A lone song that another situation played on continues from there, even in a situation that has not played it yet.
	if is_new_context and is_only_file and not start_place then
		start_place = ResumePoints.shared_place(context_name, file_path)
	end
	local start_position = start_place and start_place.position
	if start_place and start_place.file_path ~= file_path then
		log(string.format("[resume] %s: %s is the same song as %s, so it continues where that stopped", context_name, file_path, start_place.file_path))
	end

	local track = { file_path = file_path, duration = duration, is_only_file = is_only_file, start_position = start_position,
		place = start_place, fade_in = is_new_context }

	-- A song's ending is often near silence, so a looping song resumed there fades in unheard, and the loop brings its start in loud.
	-- So one with less than LOOP_RESUME_MARGIN_SECONDS left after its fade-in starts over from its beginning instead.
	local song_seconds_left = start_position and plays_looping(is_only_file, context_name)
		and AudioClient.seconds_left_on_resume(start_place.file_path, start_position, duration)
	if song_seconds_left then
		local fade_seconds = SituationSettings.fade_seconds(context_name) or mod:get("fade_seconds")
		local seconds_left = song_seconds_left / SituationEffects.speed_for(context_name)
		if seconds_left < fade_seconds + LOOP_RESUME_MARGIN_SECONDS then
			-- Only a song that has to be opened again goes by the library's length, which it can be past, since some files get a wrong one.
			if seconds_left < 0 then
				log(string.format("[resume] %s: %s stopped at %.1fs, past the %.1fs Windows gives it, so it cannot be opened there and starts over",
					context_name, file_path, start_position, duration))
			else
				log(string.format("[resume] %s: %s has %.1fs left, so it starts over instead of fading in over its ending",
					context_name, file_path, seconds_left))
			end
			track.start_position = nil
		end
	end

	-- A lone song that the new context's folder holds alone too keeps playing instead of starting over.
	-- The player put the same song in both folders, so it is one piece of music across both contexts.
	local previous = playing_track
	if is_new_context and is_only_file and previous and previous.is_only_file and AudioClient.is_playing()
		and Library.same_song(previous.file_path, file_path) and AudioClient.retarget(file_path, track_opts(context_name, folder, track)) then
		log(string.format("[playback] %s: continuing %s, the same song as %s", context_name, file_path, previous.file_path))
		ResumePoints.start(file_path, true, start_place)
		playing_track = { context_name = context_name, file_path = file_path, duration = duration, is_only_file = true, position = previous.position }
		return
	end

	-- The keys start their songs through play_manual_pick, which names them itself.
	if mod:get("song_change_messages") then
		Messages.show("song_now_playing", song_name(file_path))
	end

	play_track(context_name, folder, track)
end

-- Context changes are debounced, so a state that flickers and returns does not restart the track.
local DEBOUNCE_SECONDS = 0.6

-- Each change restarts the debounce, so states that keep flickering would never settle, as with the holds set to 0.
-- A pending change commits after this long anyway.
local MAX_DEBOUNCE_SECONDS = 3

-- Leaving the hub reports a loading screen for 1 to 2 seconds before the preparation screen.
-- So a change to a loading context waits LOADING_DEBOUNCE_SECONDS, and the hub song carries on into the preparation screen's.
-- The briefing after the preparation screen takes the normal wait, since nothing that brief comes between them.
-- A level reached from a loading screen can start an intro or a cutscene a moment later, as the prologue does.
-- So the first situation after a loading screen waits as long.
-- The hub, the preparation screen, and the intro are left out, since nothing replaces them a moment after they arrive.
-- The intro lasts about 5 seconds, so the long wait would leave its song almost no time.
local SETTLED_ARRIVALS = { hub = true, mission_preparation = true, mission_intro = true }
local LOADING_DEBOUNCE_SECONDS = 3
local LOADING_CONTEXTS = {}
for _, context in ipairs(Contexts.list) do
	LOADING_CONTEXTS[context.id] = context.loading_screen
end

local pending_context = nil

-- How long the pending change waits for quiet, which is longer around a loading screen.
local function debounce_seconds()
	if LOADING_CONTEXTS[pending_context] and current_context ~= "mission_preparation" then
		return LOADING_DEBOUNCE_SECONDS
	end
	if LOADING_CONTEXTS[current_context] and pending_context ~= nil and not SETTLED_ARRIVALS[pending_context] then
		return LOADING_DEBOUNCE_SECONDS
	end
	return DEBOUNCE_SECONDS
end

local debounce_elapsed = 0
local pending_elapsed = 0
local has_pending_change = false
local replay_requested = false -- True when the current context should play again once the pending change commits.

-- True when Let Songs Finish holds the change to `next_context` back until the song playing now ends.
-- Only a situation that ranks no higher waits, since a fight or a boss should not wait for a calm song.
-- Nothing waits for a song of a situation that ends at once, as Spectating does.
-- Only a change to the player's own songs waits, so Vanilla, Silence, and a folder with no songs still take over at once.
-- So does a folder whose songs would not play, since the game's music plays there.
-- A folder that holds only markers has no songs, since its marker plays the game's music or silence for good.
local function waits_for_song(next_context)
	if not mod:get("let_songs_finish") or paused or not current_folder or not AudioClient.is_playing() then
		return false
	end

	local playing_entry = Contexts.get(current_context)
	local next_entry = next_context and Contexts.get(next_context)
	if not (playing_entry and playing_entry.priority and next_entry and next_entry.priority) then
		return false
	end
	if playing_entry.ends_at_once then
		return false
	end
	if next_entry.priority > playing_entry.priority then
		return false
	end

	local next_folder = SituationFolders.folder_for(next_context)
	return source_of(next_context) == "custom" and not SituationFolders.gave_up(next_folder) and Library.has_songs(next_folder)
end

local function commit_pending_context()
	has_pending_change = false
	local replay = replay_requested
	replay_requested = false

	if pending_context == current_context and not replay then
		-- A flicker round-tripped back to what is already playing, so the song plays on.
		-- The intensity can have changed during the flicker, when the song did not follow it.
		follow_intensity_effects()
		-- The song's own situation is back, so it no longer has to end, and loops again if it should.
		if context_after_song then
			log(string.format("[playback] %s: back before the song ended, so %s no longer waits", current_context, tostring(context_after_song)))
			context_after_song = nil
			local is_looping = SituationSettings.loops(playing_track.is_only_file, playing_track.context_name)
			AudioClient.set_loop(is_looping, not is_looping and playing_track.duration or nil)
		end
		return
	end

	if not replay and waits_for_song(pending_context) then
		log(string.format("[playback] %s: letting %s finish before %s", current_context, playing_track.file_path, tostring(pending_context)))
		context_after_song = pending_context
		-- A looping song would never end, so it plays to the end of the pass it is in.
		AudioClient.set_loop(false, playing_track.duration)
		return
	end

	current_context = pending_context
	play_context(pending_context, true) -- true marks a real context change.
end

-- Plays the current context again, as after a rescan or a changed setting.
-- While a change is still settling, that waits for its commit, which plays anyway, so the music does not crossfade twice.
-- A situation waiting for a song to finish takes over instead, since the replay starts its music anew anyway.
local function replay_current_context()
	if has_pending_change then
		replay_requested = true
		return
	end

	if context_after_song then
		hand_over_to_waiting_situation()
		return
	end
	play_context(current_context, true)
end

-- True when `context_name` plays a custom song or silence once it takes over, by its choice and its listed files.
-- A folder with a Vanilla marker counts as neither, since its pick is only drawn then.
local function will_silence_game_music(context_name)
	if not Suppression.can_silence(silenced_context(context_name)) then
		return false
	end

	local source = source_of(context_name)
	if source ~= "custom" then
		return source == "silence"
	end

	local folder = SituationFolders.folder_for(context_name)
	return AudioClient.available() and not SituationFolders.gave_up(folder) and Library.has_files(folder) and not Library.has_vanilla_marker(folder)
end

-- Keeps the situation the player is in now silent while the pause lasts.
-- Nothing is picked for it and no resume point is used up, so a situation that passes by unheard leaves its songs as they were.
-- VanillaVolume keeps the game's own music silent, which still plays on in a situation that has it, so the pause ends in the middle of it.
hold_pause = function()
	-- Its horde, boss fight, or event is over, or a loading screen came, so the paused song gives way like any other song.
	if playing_track and ResumePoints.is_over(playing_track.context_name, current_context) then
		remember_playing_track(current_context)
		playing_track = nil
	end

	local source = current_context and source_of(current_context) or "game"
	local is_song_here = playing_track ~= nil and playing_track.context_name == current_context and source == "custom"
		and playing_track.folder == SituationFolders.folder_for(current_context)
	current_folder = is_song_here and playing_track.folder or nil
	context_status = SOURCE_NAMES[source] .. ", paused"

	-- The game's music is silenced for the song or silence that the end of the pause brings, so none of it is heard then.
	local is_silenced = current_context ~= nil and will_silence_game_music(current_context)
	if is_song_here then
		is_silenced = playing_track.marker ~= "vanilla"
	end
	if not is_silenced then
		Suppression.release()
	elseif not Suppression.serves(silenced_context(current_context)) then
		silence_game_music(current_context)
	end
end

-- Silences the game's own music for the pending change through its wait, so that music does not play until the song starts.
-- A change that turned back, or that brings the game's music, leaves nothing silenced for it.
local function silence_for_pending_change()
	local is_waiting = has_pending_change and pending_context ~= nil and pending_context ~= current_context
	Suppression.prepare(is_waiting and will_silence_game_music(pending_context) and pending_context or nil)
end

local function on_context_change(new_context, old_context, boss_breed)
	-- Boss events still arrive while the mod is off, since they are not hooks. Turning it back on catches up anyway.
	if not enabled then
		return
	end

	log(string.format("[context] %s -> %s%s",
		tostring(old_context), tostring(new_context),
		boss_breed and (" (breed=" .. boss_breed .. ")") or ""))

	if not has_pending_change then
		pending_elapsed = 0
	end

	pending_context = new_context
	debounce_elapsed = 0
	has_pending_change = true
	-- It does not wait for the next update, so the game's state is silenced in the same update that set it.
	silence_for_pending_change()
end

-- Menu silences the game's music of the situation underneath, so a change there while Menu plays silences the new one's.
local function on_under_menu_change()
	if current_context == "menu" and Suppression.engaged() then
		silence_game_music(current_context)
	end
end

-- Horde's and Event's song crossfades between Effects at High and Effects at Low as the game reports their intensity higher or lower.
-- An intensity clears only once its situation is over, when the next situation's song brings its own effects.
-- A change while another situation is settling waits for that to settle, and commit_pending_context() follows it if the situation is back.
-- A switch of override folder follows through the regular check for those.
local function on_intensity_change(name, value)
	if value and current_context == name and not has_pending_change then
		follow_intensity_effects()
	end
end

-- Call once, after the init of playlist.lua and situation_settings.lua, since it sets the playlist's order at once.
-- `options.notify_control` shows a key's message, unless For Key Presses is off.
-- The rest of `options` is `log` and the modules it works with, each under its file's name.
function SituationPlayback.init(dmf_mod, options)
	mod = dmf_mod
	log = options.log
	notify_control = options.notify_control
	Context = options.context
	Library = options.library
	Suppression = options.suppression
	VanillaVolume = options.vanilla_volume
	AudioClient = options.audio_client
	Playlist = options.playlist
	ResumePoints = options.resume_points
	SituationSettings = options.situation_settings
	SituationFolders = options.situation_folders
	SituationEffects = options.situation_effects
	Loudness = options.loudness
	Lowering = options.lowering
	Messages = options.messages
	OnScreenMessage = options.on_screen_message
	RemovedSongs = options.removed_songs

	follow_shuffle(nil)
	Context.on_change(on_context_change)
	Context.on_under_menu_change(on_under_menu_change)
	Context.on_intensity_change(on_intensity_change)
end

-- The situation playing now, or nil.
function SituationPlayback.current_context()
	return current_context
end

-- What a situation plays, from its setting: "custom", "game", or "silence".
function SituationPlayback.source_of(context_name)
	return source_of(context_name)
end

-- ###########################################################################
-- Playback Controls
-- ###########################################################################
-- The song keys in the Playback Controls group, which DMF calls once per press.
-- setting_controls.lua has the keys and buttons that change a setting or bring removed songs back.
-- Manual control only steers the situation playing now, so it does none of a context change's work.
-- The next context change still starts its own pick.
-- While a change is still settling, a key acts on what plays now.

-- True while one of the player's songs plays for the current situation, or is paused there, the only music the keys act on.
-- A marker's pick among songs counts too, so the keys move on from it.
-- A lone marker does not, since there is nothing to move on to.
local function has_song_to_control()
	if not enabled or current_folder == nil or playing_track == nil or not AudioClient.available() then
		return false
	end
	if marker_pick() then
		return not playing_track.is_only_file
	end
	return paused or AudioClient.is_playing()
end

-- Seconds into the song playing now, or into the paused song while its own situation is back.
local function song_position()
	if paused then
		return current_folder and playing_track.position or 0
	end
	return AudioClient.position()
end

-- The folder playing now as the player knows it: its situation's name, and an override folder's name after it.
-- An example is "Boss (chaos_spawn)".
-- The situation is the folder's own, which is Boss while Boss Near plays Boss's songs.
-- A removal lasts beyond this situation, so its messages say where the song was taken out.
-- The pattern that joins the two names is localized too, since languages set such a name apart in their own ways.
local function folder_label()
	local main_folder, override = current_folder:match("^([^/]+)/?(.*)$")
	local situation = mod:localize("source_" .. main_folder)
	if override == "" then
		return situation
	end
	return mod:localize("override_folder_label", situation, override)
end

-- `control` names the key in the log.
-- While a Vanilla marker is the pick, the message says the game's music plays, so the key's silence has a reason.
local function say_no_song(control)
	if marker_pick() == "vanilla" then
		log(string.format("[control] %s: the game's music plays for %s, which the key cannot act on", control, playing_track.file_path))
		notify_control("control_game_music_playing")
		return
	end
	log(string.format("[control] %s: none of your songs plays", control))
	notify_control("control_no_song")
end

-- How long a key's switch from the song playing now to its own start takes.
-- Two copies of one song crossfading sound like an echo, so this is just long enough to avoid a click.
local SAME_SONG_FADE_SECONDS = 0.1

-- Crossfades to `file_path` from the folder playing now over the Key Fade Length, which ends a pause.
-- Without `start_position`, even the song playing now starts over in a fresh stream instead of reviving the copy that fades out.
local function play_manual_pick(file_path, duration, is_only_file, start_position)
	local is_same_song = file_path == playing_track.file_path
	local fade_seconds = mod:get("key_fade_seconds")
	if not start_position and AudioClient.is_playing() and is_same_song then
		fade_seconds = math.min(fade_seconds, SAME_SONG_FADE_SECONDS)
	end

	paused = false
	if Library.marker(file_path) then
		play_marker_pick(current_context, file_path, is_only_file, fade_seconds)
	else
		-- The game's music played for a Vanilla marker, so it is silenced again for the song.
		if marker_pick() == "vanilla" then
			silence_game_music(current_context)
		end
		context_status = SOURCE_NAMES.custom
		play_track(current_context, current_folder, { file_path = file_path, duration = duration, is_only_file = is_only_file,
			start_position = start_position, fade_in = true, fade_seconds = fade_seconds })
	end

	-- A key's own message names the song it starts, so For Song Changes only names that song while For Key Presses is off.
	-- A key that keeps the same song, as Restart Song and Resume do, changes no song.
	if not is_same_song and mod:get("song_change_messages") and not mod:get("key_press_messages") then
		Messages.show("song_now_playing", pick_name(file_path))
	end
end

-- Plays the paused song or marker's pick on from where it stopped.
local function resume_paused_song()
	-- Shuffle can have changed for another situation, or in a menu, since the pause began.
	follow_shuffle(current_context)
	play_manual_pick(playing_track.file_path, playing_track.duration, playing_track.is_only_file, playing_track.position)
end

-- Starts the song playing or paused now over from its file.
-- A song whose file a rescan no longer finds in the folder keeps playing, since opening the file again would fail and lose it.
local function restart_playing_song()
	local file_path, duration, is_only_file = Library.find_file(current_folder, playing_track.file_path)
	if not file_path then
		log(string.format("[control] %s: %s is no longer in %s, so it keeps playing", current_context, playing_track.file_path,
			current_folder))
		if paused then
			resume_paused_song()
		end
		notify_control("control_song_gone", folder_label(), song_name(playing_track.file_path))
		return
	end

	play_manual_pick(file_path, duration, is_only_file)
	notify_control("control_restart_song", song_name(file_path))
end

-- Ends a pause for the situation the player is in now, and says what plays.
-- The paused song continues in its own situation, and any other plays as if it had just started.
-- With no pause to end, it says that none of your songs plays, for a key named `control` that found none to act on.
local function end_pause_or_say_no_song(control)
	if not paused then
		say_no_song(control)
		return
	end

	log(string.format("[control] %s: %s ends the pause", tostring(current_context), control))
	local continues_song = current_folder ~= nil
	if continues_song then
		resume_paused_song()
		if not AudioClient.available() then
			hand_back(NO_OUTPUT_STATUS)
		end
	else
		remember_playing_track(current_context)
		playing_track = nil
		play_context(current_context, true, true)
	end

	if not AudioClient.is_playing() then
		notify_control("song_now_playing", mod:localize(Suppression.engaged() and "silence_pick_name" or "vanilla_pick_name"))
	else
		notify_control(continues_song and "control_resumed" or "song_now_playing", song_name(playing_track.file_path))
	end
end

-- True when the song playing or paused now is the only one its folder still holds.
-- A song that a rescan took out of the folder is not, even when the folder holds one song.
local function is_lone_song()
	local file_path, _, is_only_file = Library.find_file(current_folder, playing_track.file_path)
	return file_path ~= nil and is_only_file
end

-- The Next Song key: crossfades to another song from the folder playing now.
-- The skipped song keeps no resume point, since the song that replaces it is the one a later context change remembers.
function SituationPlayback.next_song()
	if not has_song_to_control() then
		end_pause_or_say_no_song("next song")
		return
	end

	-- While Let Songs Finish holds a change back, moving on means going to the situation that waits.
	if context_after_song then
		log(string.format("[control] %s: next song, so %s takes over now", current_context, context_after_song))
		hand_over_to_waiting_situation(true)
		if AudioClient.is_playing() and playing_track then
			notify_control("control_next_song", song_name(playing_track.file_path))
		end
		return
	end

	-- Starting a folder's only song over is what Restart Song does, so Next keeps it playing, resumes it if paused, and says why.
	if is_lone_song() then
		log(string.format("[control] %s: next song, but %s has no other song", current_context, current_folder))
		if paused then
			resume_paused_song()
		end
		notify_control("control_only_song", folder_label(), song_name(playing_track.file_path))
		return
	end

	-- A rescan can empty the folder while its song still plays, and nothing replaces that song then.
	local file_path, duration, is_only_file = Playlist.next(current_folder, playing_track.file_path)
	if not file_path then
		log(string.format("[control] %s: next song, but %s has no songs left", current_context, current_folder))
		if paused then
			resume_paused_song()
		end
		notify_control("control_no_songs_left", folder_label())
		return
	end

	log(string.format("[control] %s: next song", current_context))
	Playlist.add_played(playing_track.file_path)
	play_manual_pick(file_path, duration, is_only_file)
	notify_control("control_next_song", pick_name(file_path))
end

-- A marker's pick is no song of the mod's to start over or pause, so those keys say no song plays.
function SituationPlayback.restart_song()
	if not has_song_to_control() or marker_pick() then
		end_pause_or_say_no_song("restart song")
		return
	end

	log(string.format("[control] %s: restart song", current_context))
	restart_playing_song()
end

-- Previous Song goes back only within this many seconds into a song, and later starts the song over, as most music players do.
-- They are real seconds, so a song at another speed gives the player as long to press the key again.
local PREVIOUS_SONG_SECONDS = 3

-- The Previous Song key: goes back to the song that played before in this situation, or starts the song playing now over.
function SituationPlayback.previous_song()
	if not has_song_to_control() then
		end_pause_or_say_no_song("previous song")
		return
	end

	local file_path, duration, is_only_file = nil, nil, nil
	if song_position() / SituationEffects.speed_for(current_context) < PREVIOUS_SONG_SECONDS then
		file_path, duration, is_only_file = Playlist.previous(current_folder, playing_track.file_path)
	end

	if not file_path then
		-- Nothing played before the marker's pick, which cannot be started over.
		if marker_pick() then
			end_pause_or_say_no_song("previous song")
			return
		end
		log(string.format("[control] %s: previous song, starting this one over", current_context))
		restart_playing_song()
		return
	end

	log(string.format("[control] %s: previous song", current_context))
	play_manual_pick(file_path, duration, is_only_file)
	notify_control("control_previous_song", pick_name(file_path))
end

-- The Pause / Resume key: silences all music, your songs and the game's, until the next press or another key ends the pause.
function SituationPlayback.pause_song()
	if paused or not enabled then
		end_pause_or_say_no_song("resume")
		return
	end

	log(string.format("[control] %s: pause", tostring(current_context)))
	if has_song_to_control() and not marker_pick() then
		playing_track.position = AudioClient.position()
		local song_length, song_length_is_real = AudioClient.duration()
		playing_track.song_length = song_length or playing_track.duration
		playing_track.song_length_is_real = song_length_is_real
		AudioClient.stop(mod:get("key_fade_seconds"))
		notify_control("control_paused", song_name(playing_track.file_path))
	else
		-- A marker stays the situation's pick, and otherwise playing_track is a song that stopped before.
		if marker_pick() then
			playing_track.position = 0
		else
			playing_track = nil
		end
		notify_control("music_paused")
	end

	if playing_track then
		playing_track.folder = current_folder
	end
	paused = true
	if context_after_song and not playing_track then
		-- The song it waited for is already gone, as after the audio output was lost, so nothing is left to wait for.
		hand_over_to_waiting_situation()
	else
		hold_pause()
	end
end

-- The song the first press of Remove from Rotation asked about: file_path, and the seconds left for a second press.
-- Removing takes two presses, so a stray key press cannot take a song out of rotation.
local removal_asked = nil

-- Forgets the first press once its time is over. Call on every update.
local function expire_removal(dt)
	if not removal_asked then
		return
	end

	removal_asked.seconds_left = removal_asked.seconds_left - dt
	if removal_asked.seconds_left <= 0 then
		removal_asked = nil
	end
end

-- Takes the song playing now out of its folder's rotation and moves on, as Next Song does.
-- After the folder's last song, the situation plays again, which falls back as for an empty folder.
-- A pause lasts, since the key asks for no music, and its end picks another song.
local function remove_playing_song()
	local file_path = playing_track.file_path
	RemovedSongs.add(file_path)
	Library.remove_file(file_path)
	ResumePoints.keep_only(function(kept_path) return kept_path ~= file_path end)
	Loudness.forget(file_path)
	log(string.format("[control] %s: removed %s from rotation", current_context, file_path))
	local label = folder_label()

	if paused then
		-- The situations that share the song still continue it from here.
		ResumePoints.stop(stopping_point())
		playing_track = nil
		if context_after_song then
			-- The situation that waited for the song to end has nothing left to wait for.
			hand_over_to_waiting_situation()
		else
			hold_pause()
		end
		notify_control("control_removed_song", label, pick_name(file_path))
		return
	end

	-- The situation plays again at once, even while a change is still settling, so the removed song never plays on.
	local next_path, duration, is_only_file = Playlist.next(current_folder, file_path)
	if next_path then
		play_manual_pick(next_path, duration, is_only_file)
	else
		play_context(current_context, true, true)
	end

	-- Shown after the replay, so the removal is the message that stays, not the song the next folder starts.
	notify_control("control_removed_song", label, pick_name(file_path))
end

-- The Remove from Rotation key: the first press asks, and a second press while the question shows removes the song.
-- The file stays on disk. Restore All Removed Songs puts every removed song back.
function SituationPlayback.remove_song()
	if not has_song_to_control() then
		say_no_song("remove song")
		return
	end

	if removal_asked and removal_asked.file_path == playing_track.file_path then
		removal_asked = nil
		remove_playing_song()
		return
	end

	-- A second press counts for as long as the question shows, fade out included, so a press while it shows always removes the song.
	-- That holds with For Key Presses off too, when no question shows.
	removal_asked = { file_path = playing_track.file_path, seconds_left = OnScreenMessage.seconds_shown() }

	if mod:get("key_press_messages") then
		Messages.show("control_remove_confirm", folder_label(), pick_name(playing_track.file_path))
	end
end

-- Makes the song playing now follow Repeat Song, so the setting takes effect without waiting for the next song.
-- A paused song follows it once it resumes, since resuming starts it again.
local function apply_repeat_song()
	if not has_song_to_control() or paused or marker_pick() then
		return
	end

	local is_looping = plays_looping(playing_track.is_only_file, playing_track.context_name)
	if AudioClient.set_loop(is_looping, not is_looping and playing_track.duration or nil) then
		log(string.format("[playback] %s: %s %s", current_context, playing_track.file_path, is_looping and "loops now" or "plays to its end now"))
	else
		log(string.format("[playback] %s: %s is too close to its end to loop, so it starts over once it ends", current_context, playing_track.file_path))
	end
end

-- What plays and what waits to play, for the debug overlay. Kept to plain values, so building it never changes what plays.
function SituationPlayback.snapshot()
	local _, _, song_level, song_measured = AudioClient.levels()
	-- The paused song shows only in its own situation, since the end of the pause brings another one's music anywhere else.
	local is_song_paused = paused and current_folder ~= nil and not playing_track.marker
	local song = (AudioClient.is_playing() or is_song_paused) and playing_track and playing_track.file_path or nil

	-- AudioClient no longer plays a paused song, so its length is the one it had when it was paused.
	-- Its level is the one it resumes at, since a resume sets the level again.
	local duration, duration_is_real = AudioClient.duration()
	if is_song_paused then
		duration, duration_is_real = playing_track.song_length, playing_track.song_length_is_real
		song_level = Loudness.level(playing_track.file_path)
		song_measured = Loudness.is_measured(playing_track.file_path)
	end

	-- The situation Menu plays over, with what it is set to, so the overlay can name it apart from the menu's own names.
	local underneath = current_context and Contexts.is_on_top(current_context) and Context.under_menu() or nil

	local fading_in, fading_out = AudioClient.fades()

	local pending_seconds = nil
	if has_pending_change then
		pending_seconds = math.max(0, math.min(debounce_seconds() - debounce_elapsed, MAX_DEBOUNCE_SECONDS - pending_elapsed))
	end

	return {
		context = current_context,
		situation = current_context and mod:localize("source_" .. current_context) or nil,
		idle = not current_context and Context.idle_reason() or nil,
		status = context_status,
		paused = paused,
		skipped = current_context and Context.skipped() or nil,
		pending = has_pending_change and (pending_context or "none") or nil,
		pending_length = has_pending_change and debounce_seconds() or nil,
		after_song = context_after_song,
		folder = current_folder,
		overrides = SituationFolders.override_names(current_context, current_folder),
		underneath = underneath and mod:localize("source_" .. underneath) or nil,
		underneath_source = underneath and source_of(underneath) or nil,
		pending_seconds = pending_seconds,
		song = song and song_name(song),
		position = song_position(),
		duration = duration,
		duration_is_real = duration_is_real,
		song_level = song_level,
		song_measured = song_measured,
		fade_in = fading_in,
		fade_out = fading_out and {
			song = song_name(fading_out.file_path),
			level = fading_out.level,
			seconds_left = fading_out.seconds_left,
			more = fading_out.more,
		} or nil,
	}
end

-- Settings that decide how the context resolves, so it resolves again when one changes.
local RESOLVING_SETTINGS = {
	horde_follows = true,
	horde_high_enemies = true,
	captain_boss_music = true,
	daemonhost_boss_music = true,
	weakened_boss_music = true,
	mid_event_music = true,
	end_event_music = true,
	escape_event_music = true,
	operation_event_music = true,
	event_hordes_keep_event = true,
	source_meat_grinder = true,
	meat_grinder_situation = true,
	-- Menu takes over or leaves the situation underneath playing by its choice and its songs.
	source_menu = true,
}

-- Applies a changed setting that decides which situation plays, or how the situation playing now plays.
-- Returns true when nothing else is left to do for the setting.
function SituationPlayback.apply_setting(setting_id)
	-- The Meat Grinder's own choice reaches the last branch below when it moves between Silence and its folder.
	-- Both resolve meat_grinder, so the situation itself stays the same.
	-- A situation that can be skipped changes what resolves when it moves to or from Skip.
	local skippable_source = setting_id:match("^source_(.+)$")
	if RESOLVING_SETTINGS[setting_id] or (skippable_source and Contexts.can_skip(skippable_source)) then
		local previous_context = Context.current()
		Context.refresh(mod)

		-- A change the setting made is the player's own, so it takes over at once, without the waits meant for the game's flickers.
		-- A change the game made before keeps its wait.
		-- The commit plays the new situation by its current choice, so the last branch below has nothing left to do.
		-- When the setting brings back the situation still playing, the commit changes nothing, and the last branch plays it by its new choice.
		if enabled and has_pending_change and Context.current() ~= previous_context then
			local playing_context = current_context
			commit_pending_context()
			if current_context ~= playing_context then
				return true
			end
		end
	end

	if setting_id == "shuffle" or setting_id == "shuffle_" .. tostring(current_context) then
		follow_shuffle(current_context)
	elseif setting_id == "repeat_song" or setting_id == "repeat_" .. tostring(current_context) then
		apply_repeat_song()
	elseif SituationEffects.is_routing_setting(setting_id, current_context) then
		-- The song playing now follows at once, so the player hears what the choice does.
		follow_effects()
	elseif setting_id == "let_songs_finish" and not mod:get("let_songs_finish") and context_after_song then
		-- Nothing waits for a song with the setting off, so the situation that waited takes over at once.
		log(string.format("[playback] %s: let songs finish turned off, so %s takes over now", current_context, context_after_song))
		hand_over_to_waiting_situation()
	elseif enabled and current_context and setting_id == "volume_" .. current_context then
		AudioClient.set_share(SituationSettings.volume_share(current_context))
	elseif enabled and current_context and (setting_id == "own_fade_" .. current_context or setting_id == "fade_seconds_" .. current_context) then
		AudioClient.set_end_fade_seconds(SituationSettings.fade_seconds(current_context))
	elseif enabled and current_context and (setting_id == "source_" .. current_context
		or (SituationFolders.borrows(current_context) and setting_id == "source_" .. Contexts.fallback(current_context))) then
		-- The context playing now follows its new setting at once, or its fallback's, which it follows while it borrows its folders.
		-- A custom song that is already playing keeps playing.
		local source = source_of(current_context)
		if source == "game" or source == "silence" or not AudioClient.is_playing() then
			replay_current_context()
		end
	else
		return false
	end
	return true
end

-- False while the mod is turned off in the mod options.
function SituationPlayback.is_on()
	return enabled
end

-- Lets the playback start again. Context.relearn() then reports the situation to play.
function SituationPlayback.turn_on()
	enabled = true
end

-- Hands the music back to the game, and keeps it there until turn_on().
-- DMF's initial call only reports the saved state, before anything plays.
function SituationPlayback.turn_off(initial_call)
	enabled = false

	if initial_call then
		return
	end

	-- A song that is turned off mid-mission continues from there if the mod is turned on again before the next loading screen.
	remember_playing_track(nil)
	has_pending_change = false
	replay_requested = false
	context_after_song = nil
	current_context = nil
	current_folder = nil
	playing_track = nil
	paused = false
	hand_back()
end

-- Plays the situation the game is in, once everything the playback needs has started.
function SituationPlayback.start()
	playback_lost = not AudioClient.available()
	if playback_lost then
		local reason = tostring(AudioClient.error())
		log("[player] unavailable: " .. reason)
		Messages.show_error("error_audio_unavailable")
	end

	-- The context can resolve before Library and AudioClient are ready.
	-- Re-evaluate now, bypassing the debounce, since this is a one-off catch-up.
	has_pending_change = false
	if enabled then
		current_context = Context.current()
		play_context(current_context, true)
	end
end

-- Plays by the files as they are now, once the library has listed the folders again.
function SituationPlayback.files_listed()
	-- A context that played the game's music for lack of files starts its new track now, not at its next change.
	-- A custom track that is playing or paused keeps playing or paused, and the next pick uses the new list.
	-- A marker's pick lasts until the situation changes, so it stays too.
	if enabled and not AudioClient.is_playing() and not paused and not marker_pick() then
		replay_current_context()
	end
end

-- Keeps the playback in step with the audio output, the volume, and the folders that apply. Call on every update.
function SituationPlayback.update(dt)
	expire_removal(dt)
	if enabled then
		Loudness.update(playing_track and playing_track.file_path, current_folder, current_context)
	end

	AudioClient.set_lowered_target(Lowering.update(dt, current_context))
	AudioClient.update(dt)

	-- The song counts as played from here on, also when the situation changes or a key skips it before it ends.
	if current_folder and AudioClient.is_playing() and AudioClient.elapsed() >= QUICK_END_SECONDS then
		SituationFolders.reset_quick_ends(current_folder)
	end

	-- The position is kept on every tick, since the song is already gone by the time playback is found to have stopped.
	if playing_track and AudioClient.is_playing() then
		playing_track.position = AudioClient.position()
	end

	-- Playback that stops working hands the music back to the game at once, not at the next context change.
	-- Playback that works again, such as once a headset is plugged back in, takes over again at once too.
	local available = AudioClient.available()
	if not playback_lost and not available then
		playback_lost = true
		if was_playing and playing_track and playing_track.position then
			ResumePoints.interrupt(playing_track.context_name, playing_track.file_path, playing_track.position)
		end
		-- A pause stays silent without an audio output too.
		if not paused then
			Suppression.release()
			context_status = NO_OUTPUT_STATUS
		end
	elseif playback_lost and available then
		playback_lost = false
		if paused then
			hold_pause()
		elseif marker_pick() == "vanilla" then
			-- The game's music went on playing for the marker's pick, so only the tag changes back.
			context_status = VANILLA_PICK_STATUS
		elseif marker_pick() == "silence" then
			-- The game's music played while there was no audio output, so it is silenced again for the marker's pick.
			silence_game_music(current_context)
			context_status = SILENCE_PICK_STATUS
		elseif enabled then
			replay_current_context()
		end
	end
	was_playing = AudioClient.is_playing()

	-- An override folder can start to apply while the context stays the same, as when the game names a boss after its music started.
	-- During a pause, the check finds out whether its end still brings the paused song, as after a changed file or folder.
	override_check_elapsed = override_check_elapsed + dt
	if override_check_elapsed >= OVERRIDE_CHECK_SECONDS then
		override_check_elapsed = 0
		if paused and not has_pending_change and not context_after_song then
			hold_pause()
		elseif enabled and current_folder and not has_pending_change and not context_after_song then
			local folder = SituationFolders.folder_for(current_context)
			if folder ~= current_folder then
				log(string.format("[playback] %s: switching from the %s folder to the %s folder", current_context, current_folder, folder))
				remember_playing_track(current_context)
				play_context(current_context, true)
			end
		end
	end
end

-- Commits a change of situation once it has settled. Call on every update, after update().
function SituationPlayback.update_pending_change(dt)
	if enabled and has_pending_change then
		debounce_elapsed = debounce_elapsed + dt
		pending_elapsed = pending_elapsed + dt

		if debounce_elapsed >= debounce_seconds() or pending_elapsed >= MAX_DEBOUNCE_SECONDS then
			commit_pending_context()
		end
	end

	if enabled then
		-- Whether the pending situation plays a custom song can change during its wait, as with its setting or the audio output.
		silence_for_pending_change()
		VanillaVolume.update(dt, mod:get("vanilla_music_volume") / 100, paused)
	end
end

return SituationPlayback
