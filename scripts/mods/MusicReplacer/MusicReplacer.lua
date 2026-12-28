local mod = get_mod("MusicReplacer")

-- mod:io_dofile paths are relative to "mods/" and include this mod's own folder name.
local Contexts = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")
local Context = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/context")
local Suppression = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/suppression")
local GameEngine = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/game_engine")
local VanillaVolume = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/vanilla_volume")
local Library = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/library")
local Playlist = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/playlist")
local OverrideFolders = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/override_folders")
local FolderNames = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/folder_names")
local RemovedSongs = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/removed_songs")
local SettingsFile = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/settings_file")
local ResumePoints = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/resume_points")
local EventProbe = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/diagnostics/event_probe")
local GameCheck = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/diagnostics/game_check")
local MissionProbe = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/diagnostics/mission_probe")
local Bosses = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/bosses")
local Dialogue = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/dialogue")
local Enemies = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/enemies")
local Hits = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/hits")
local Hordes = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/hordes")
local VoiceChat = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/voice_chat")
local Spectating = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/spectating")
local Fonts = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/fonts")
local OldFiles = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/old_files")
local BossProbe = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/diagnostics/boss_probe")
local NativeFfi = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/windows/native_ffi")
local SongFile = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/windows/song_file")
local MediaDecoder = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/windows/media_decoder")
local AudioFolders = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/windows/audio_folders")
local XAudio = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/windows/xaudio")
local Player = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/player")
local AudioClient = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/audio_client")
local Reverb = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/reverb")
local Equalizer = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/equalizer")
local Echo = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/echo")
local EffectProfiles = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/effect_profiles")
local LoudnessMeter = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/loudness_meter")
local Loudness = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/loudness")
local DiagnosticLog = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/diagnostics/diagnostic_log")
local DebugOverlay = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/debug_overlay")
local OnScreenMessage = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/on_screen_message")
local Messages = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/messages")

DiagnosticLog.init(mod, NativeFfi)
local log = DiagnosticLog.write
local log_detail = DiagnosticLog.detail
GameCheck.init(mod, log)

-- tools/build.ps1 stamps the packaged info.json with the commit and build time, which tells two builds of one version apart.
-- The console log gets the line too, so a report without the mod's own log file still names the build.
local version_line = string.format("version %s, build %s",
	tostring(mod:get_metadata("version")), tostring(mod:get_metadata("build") or "unknown"))
mod:info("%s", version_line)
log("[startup] " .. version_line)

if mod.tooltip_color_error then
	log("[startup] the tooltips in the mod options have no color: " .. mod.tooltip_color_error)
end

-- ###########################################################################
-- Playback Orchestration
-- ###########################################################################
-- Combines "what context" (context.lua) with "is there a file for it" (library.lua) to decide what audio_client.lua does.
-- Apart from Silence and a pause, the game's music is only silenced once a replacement is available.
-- So a context with no file falls back to the game's music by construction.

local current_context = nil

-- False while the mod is turned off in the mod options.
-- DMF then disables the mod's hooks but keeps calling update, so nothing must start playing while this is false.
local enabled = true

-- True while playback is unavailable: before it has started, while Windows has no audio output, and once it gives up for the session.
local playback_lost = true

-- A track that ends within QUICK_END_SECONDS of starting did not really play, for example because Windows could not decode the file.
-- After MAX_QUICK_ENDS in a row from one folder, that folder stops retrying until the folders are listed again.
-- An override folder then gives way to the next folder, and a context's own folder to the game's music.
local QUICK_END_SECONDS = 3
local MAX_QUICK_ENDS = 3

local quick_ends = {} -- folder -> consecutive tracks from it that ended right after starting.
local gave_up = {} -- folder -> true once that folder stopped retrying.

-- folder -> true for an override folder the library listed songs for, but that had none left to pick, as after files were deleted.
-- It is skipped until the folders are listed again, so the override check does not keep switching back to it.
local emptied = {}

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

local borrows_folders -- Set below, once the folder lookup it needs exists.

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
	if source == "custom" and borrows_folders(context_name) then
		return source_of(Contexts.fallback(context_name))
	end
	return source
end

-- The effect profiles, as effect_profiles.lua numbers them: Global, numbered 0, then Profiles 1 to 3.
local GLOBAL_PROFILE = EffectProfiles.GLOBAL
local PROFILE_COUNT = EffectProfiles.COUNT

-- Profile `profile`'s value of the setting `base`, whose id ends in the profile's number.
-- An example is reverb_room_2, or reverb_room_0 for Global.
local function profile_setting(base, profile)
	return mod:get(EffectProfiles.setting_id(base, profile))
end

-- The settings that decide how each effect sounds, without a profile's number, so a change to one sets that effect of its profile again.
local REVERB_SETTINGS = {
	reverb_room = true, reverb_mix = true, reverb_strength = true, reverb_decay = true, reverb_pre_delay = true,
	reverb_damping = true,
}
local EQ_SETTINGS = {}
for _, band in ipairs(Equalizer.BANDS) do
	EQ_SETTINGS[band.id] = true
end
local ECHO_SETTINGS = { echo_mix = true, echo_feedback = true, echo_delay = true }

-- Gives profile `profile`'s effects the reverb that its Reverb Room and the reverb settings below it describe.
local function apply_reverb(profile)
	AudioClient.set_reverb(profile, Reverb.native(profile_setting("reverb_room", profile), {
		mix = profile_setting("reverb_mix", profile),
		strength = profile_setting("reverb_strength", profile),
		decay = profile_setting("reverb_decay", profile),
		pre_delay = profile_setting("reverb_pre_delay", profile),
		damping = profile_setting("reverb_damping", profile),
	}))
end

-- Gives profile `profile`'s effects the EQ that its band settings describe.
local function apply_eq(profile)
	local gains = {}
	for _, band in ipairs(Equalizer.BANDS) do
		gains[band.id] = profile_setting(band.id, profile)
	end
	AudioClient.set_eq(profile, Equalizer.native(gains))
end

-- Gives profile `profile`'s effects the echo that its Echo Mix, Echo Feedback, and Echo Delay describe.
local function apply_echo(profile)
	AudioClient.set_echo(profile, Echo.native({
		mix = profile_setting("echo_mix", profile),
		feedback = profile_setting("echo_feedback", profile),
		delay = profile_setting("echo_delay", profile),
	}))
end

-- The profile number and the setting without it, for the id of one of a profile's settings, such as 2 and "reverb_room".
-- Returns nil for any other setting.
local function split_profile_setting(setting_id)
	local base, number = setting_id:match("^(.+)_(%d+)$")
	local profile = tonumber(number)
	if not profile or profile < GLOBAL_PROFILE or profile > PROFILE_COUNT then
		return nil
	end
	return base, profile
end

-- The volume settings are percentages of the music's normal level.
-- DMF writes every setting's default from MusicReplacer_data.lua before this script runs, so a setting never reads as nil.
local function custom_volume()
	return mod:get("custom_music_volume") / 100
end

-- A situation's own Volume, as a share of the Custom Music Volume.
-- The Meat Grinder has none, so it plays at the full share.
local function situation_share(context_name)
	local percent = context_name and mod:get("volume_" .. context_name)
	return type(percent) == "number" and percent / 100 or 1
end

-- How much of a resumed looping song has to be left after its fade-in, or it starts over from its beginning.
local LOOP_RESUME_MARGIN_SECONDS = 1

-- A situation's own Fade Length in seconds while its Own Fade Length is on, else nil, so the Playback setting decides.
local function situation_fade_seconds(context_name)
	if not (context_name and mod:get("own_fade_" .. context_name)) then
		return nil
	end
	local seconds = mod:get("fade_seconds_" .. context_name)
	return type(seconds) == "number" and seconds or nil
end

-- Moving from one menu to another, such as from a vendor back to the Esc menu, reports no menu for a moment.
-- So the music stays lowered until no menu has been open for this long.
local MENU_CLOSED_SECONDS = 0.5

local menu_closed_elapsed = MENU_CLOSED_SECONDS

-- The lines of one conversation follow each other with short pauses, so the music stays lowered for this long after a line.
local DIALOGUE_PAUSE_SECONDS = 2

local dialogue_quiet_elapsed = DIALOGUE_PAUSE_SECONDS

-- Menu's own songs are chosen for the menu, so only the situation underneath plays lowered.
-- While Menu waits to take over, the song underneath keeps its level, so it neither swells nor dips before it fades out.
local function is_lowered_for_menu(dt)
	local is_menu_waiting = Context.current() == "menu" and current_context ~= "menu"
	if mod:get("lower_for_menus") and Context.menu_open() and current_context ~= "menu" and not is_menu_waiting then
		menu_closed_elapsed = 0
	elseif not is_menu_waiting then
		menu_closed_elapsed = menu_closed_elapsed + dt
	end
	return menu_closed_elapsed < MENU_CLOSED_SECONDS
end

-- Dialogue lowers whichever song plays, Menu's own included, since the line is what the player listens to then.
-- Dialogue.update runs whatever the setting, so the detailed log names every line.
local function is_lowered_for_dialogue(dt)
	local is_dialogue_playing = Dialogue.update(dt)
	if is_dialogue_playing and mod:get("lower_for_dialogue") then
		dialogue_quiet_elapsed = 0
	else
		dialogue_quiet_elapsed = dialogue_quiet_elapsed + dt
	end
	return dialogue_quiet_elapsed < DIALOGUE_PAUSE_SECONDS
end

-- The seconds since another player last spoke while Lower for Voice Chat was on, or math.huge once that hold is over.
local voice_chat_quiet_elapsed = math.huge

-- Voice chat lowers whichever song plays, as dialogue does, and stays lowered for Voice Chat Hold after the last speech.
-- VoiceChat.update runs whatever the setting, so the detailed log has every start and stop.
local function is_lowered_for_voice_chat(dt)
	local is_player_speaking = VoiceChat.update(dt)
	if is_player_speaking and mod:get("lower_for_voice_chat") then
		voice_chat_quiet_elapsed = 0
		return true
	end

	voice_chat_quiet_elapsed = voice_chat_quiet_elapsed + dt
	if voice_chat_quiet_elapsed < mod:get("voice_chat_hold_seconds") then
		return true
	end
	-- A hold that is over stays over, so a longer hold set later does not lower the music again.
	voice_chat_quiet_elapsed = math.huge
	return false
end

-- Why the music is lowered, "menu", "dialogue", or "voice_chat", for the overlay's marker.
-- A menu wins, since the player is looking at it, and dialogue comes before voice chat.
-- The lowering is the same for all three.
-- It keeps the last reason after they all end, so the marker still names it while the music fades back up.
local lowered_reason = nil

local function lowered_target_now(dt)
	local is_lowered_for_menu_now = is_lowered_for_menu(dt)
	local is_lowered_for_dialogue_now = is_lowered_for_dialogue(dt)
	local is_lowered_for_voice_chat_now = is_lowered_for_voice_chat(dt)
	if is_lowered_for_menu_now then
		lowered_reason = "menu"
	elseif is_lowered_for_dialogue_now then
		lowered_reason = "dialogue"
	elseif is_lowered_for_voice_chat_now then
		lowered_reason = "voice_chat"
	else
		return 1
	end
	return mod:get("lowered_volume") / 100
end

-- The setting each choice a situation can make for itself follows by default: Playback's Shuffle and Repeat Song.
local GROUP_SETTINGS = { shuffle = "shuffle", ["repeat"] = "repeat_song" }

-- The situation's own choice for `kind`, a key of GROUP_SETTINGS, as its setting says: "on", "off", or nil to follow the group's.
local function own_choice(kind, context_name)
	local choice = context_name and mod:get(kind .. "_" .. context_name)
	return (choice == "on" or choice == "off") and choice or nil
end

-- The setting that decides `kind` for `context_name`: the situation's own while it has one, else the group's.
local function deciding_setting(kind, context_name)
	if own_choice(kind, context_name) then
		return kind .. "_" .. context_name
	end
	return GROUP_SETTINGS[kind]
end

-- True when `kind`, a key of GROUP_SETTINGS, is on for the situation, by its own choice or else the group's.
local function is_on_for(kind, context_name)
	local choice = own_choice(kind, context_name)
	if choice then
		return choice == "on"
	end
	return mod:get(GROUP_SETTINGS[kind]) == true
end

-- True when a song loops: a folder's only song always does, and with Repeat Song on for its situation, every song does.
local function loops(is_only_file, context_name)
	return is_only_file == true or is_on_for("repeat", context_name)
end

-- True when a song that starts or changes now loops.
-- A song that Let Songs Finish waits for has to end, so the waiting situation can take over, and so does a key's song in its place.
local function plays_looping(is_only_file, context_name)
	return loops(is_only_file, context_name) and not context_after_song
end

-- The effect profile each value of a situation's own Effects choice plays, where None plays none.
-- A stored value the dropdown no longer offers plays Global, as does a situation with no Effects choice.
local PROFILE_CHOICES = { global = GLOBAL_PROFILE, profile_1 = 1, profile_2 = 2, profile_3 = 3 }

-- The situations with Effects at High Intensity and Effects at Low Intensity, each named as its intensity in context.lua.
-- Mortis Trials Wave follows the event's intensity in its folders only, so it has none.
local INTENSITY_EFFECTS_SITUATIONS = { horde = true, event = true }

-- The effect profile the situation's songs play through, or nil while its Effects choice is None.
local function profile_for(context_name)
	local choice = context_name and mod:get("effects_" .. context_name)

	-- Horde's and Event's own choice gives way to Effects at High or Effects at Low once the game has reported their intensity.
	local intensity = INTENSITY_EFFECTS_SITUATIONS[context_name] and Context.intensity(context_name) or nil
	local intensity_choice = intensity and mod:get(context_name .. "_effects_" .. intensity)
	if intensity_choice and intensity_choice ~= "same" then
		choice = intensity_choice
	end

	if choice == "none" then
		return nil
	end
	return PROFILE_CHOICES[choice] or GLOBAL_PROFILE
end

-- The effects in the order xaudio.lua chains them, which is the order a setup's name lists them in, with the setting that turns each on.
local EFFECT_ORDER = {
	{ name = "eq", use = "use_eq" },
	{ name = "echo", use = "use_echo" },
	{ name = "reverb", use = "use_reverb" },
}

-- The settings of a profile, without its number, that decide which effects and speed its songs play with.
local PROFILE_ROUTING_SETTINGS = { use_eq = true, use_echo = true, use_reverb = true, use_speed = true, playback_speed = true }

-- The name of the effects the situation's songs play through, as xaudio.lua names them, or nil for none.
-- It is its profile's number and the effects its profile turns on, such as "2/eq+reverb".
local function effects_setup(context_name)
	local profile = profile_for(context_name)
	if not profile then
		return nil
	end

	local names = {}
	for _, effect in ipairs(EFFECT_ORDER) do
		if profile_setting(effect.use, profile) == true then
			names[#names + 1] = effect.name
		end
	end
	if #names == 0 then
		return nil
	end
	return profile .. "/" .. table.concat(names, "+")
end

-- How many times faster than recorded the situation's songs play: its profile's Playback Speed while that profile uses it, else 1.
local function speed_for(context_name)
	local profile = profile_for(context_name)
	if not profile or profile_setting("use_speed", profile) ~= true then
		return 1
	end
	return profile_setting("playback_speed", profile) / 100
end

-- The effects and the speed a song plays with, for the log, such as ", effects 2/echo+reverb, speed 150%", or "" for neither.
local function describe_effects(effects, speed)
	local text = effects and (", effects " .. effects) or ""
	if speed ~= 1 then
		text = text .. string.format(", speed %d%%", math.floor(speed * 100 + 0.5))
	end
	return text
end

-- The settings that pick a situation's effects at the game's high or low intensity, by setting, with the situation each belongs to.
local INTENSITY_EFFECTS_SETTINGS = {
	horde_effects_high = "horde",
	horde_effects_low = "horde",
	event_effects_high = "event",
	event_effects_low = "event",
}

-- Plays the song playing now with the effects and speed its situation plays with now, and logs them.
-- With `seconds`, the song crossfades into the effects and glides to the speed over that long, and otherwise it changes at once.
local function follow_effects(seconds)
	if not enabled or not current_context then
		return
	end

	local effects, speed = effects_setup(current_context), speed_for(current_context)
	AudioClient.set_effects(effects, seconds)
	AudioClient.set_speed(speed, seconds)
	local described = describe_effects(effects, speed)
	if described == "" then
		described = ", no effects"
	end
	-- The description starts with ", " to follow a song's other details, which this line has none of.
	log(string.format("[playback] %s: the song playing now plays with %s", current_context, described:sub(3)))
end

-- Moves Horde's or Event's song to the effects of the intensity it has now, over the situation's Intensity Fade.
-- Without an intensity, or in another situation, the song keeps its effects.
local function follow_intensity_effects()
	if INTENSITY_EFFECTS_SITUATIONS[current_context] and Context.intensity(current_context) then
		follow_effects(mod:get(current_context .. "_intensity_fade_seconds"))
	end
end

-- Sets the playlist's order by the situation playing now, since Shuffle can differ per situation.
local function follow_shuffle(context_name)
	Playlist.set_shuffle(is_on_for("shuffle", context_name))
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
		stopped_at, song_length, loops(playing_track.is_only_file, playing_track.context_name), next_context_name)

	if position then
		log(string.format("[resume] %s: remembering %s at %.1fs", playing_track.context_name, playing_track.file_path, position))
	end
end

-- The songs that can still continue where they stopped, which AudioClient keeps open: the remembered ones and the paused one.
local function resumable_songs()
	local songs = ResumePoints.all()
	if paused and playing_track and not playing_track.marker then
		songs[#songs + 1] = { file_path = playing_track.file_path, position = playing_track.position }
	end
	return songs
end

local listed_stamps = {} -- file_path -> its stamp at the last listing.

-- Forgets the remembered songs whose files a listing no longer finds or finds replaced, so none stays open or continues an old file.
-- Takes a listing from Library.on_listed: every file as { file_path, stamp }. A marker is not in it, so it has no stamp.
local function forget_changed_songs(entries)
	local previous_stamps = listed_stamps
	listed_stamps = {}
	for _, entry in ipairs(entries) do
		listed_stamps[entry.file_path] = entry.stamp
	end

	ResumePoints.keep_only(function(file_path)
		local folder = file_path:match("^(.*)/[^/]+$")
		return Library.find_file(folder, file_path) ~= nil and listed_stamps[file_path] == previous_stamps[file_path]
	end)
end

-- The folders under `main_folder` that `context_name` can play from, in order.
-- They are the override folders that apply and have songs, best first, then the main one.
local function folders_under(context_name, main_folder)
	local folders = {}
	local names = OverrideFolders.matching(Library.override_folder_names(main_folder), Context.override_keys(mod, context_name))
	for _, name in ipairs(names) do
		local folder = main_folder .. "/" .. name
		if not gave_up[folder] and not emptied[folder] and Library.has_files(folder) then
			folders[#folders + 1] = folder
		end
	end
	folders[#folders + 1] = main_folder
	return folders
end

-- True when `context_name` has a fallback, as contexts.lua names it, and none of its own folders has songs.
borrows_folders = function(context_name)
	return Contexts.fallback(context_name) ~= nil and #folders_under(context_name, context_name) == 1 and not Library.has_files(context_name)
end

-- The folders `context_name` can play from, in order: its override folders that have songs, then its own.
-- A context that borrows its fallback's folders plays those, looked up by its own override names.
local function folders_for(context_name)
	if borrows_folders(context_name) then
		return folders_under(context_name, Contexts.fallback(context_name))
	end
	return folders_under(context_name, context_name)
end

local function folder_for(context_name)
	return folders_for(context_name)[1]
end

-- True when one of the folders `context_name` plays from has songs to play.
local function has_songs(context_name)
	for _, folder in ipairs(folders_for(context_name)) do
		if not gave_up[folder] and Library.has_files(folder) then
			return true
		end
	end
	return false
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
	AudioClient.stop(key_fade_seconds or situation_fade_seconds(context_name) or mod:get("fade_seconds"))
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
	local speed = speed_for(context_name)

	-- A looping song loops from its first play, with no seam, so it needs no end fade.
	return {
		duration_seconds = not is_looping and duration or nil,
		share = situation_share(context_name),
		effects = effects_setup(context_name),
		speed = speed,
		fade_in = track.fade_in,
		-- A key's own fade wins, and otherwise the situation's own Fade Length, if it has one, sets the crossfade into it.
		fade_seconds = track.fade_seconds or situation_fade_seconds(context_name),
		end_fade_seconds = situation_fade_seconds(context_name),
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

			-- A file that could not be played always counts.
			-- Any other track counts when it ended within QUICK_END_SECONDS and before half its length, so a short song that plays through does not.
			-- An unmeasured file has its decoder's length instead, and without either, ending within QUICK_END_SECONDS is enough.
			-- So a file that ends at once cannot reopen every frame.
			-- The time elapsed is real time, so the length is too: a song at twice its speed plays in half its length.
			local elapsed = AudioClient.elapsed()
			local length = duration or AudioClient.duration()
			local real_length = length and length / speed
			local quick = failed or (elapsed < QUICK_END_SECONDS and (not real_length or elapsed < real_length / 2))
			if quick then
				quick_ends[folder] = (quick_ends[folder] or 0) + 1

				if quick_ends[folder] >= MAX_QUICK_ENDS then
					gave_up[folder] = true

					-- An override folder, one inside a situation's folder, gives way to the next folder, which play_context picks below.
					-- Menu's own folder gives way to the situation underneath, which play_context hands over to below.
					if folder:find("/", 1, true) or Contexts.is_on_top(context_name) then
						log(string.format("[playback] %s: %d tracks in a row from the %s folder ended within %ds, trying the next folder until the folders are rescanned",
							context_name, MAX_QUICK_ENDS, folder, QUICK_END_SECONDS))
					else
						log(string.format("[playback] %s: %d tracks in a row ended within %ds, playing the game's music until the game restarts or the folders are rescanned",
							context_name, MAX_QUICK_ENDS, QUICK_END_SECONDS))
						hand_back("Vanilla, its songs would not play")
						return
					end
				end
			else
				quick_ends[folder] = 0
			end

			-- Repeat Song turned on too late for the stream to loop still repeats this song, from a new start.
			-- A song that ended at once is left to the checks above, so a broken file cannot repeat forever.
			if not quick and is_on_for("repeat", context_name) then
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
		describe_effects(opts.effects, opts.speed)))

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

	local candidates = folders_for(context_name)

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
		if gave_up[folder] then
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

		emptied[folder] = true
		log(string.format("[playback] %s: the %s folder has no songs left, trying the next folder", context_name, folder))
	end
	current_folder = folder

	-- Menu with no songs left to play leaves the situation underneath playing, as if no menu were open.
	if Contexts.is_on_top(context_name) and (gave_up[folder] or not file_path) then
		log(string.format("[playback] %s: no songs left to play, so the situation underneath plays", context_name))
		-- Its own song stops now, since the situation underneath takes over only once the change settles, and a removed song must not play on.
		if playing_track and playing_track.context_name == context_name then
			AudioClient.stop()
		end
		Context.refresh(mod)
		return
	end

	-- Only the context's own folder gets here, since an override folder that gave up is left out.
	if gave_up[folder] then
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
		local fade_seconds = situation_fade_seconds(context_name) or mod:get("fade_seconds")
		local seconds_left = song_seconds_left / speed_for(context_name)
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

	return source_of(next_context) == "custom" and Library.has_songs(folder_for(next_context))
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
			local is_looping = loops(playing_track.is_only_file, playing_track.context_name)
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

	local folder = folder_for(context_name)
	return AudioClient.available() and not gave_up[folder] and Library.has_files(folder) and not Library.has_vanilla_marker(folder)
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
		and playing_track.folder == folder_for(current_context)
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

Context.on_change(function(new_context, old_context, boss_breed)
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
end)

-- ###########################################################################
-- Playback Controls
-- ###########################################################################
-- The keys in the Playback Controls group, which DMF calls once per press.
-- Manual control only steers the situation playing now, so it does none of a context change's work.
-- The next context change still starts its own pick.
-- While a change is still settling, a key acts on what plays now.

-- Shows a key's message, unless For Key Presses is off.
local function notify_control(text_id, ...)
	if not mod:get("key_press_messages") then
		return
	end

	Messages.show(text_id, ...)
end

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
mod.next_song = function()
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
mod.restart_song = function()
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
mod.previous_song = function()
	if not has_song_to_control() then
		end_pause_or_say_no_song("previous song")
		return
	end

	local file_path, duration, is_only_file = nil, nil, nil
	if song_position() / speed_for(current_context) < PREVIOUS_SONG_SECONDS then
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
mod.pause_song = function()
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
mod.remove_song = function()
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

-- Turns the Debug Overlay setting itself on or off, so the checkbox follows and the choice stays after a restart.
-- The overlay showing or hiding is the only feedback, so no message shows.
mod.toggle_debug_overlay = function()
	local is_on = not mod:get("debug_overlay")
	mod:set("debug_overlay", is_on, true)
	log(string.format("[control] debug overlay %s", is_on and "on" or "off"))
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

-- Turns `kind`, "shuffle" or "repeat", on or off where it is decided for the situation playing now, and says so.
-- A situation with its own choice gets the other one, and otherwise Playback's setting flips, so the key always changes what you hear.
-- `messages` names the message for each outcome: on, off, and on_for and off_for, which name the situation.
local function toggle_deciding(kind, messages)
	local setting_id = deciding_setting(kind, current_context)
	local is_on = not is_on_for(kind, current_context)
	local own = setting_id ~= GROUP_SETTINGS[kind]
	-- Logged first, since the setting change logs what it does to the song playing now.
	log(string.format("[control] %s %s%s", kind, is_on and "on" or "off", own and (" for " .. current_context) or ""))
	if own then
		mod:set(setting_id, is_on and "on" or "off", true)
		notify_control(is_on and messages.on_for or messages.off_for, mod:localize("source_" .. current_context))
	else
		mod:set(setting_id, is_on, true)
		notify_control(is_on and messages.on or messages.off)
	end
end

-- The Toggle Shuffle key. It changes a setting itself, so the mod options show the new choice and it lasts.
-- It works whatever plays, since it only decides what the next pick does.
mod.toggle_shuffle = function()
	toggle_deciding("shuffle", {
		on = "control_shuffle_on",
		off = "control_shuffle_off",
		on_for = "control_shuffle_on_for",
		off_for = "control_shuffle_off_for",
	})
end

-- The Toggle Repeat Song key. Like Toggle Shuffle, it changes a setting itself, and works whatever plays.
mod.toggle_repeat_song = function()
	toggle_deciding("repeat", {
		on = "control_repeat_song_on",
		off = "control_repeat_song_off",
		on_for = "control_repeat_song_on_for",
		off_for = "control_repeat_song_off_for",
	})
end

-- How far one press of Lower Volume or Raise Volume moves Custom Music Volume, in percent.
local VOLUME_STEP_PERCENT = 5

-- Moves Custom Music Volume by `percent`, within its range of 0 to 100.
-- Like Toggle Shuffle, it changes the setting itself, so the mod options show the new value and it lasts.
-- It works whatever plays, since the volume applies to every song.
local function step_volume(percent)
	local volume = math.max(0, math.min(100, mod:get("custom_music_volume") + percent))
	log(string.format("[control] volume %d%%", volume))
	mod:set("custom_music_volume", volume, true)
	notify_control("control_volume", volume)
end

-- The Lower Volume key.
mod.lower_volume = function()
	step_volume(-VOLUME_STEP_PERCENT)
end

-- The Raise Volume key.
mod.raise_volume = function()
	step_volume(VOLUME_STEP_PERCENT)
end

-- The Restore All Removed Songs button. Listing the folders again brings the songs back into every rotation.
mod.restore_removed_songs = function()
	local count = RemovedSongs.clear()
	log(string.format("[control] restored %d removed song(s)", count))

	if count == 0 then
		notify_control("control_nothing_removed")
		return
	end

	Library.request_listing()
	if count == 1 then
		notify_control("control_restored_song")
	else
		notify_control("control_restored_songs", count)
	end
end

-- Each situation's Restore Removed Songs button, which puts back only the songs removed from that situation's folders.
-- DMF calls a button's function by its name, so every situation gets a function of its own.
for _, context in ipairs(Contexts.list) do
	if not context.own_settings then
		local context_name = context.id
		mod["restore_removed_" .. context_name] = function()
			local count = RemovedSongs.clear_situation(context_name)
			local situation = mod:localize("source_" .. context_name)
			log(string.format("[control] restored %d removed song(s) in %s", count, context_name))

			if count == 0 then
				notify_control("control_nothing_removed_in", situation)
				return
			end

			Library.request_listing()
			if count == 1 then
				notify_control("control_restored_song_in", situation)
			else
				notify_control("control_restored_songs_in", count, situation)
			end
		end
	end
end

-- The name a message gives effect profile `profile`, such as Global or Profile 2.
local function profile_label(profile)
	if profile == GLOBAL_PROFILE then
		return mod:localize("profile_global")
	end
	return mod:localize("profile_" .. profile)
end

-- Each effect profile's Reset button, which puts every setting of that profile back to the profile's own default.
-- Each setting changes as if the player had changed it, so the song playing now and the mod options follow at once.
-- DMF calls a button's function by its name, so every profile gets a function of its own.
for profile = GLOBAL_PROFILE, PROFILE_COUNT do
	mod["reset_profile_" .. profile] = function()
		for _, setting in ipairs(EffectProfiles.SETTINGS) do
			mod:set(EffectProfiles.setting_id(setting.name, profile), EffectProfiles.default(setting.name, profile), true)
		end
		log(string.format("[control] reset effect profile %d", profile))
		notify_control("control_profile_reset", profile_label(profile))
	end
end

-- ###########################################################################
-- Wiring
-- ###########################################################################

-- The names the situation's override folders are looked for by, best first, for the debug overlay, or nil with none.
-- Each says whether a folder playing now has it, another folder with songs has it, or no folder does, so a player sees what else to make.
-- A situation set to Vanilla or Silence plays no folder, so it looks for no override either.
local function override_names()
	if not current_folder then
		return nil
	end

	local main_folder = current_folder:match("^[^/]+")
	local playing = {}
	for name in (current_folder:match("^[^/]+/(.+)$") or ""):gmatch("[^+]+") do
		playing[name] = true
	end
	local with_folder = {}
	for _, folder_name in ipairs(Library.override_folder_names(main_folder)) do
		if Library.has_files(main_folder .. "/" .. folder_name) then
			for name in folder_name:gmatch("[^+]+") do
				with_folder[name] = true
			end
		end
	end

	local names = {}
	local seen = {}
	for _, key in ipairs(Context.override_keys(mod, current_context)) do
		local name = key:lower()
		if not seen[name] then
			seen[name] = true
			local state = "none"
			if playing[name] then
				state = "playing"
			elseif with_folder[name] then
				state = "folder"
			end
			names[#names + 1] = { name = name, state = state }
		end
	end
	return #names > 0 and names or nil
end

-- The hordes, patrols, and hound packs after the team at the last read of the enemies, as Hordes.near gives them.
-- It is nil while there is nothing to read, as on a loading screen.
local hordes_near = nil

-- The state the debug overlay shows. Kept to plain values, so building it never changes what plays.
local function overlay_snapshot()
	local hold, hold_seconds, hold_length = Context.hold()
	local volume, lowered_level, song_level, song_measured = AudioClient.levels()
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

	local measuring_done, measuring_total = Loudness.progress()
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
		hold = hold,
		hold_seconds = hold_seconds,
		hold_length = hold_length,
		pending = has_pending_change and (pending_context or "none") or nil,
		pending_length = has_pending_change and debounce_seconds() or nil,
		after_song = context_after_song,
		folder = current_folder,
		overrides = override_names(),
		underneath = underneath and mod:localize("source_" .. underneath) or nil,
		underneath_source = underneath and source_of(underneath) or nil,
		enemies_near = Context.enemies_near(),
		combat_meters = mod:get("combat_distance_meters"),
		hordes_near = hordes_near,
		horn = Hordes.horn(),
		pending_seconds = pending_seconds,
		song = song and song_name(song),
		position = song_position(),
		duration = duration,
		duration_is_real = duration_is_real,
		volume = volume,
		lowered_level = lowered_level,
		lowered_reason = lowered_level < 1 and lowered_reason or nil,
		lowered_volume = mod:get("lowered_volume") / 100,
		song_level = song_level,
		song_measured = song_measured,
		evening_out = mod:get("normalize_loudness") == true,
		measuring_done = measuring_done,
		measuring_total = measuring_total,
		fade_in = fading_in,
		fade_out = fading_out and {
			song = song_name(fading_out.file_path),
			level = fading_out.level,
			seconds_left = fading_out.seconds_left,
			more = fading_out.more,
		} or nil,
	}
end

-- The overlay's element uses the game's UI classes, so it is only loaded once the overlay is first shown.
local OverlayElement = nil

local function create_overlay_element(constant_elements, draw_layer)
	OverlayElement = OverlayElement or mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/debug_overlay_element")(DebugOverlay, Fonts)
	return OverlayElement:new(constant_elements, draw_layer)
end

-- The settings that change how the debug overlay looks.
local OVERLAY_SETTINGS = {
	debug_overlay = true,
	debug_overlay_situation = true,
	debug_overlay_song = true,
	debug_overlay_mission = true,
	debug_overlay_scale = true,
	debug_overlay_opacity = true,
}

local function apply_overlay_settings()
	DebugOverlay.set_sections({
		situation = mod:get("debug_overlay_situation"),
		song = mod:get("debug_overlay_song"),
		mission = mod:get("debug_overlay_mission"),
	})
	-- DMF runs none of the mod's keys and hides its settings while the mod is off, so an overlay that stayed could not be hidden.
	local is_shown = enabled and mod:get("debug_overlay") == true
	DebugOverlay.set_enabled(is_shown, mod:get("debug_overlay_scale") / 100, mod:get("debug_overlay_opacity") / 100)
end

-- The on-screen message's element uses the game's UI classes too, so it is only loaded once the message is first shown.
local OnScreenMessageElement = nil

local function create_on_screen_message_element(constant_elements, draw_layer)
	OnScreenMessageElement = OnScreenMessageElement or mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/on_screen_message_element")(OnScreenMessage, Fonts)
	return OnScreenMessageElement:new(constant_elements, draw_layer)
end

local ON_SCREEN_MESSAGE_SETTINGS = {
	key_press_messages = true,
	song_change_messages = true,
	notice_messages = true,
	error_messages = true,
	message_look = true,
	message_scale = true,
	message_color = true,
	notice_color = true,
	error_color = true,
	message_corner = true,
	message_backdrop_opacity = true,
	message_offset_x = true,
	message_offset_y = true,
	message_seconds = true,
	message_fade_out_seconds = true,
}

-- The look the player set, used while Look is Custom.
local function custom_message_look()
	return {
		scale = mod:get("message_scale") / 100,
		color = mod:get("message_color"),
		notice_color = mod:get("notice_color"),
		error_color = mod:get("error_color"),
		corner = mod:get("message_corner"),
		offset_x = mod:get("message_offset_x"),
		offset_y = mod:get("message_offset_y"),
		backdrop_opacity = mod:get("message_backdrop_opacity") / 100,
	}
end

-- The element stays on screen while any of the four kinds of message is on.
-- Key presses and song changes check their own settings before they show, and on_screen_message.lua checks notices and errors.
local function apply_on_screen_message_settings()
	local any_on = mod:get("key_press_messages") == true or mod:get("song_change_messages") == true
		or mod:get("notice_messages") == true or mod:get("error_messages") == true
	OnScreenMessage.set_shown_kinds({ notice = mod:get("notice_messages"), error = mod:get("error_messages") })
	-- A look with no values draws every default.
	local look = {}
	if mod:get("message_look") == "custom" then
		look = custom_message_look()
	end
	OnScreenMessage.set_enabled(any_on, look)
	OnScreenMessage.set_timing(mod:get("message_seconds"), mod:get("message_fade_out_seconds"))
end

-- The mod's own messages cannot say that they cannot show, so DMF tells the player, once per launch for the messages and the overlay.
-- Each of them logs the reason itself.
local is_told_of_elements = false
local function tell_elements_unavailable()
	if not is_told_of_elements then
		is_told_of_elements = true
		mod:error("%s", mod:localize("error_elements_unavailable"))
	end
end

Messages.init({
	localize = function(text_id, ...) return mod:localize(text_id, ...) end,
	on_screen_message = OnScreenMessage,
})

-- Raw state transitions, the silencing, and sound events go to the detailed log.
Suppression.init(log_detail)
VanillaVolume.init(log_detail)
EventProbe.init(log_detail)
MissionProbe.init(log)
Bosses.init(log)
Dialogue.init(log, { detail = log_detail })
VoiceChat.init(log, { detail = log_detail })
Spectating.init(log, { detail = log_detail })
Enemies.init(log)
Hits.init(log)
Hordes.init(log)
Fonts.init(log)
BossProbe.init(log_detail)
Context.on_mission_change(MissionProbe.on_mission_change)
ResumePoints.init(mod, Library.same_song)
Playlist.init({ usable_entries = Library.usable_entries, find_file = Library.find_file })
follow_shuffle(nil)
Context.on_state_change(Suppression.on_state_change)
Context.on_state_change(ResumePoints.on_state_change)
Context.on_state_change(function(group_name, new_state)
	if group_name == "music_objective" and new_state == "None" then
		Hordes.on_event_end()
	end
end)

-- The same fault can repeat with each of the game's changes, so the player is told once per launch.
-- Each one is still logged with its error.
local has_shown_game_change_failure = false
Context.on_failure(function()
	if not has_shown_game_change_failure then
		has_shown_game_change_failure = true
		Messages.show_error("error_game_change")
	end
end)
Context.on_boss_event_failure(function(err)
	GameCheck.report_failure("the game's boss events could not be registered: " .. tostring(err))
end)
Context.init(mod, GameCheck.hook, log_detail, log)
Context.set_borrowing(borrows_folders)
Context.set_has_songs(has_songs)

-- Menu silences the game's music of the situation underneath, so a change there while Menu plays silences the new one's.
Context.on_under_menu_change(function()
	if current_context == "menu" and Suppression.engaged() then
		silence_game_music(current_context)
	end
end)

-- Horde's and Event's song crossfades between Effects at High and Effects at Low as the game reports their intensity higher or lower.
-- An intensity clears only once its situation is over, when the next situation's song brings its own effects.
-- A change while another situation is settling waits for that to settle, and commit_pending_context() follows it if the situation is back.
-- A switch of override folder follows through the regular check for those.
Context.on_intensity_change(function(name, value)
	if value and current_context == name and not has_pending_change then
		follow_intensity_effects()
	end
end)

-- A level can end without a loading screen, as a story mission does when its debrief cutscene leads into the hub.
-- The game stops every mission sound there and destroys the level's Wwise world, so the cutscene music is forgotten too.
GameCheck.hook_safe("WwiseGameSyncManager", "on_gameplay_shutdown", function()
	Suppression.forget_cutscene_music()
	GameCheck.on_level_end()
end)

-- The game starts a group's sound here, on a player's machine as the server asks, so Hordes learns each group's kind.
GameCheck.hook_safe("GroupSystem", "start_group_sfx", function(_, group_id, start_event_name)
	Hordes.on_group_sound(group_id, start_event_name)
end)

-- The game removes a group here once its last enemy is gone, on a player's machine as on the server.
GameCheck.hook_safe("GroupSystem", "_remove_group", function(_, group_id)
	Hordes.on_group_gone(group_id)
end)

-- The game reports each attack's result here, on the server as it happens, and on a player's machine as the server sends it.
GameCheck.hook_safe("AttackReportManager", "add_attack_result", function(_, damage_profile, attacked_unit, attacking_unit, _, _, _, _, attack_result, attack_type)
	if mod:get("combat_hits") == "off" then
		return
	end
	local hit = Hits.read(damage_profile and damage_profile.name, attacked_unit, attacking_unit, attack_result, attack_type)
	if hit then
		Context.on_hit(mod, hit)
	end
end)

-- The server plays a sound here for each player who dodges an enemy's attack, on its own machine and on every player's.
-- It is the only sign of a dodge that reaches every player, since the dodged attack is never reported.
GameCheck.hook_safe("PlayerUnitFxExtension", "trigger_exclusive_wwise_event", function(self, event_name)
	if not mod:get("combat_dodges") then
		return
	end
	local dodge = Hits.read_dodge(self._unit, event_name)
	if dodge then
		Context.on_dodge(mod, dodge)
	end
end)

-- The server counts each player's suppression in add_suppression.
-- It sends the new count to every player's machine through rpc_player_suppressed.
local function on_suppression_count(func, self, ...)
	local count_before = self._num_suppression_hits
	func(self, ...)
	if not mod:get("combat_suppression") then
		return
	end
	local suppression = Hits.read_suppression(self._unit, count_before, self._num_suppression_hits)
	if suppression then
		Context.on_suppression(mod, suppression)
	end
end
GameCheck.hook("PlayerSuppressionExtension", "add_suppression", on_suppression_count)
GameCheck.hook("PlayerSuppressionExtension", "rpc_player_suppressed", on_suppression_count)

-- Each level has its own group system, which numbers its groups from the start again.
GameCheck.hook_safe("GroupSystem", "destroy", function()
	Hordes.forget()
end)

-- Level flow hands an event's IDs on to later nodes, which pass them to the engine unchecked, so a nil ID can raise an error.
-- So a game music event that Suppression silences still starts, and is stopped at once, which leaves the game valid IDs.
local function stop_if_suppressed(wwise_world, event_name, playing_id, ...)
	if playing_id then
		if Suppression.should_stop_event(event_name) then
			GameEngine.stop_event(wwise_world, playing_id)
		else
			Suppression.watch_event(wwise_world, event_name, playing_id)
		end
	end

	return playing_id, ...
end

-- True when two values of a setting are the same, a color's channel by channel.
local function is_same_value(first, second)
	if type(first) ~= "table" or type(second) ~= "table" then
		return first == second
	end
	if #first ~= #second then
		return false
	end
	for index = 1, #first do
		if first[index] ~= second[index] then
			return false
		end
	end
	return true
end

-- True once a change that settings.txt could not take has shown its message, until the file is written again.
-- Every step of a slider is a change, so without it the message would repeat for each.
local has_shown_unsaved_change = false

-- The setting that holds the fingerprint of a settings.txt that could not be written, or nil while the file is up to date.
-- It is no option in the menu, and DMF saves it together with the mod options, so it lasts for as long as they do.
local OUTDATED_FILE_SETTING = "outdated_settings_file"

-- The fingerprint of settings.txt as the mod last applied or wrote it, or nil before that.
local settings_fingerprint = nil

-- Writes the mod options to settings.txt, and returns whether that worked.
-- When it fails, the file as the mod last knew it is marked as outdated, so it does not undo the changes it lacks.
-- A file a player has edited since is another version, so it still applies.
local function write_settings_file()
	local fingerprint = SettingsFile.write(function(setting_id)
		return mod:get(setting_id)
	end)
	if fingerprint then
		settings_fingerprint = fingerprint
		has_shown_unsaved_change = false
		if mod:get(OUTDATED_FILE_SETTING) then
			mod:set(OUTDATED_FILE_SETTING, nil)
			log("[settings] wrote settings.txt again, with the changes it lacked")
		end
		return true
	end

	if settings_fingerprint then
		mod:set(OUTDATED_FILE_SETTING, settings_fingerprint)
	end
	return false
end

-- Writes a changed setting to settings.txt, and tells the player when the file cannot be written and so lacks the change.
-- With no file, or with the same value in it, as when Rescan Audio Folders applies a player's edit, the message would be wrong.
local function save_changed_setting(setting_id)
	if write_settings_file() or has_shown_unsaved_change then
		return
	end

	local kept_values = SettingsFile.read()
	local kept_value = kept_values and kept_values[setting_id]
	if kept_value ~= nil and not is_same_value(kept_value, mod:get(setting_id)) then
		has_shown_unsaved_change = true
		Messages.show_error("error_settings_unsaved")
	end
end

-- Applies settings.txt to the mod options, and writes it again, so it holds every setting it should, such as one an update added.
-- Without the file, such as at the first launch after an update, it is written from the mod options, so the setup keeps its settings.
-- A file marked as outdated lacks changes made in game, so the mod options stay, and it is only written again.
-- `options.notify_mod` calls on_setting_changed for each changed setting, so a running mod follows it.
-- At launch nothing has read the settings yet, so they are set without it.
local function apply_settings_file(options)
	local values, fingerprint = SettingsFile.read()
	if values == nil then
		if write_settings_file() then
			log("[settings] wrote settings.txt from the mod options")
		end
		return
	end

	settings_fingerprint = fingerprint
	if mod:get(OUTDATED_FILE_SETTING) == fingerprint then
		log("[settings] settings.txt lacks changes from when it could not be written, so the mod options keep them")
		write_settings_file()
		return
	end

	local changed_count = 0
	for setting_id, setting_value in pairs(values) do
		if not is_same_value(mod:get(setting_id), setting_value) then
			-- With `notify_mod`, on_setting_changed writes the file before the rest are set, and the write below completes it.
			mod:set(setting_id, setting_value, options.notify_mod)
			changed_count = changed_count + 1
		end
	end
	if changed_count > 0 then
		log(string.format("[settings] settings.txt changed %d setting(s)", changed_count))
	end
	write_settings_file()
end

mod.on_all_mods_loaded = function()
	SongFile.init(NativeFfi)
	MediaDecoder.init(NativeFfi, SongFile, log)
	AudioFolders.init(NativeFfi, MediaDecoder)
	-- Vortex leaves out the archive's empty folders, so after an install the audio folder is missing, and the files below need it.
	if AudioFolders.available() then
		AudioFolders.create(Library.folder())
	end
	-- loudness.txt and removed.txt belong to the songs, so they live in the audio folder, and older ones move there first.
	OldFiles.move({ "loudness.txt", "removed.txt" }, DiagnosticLog.folder(), Library.folder(), log)
	-- DMF hands a mod no copy of its options, so SettingsFile gets them by loading them again.
	-- Their renames of old settings have run already, so this time they change nothing.
	local widgets = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/MusicReplacer_data").options.widgets
	SettingsFile.init(log, Library.folder(), widgets)
	apply_settings_file({ notify_mod = false })
	RemovedSongs.init(log, Library.folder())
	FolderNames.init(log, Library.folder(), { known = Context.folder_names(), meat_grinder_name = mod:localize("source_meat_grinder") })
	FolderNames.write()
	Library.init(log, AudioFolders, { detail = log_detail, is_removed = RemovedSongs.contains })
	XAudio.init(NativeFfi)
	Player.init(NativeFfi, MediaDecoder, XAudio)
	Loudness.init({
		log = log,
		detail = log_detail,
		media_decoder = MediaDecoder,
		native_ffi = NativeFfi,
		loudness_meter = LoudnessMeter,
		disk_path = Library.disk_path,
		compare_files = AudioFolders.compare,
		folder = Library.folder(),
		is_removed = RemovedSongs.contains,
	})
	Loudness.set_enabled(mod:get("normalize_loudness"))
	Library.on_listed(Loudness.set_files)
	Library.on_listed(forget_changed_songs)
	-- Whether a context borrows its fallback's folders, and so its choice, depends on the files, so a new listing resolves again.
	Library.on_listed(function()
		Context.refresh(mod)
	end)
	Library.on_checked(Messages.show_listing_checked)
	Loudness.on_measured(Messages.show_songs_measured)
	AudioClient.init(log, { player = Player, disk_path = Library.disk_path, level_of = Loudness.level, is_measured = Loudness.is_measured,
		resumable_songs = resumable_songs })
	AudioClient.set_volume(custom_volume())
	AudioClient.set_fade_seconds(mod:get("fade_seconds"))
	for profile = GLOBAL_PROFILE, PROFILE_COUNT do
		apply_reverb(profile)
		apply_eq(profile)
		apply_echo(profile)
	end
	DebugOverlay.init(log, { snapshot = overlay_snapshot, meter = AudioClient.meter, create_element = create_overlay_element,
		on_unavailable = tell_elements_unavailable })
	apply_overlay_settings()
	OnScreenMessage.init(log, { create_element = create_on_screen_message_element, on_unavailable = tell_elements_unavailable })
	apply_on_screen_message_settings()

	-- The log is first opened at the top of this file, before the messages can show, so a failure to open it shows here.
	if DiagnosticLog.open_error() then
		Messages.show_error("error_log_unavailable")
	end

	-- A mod can hook a method only once, so this one hook serves Suppression, EventProbe, and Hordes.
	-- EventProbe sees every event first, even one Suppression stops.
	GameCheck.hook("WwiseWorld", "trigger_resource_event", function(func, wwise_world, event_name, ...)
		EventProbe.observe(event_name, select("#", ...))
		Hordes.on_sound(event_name)

		return stop_if_suppressed(wwise_world, event_name, func(wwise_world, event_name, ...))
	end)

	-- Every hook is in place here, so a function that is gone shows its message now.
	GameCheck.start(function() Messages.show_error("error_game_updated") end)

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

-- DMF also calls these once at startup with initial_call set, to report the saved state. Nothing plays yet then.
mod.on_disabled = function(initial_call)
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
	playing_track = nil
	paused = false
	hand_back()
	VanillaVolume.restore()
	-- DMF disables the hooks while the mod is off, so a level can end unseen, and its cutscene music and groups of enemies with it.
	Suppression.forget_cutscene_music()
	Suppression.forget_states()
	Hordes.forget()
	apply_overlay_settings()
	log("[mod] turned off, the game's music plays")
end

mod.on_enabled = function(initial_call)
	enabled = true

	if initial_call then
		return
	end

	-- The hooks missed every state change while the mod was off.
	Context.relearn()
	AudioClient.try_again()
	apply_overlay_settings()
	log("[mod] turned on, catching up with the game's music states")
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

mod.on_setting_changed = function(setting_id)
	-- settings.txt follows every change, from the mod options or a key such as Toggle Shuffle, so the audio folder keeps it.
	if SettingsFile.holds(setting_id) then
		save_changed_setting(setting_id)
	end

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
		if enabled and has_pending_change and Context.current() ~= previous_context then
			commit_pending_context()
			return
		end
	end

	local profile_base, profile = split_profile_setting(setting_id)
	if OVERLAY_SETTINGS[setting_id] then
		apply_overlay_settings()
	elseif ON_SCREEN_MESSAGE_SETTINGS[setting_id] then
		apply_on_screen_message_settings()
	elseif setting_id == "custom_music_volume" then
		AudioClient.set_volume(custom_volume())
	elseif setting_id == "fade_seconds" then
		AudioClient.set_fade_seconds(mod:get("fade_seconds"))
	elseif setting_id == "normalize_loudness" then
		Loudness.set_enabled(mod:get("normalize_loudness"))
		AudioClient.refresh_levels()
		log(string.format("[loudness] evening out turned %s", mod:get("normalize_loudness") and "on" or "off"))
	elseif setting_id == "shuffle" or setting_id == "shuffle_" .. tostring(current_context) then
		follow_shuffle(current_context)
	elseif setting_id == "repeat_song" or setting_id == "repeat_" .. tostring(current_context) then
		apply_repeat_song()
	elseif setting_id == "effects_" .. tostring(current_context)
		or (current_context ~= nil and INTENSITY_EFFECTS_SETTINGS[setting_id] == current_context)
		or (profile_base and PROFILE_ROUTING_SETTINGS[profile_base]) then
		-- The song playing now follows at once, so the player hears what the choice does.
		follow_effects()
	elseif profile_base and REVERB_SETTINGS[profile_base] then
		apply_reverb(profile)
	elseif profile_base and EQ_SETTINGS[profile_base] then
		apply_eq(profile)
	elseif profile_base and ECHO_SETTINGS[profile_base] then
		apply_echo(profile)
	elseif setting_id == "let_songs_finish" and not mod:get("let_songs_finish") and context_after_song then
		-- Nothing waits for a song with the setting off, so the situation that waited takes over at once.
		log(string.format("[playback] %s: let songs finish turned off, so %s takes over now", current_context, context_after_song))
		hand_over_to_waiting_situation()
	elseif enabled and current_context and setting_id == "volume_" .. current_context then
		AudioClient.set_share(situation_share(current_context))
	elseif enabled and current_context and (setting_id == "own_fade_" .. current_context or setting_id == "fade_seconds_" .. current_context) then
		AudioClient.set_end_fade_seconds(situation_fade_seconds(current_context))
	elseif setting_id == "resume_songs" and not mod:get("resume_songs") then
		ResumePoints.forget_all()
	elseif enabled and current_context and (setting_id == "source_" .. current_context
		or (borrows_folders(current_context) and setting_id == "source_" .. Contexts.fallback(current_context))) then
		-- The context playing now follows its new setting at once, or its fallback's, which it follows while it borrows its folders.
		-- A custom song that is already playing keeps playing.
		local source = source_of(current_context)
		if source == "game" or source == "silence" or not AudioClient.is_playing() then
			replay_current_context()
		end
	end
end

-- The Rescan Audio Folders button in the mod settings calls this.
mod.rescan_audio = function()
	-- It applies settings.txt first, so a player's edits take effect without a restart, and the rescan plays by them.
	apply_settings_file({ notify_mod = true })
	-- Pressing it is also the player's way to ask for another try after playback gave up.
	AudioClient.try_again()
	-- It also picks up lines a player deleted from removed.txt by hand.
	RemovedSongs.load()
	Loudness.forget_failures()
	Library.request_rescan()
end

-- An update gap at least this long is logged, which shows how long the game's thread stalls, as during loading screens.
local STALL_LOG_SECONDS = 1

mod.update = function(dt)
	if dt >= STALL_LOG_SECONDS then
		log(string.format("[timing] the game's thread stalled for %.1fs", dt))
	end

	Context.update(mod, dt)
	expire_removal(dt)
	Context.on_spectating(mod, Spectating.update(dt))

	local bosses, elapsed = Bosses.update(dt)
	if bosses then
		-- The boss probe only feeds the detailed log.
		-- It goes first, so the log says that a boss appeared before it says that the boss is near.
		if mod:get("diagnostic_mode") then
			BossProbe.observe(bosses, elapsed)
		end
		Context.on_bosses(mod, bosses)
	end

	Hordes.update(dt)
	local enemies = Enemies.update(dt)
	if enemies ~= nil then
		-- Each enemy's group kind lets Context tell a horde's enemies from the others.
		for _, enemy in ipairs(enemies or {}) do
			enemy.kind = Hordes.kind_of(enemy.group)
		end
		Context.on_enemies(mod, enemies)
		Context.on_held(mod, enemies and mod:get("combat_disables") and Hits.read_held() or {})
		hordes_near = enemies and Hordes.near(enemies) or nil
	end

	if Library.update(dt) then
		-- A replaced file deserves another try, so contexts that gave up retry after a rescan.
		quick_ends = {}
		gave_up = {}
		emptied = {}

		-- A context that played the game's music for lack of files starts its new track now, not at its next change.
		-- A custom track that is playing or paused keeps playing or paused, and the next pick uses the new list.
		-- A marker's pick lasts until the situation changes, so it stays too.
		if enabled and not AudioClient.is_playing() and not paused and not marker_pick() then
			replay_current_context()
		end
	end

	if enabled then
		Loudness.update(playing_track and playing_track.file_path, current_folder, current_context)
	end

	AudioClient.set_lowered_target(lowered_target_now(dt))
	AudioClient.update(dt)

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
			local folder = folder_for(current_context)
			if folder ~= current_folder then
				log(string.format("[playback] %s: switching from the %s folder to the %s folder", current_context, current_folder, folder))
				remember_playing_track(current_context)
				play_context(current_context, true)
			end
		end
	end

	DebugOverlay.update()
	OnScreenMessage.update()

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

-- The game's state for a loading screen.
local LOADING_STATE = "StateLoading"

-- DMF calls this for every state of the game, with the mod turned off too.
mod.on_game_state_changed = function(status, state_name)
	-- DMF disables the hooks while the mod is off, so ResumePoints misses the loading screens then, and the songs would stay open for good.
	if status == "enter" and state_name == LOADING_STATE then
		ResumePoints.forget_all()
	end
	if status == "enter" and state_name == GameCheck.LEVEL_STATE then
		GameCheck.check_level()
	end
end

-- Each shutdown step runs on its own, so one that fails cannot leave the others undone.
-- Otherwise songs could play on through a reload, the overlay stay on screen, or the game's music stay silenced.
local function shut_down(name, step, ...)
	local ok, err = pcall(step, ...)
	if not ok then
		log(string.format("[mod] shutting down %s failed: %s", name, tostring(err)))
	end
end

mod.on_unload = function(exit_game)
	shut_down("the context", Context.shutdown, mod)
	shut_down("the library", Library.shutdown)
	shut_down("the loudness measuring", Loudness.shutdown)
	shut_down("the overlay", DebugOverlay.shutdown)
	shut_down("the on-screen message", OnScreenMessage.shutdown)
	shut_down("the fonts", Fonts.shutdown)
	shut_down("the audio", AudioClient.shutdown)
	shut_down("the decoder", MediaDecoder.shutdown)

	-- A reload hands the music back to the game, or a silenced zone or game state stays silent until the game changes it.
	-- The reloaded mod reads the game's states again on its first tick.
	if not exit_game then
		shut_down("the silencing", Suppression.release)
		shut_down("the game's music volume", VanillaVolume.restore)
	end

	DiagnosticLog.close()
end
