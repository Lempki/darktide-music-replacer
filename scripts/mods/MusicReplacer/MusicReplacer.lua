local mod = get_mod("MusicReplacer")

-- mod:io_dofile paths are relative to "mods/" and include this mod's own folder name.
local Context = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/context")
local Suppression = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/suppression")
local GameEngine = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/game_engine")
local VanillaVolume = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/vanilla_volume")
local Library = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/library")
local Playlist = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/playlist")
local SituationFolders = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/situation_folders")
local FolderNames = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/folder_names")
local FolderMaker = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/folder_maker")
local RemovedSongs = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/removed_songs")
local SettingsFile = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/settings_file")
local SettingsSync = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/settings_sync")
local ResumePoints = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/resume_points")
local SituationSettings = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/situation_settings")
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
local SituationEffects = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/situation_effects")
local SituationPlayback = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/situation_playback")
local Lowering = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/lowering")
local LoudnessMeter = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/loudness_meter")
local Loudness = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/loudness")
local DiagnosticLog = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/diagnostics/diagnostic_log")
local DebugOverlay = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/debug_overlay")
local OnScreenMessage = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/on_screen_message")
local Messages = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/messages")
local InterfaceSettings = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/interface_settings")
local SettingControls = mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/setting_controls")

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

-- The volume settings are percentages of the music's normal level.
-- DMF writes every setting's default from MusicReplacer_data.lua before this script runs, so a setting never reads as nil.
local function custom_volume()
	return mod:get("custom_music_volume") / 100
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

-- Shows a key's message, unless For Key Presses is off.
local function notify_control(text_id, ...)
	if not mod:get("key_press_messages") then
		return
	end

	Messages.show(text_id, ...)
end

-- The hordes, patrols, and hound packs after the team at the last read of the enemies, as Hordes.near gives them.
-- It is nil while there is nothing to read, as on a loading screen.
local hordes_near = nil

-- The state the debug overlay shows: what plays, and what the other modules add to it.
local function overlay_snapshot()
	local hold, hold_seconds, hold_length = Context.hold()
	local volume, lowered_level = AudioClient.levels()
	local measuring_done, measuring_total = Loudness.progress()

	local state = SituationPlayback.snapshot()
	state.hold = hold
	state.hold_seconds = hold_seconds
	state.hold_length = hold_length
	state.enemies_near = Context.enemies_near()
	state.combat_meters = mod:get("combat_distance_meters")
	state.hordes_near = hordes_near
	state.horn = Hordes.horn()
	state.volume = volume
	state.lowered_level = lowered_level
	state.lowered_reason = lowered_level < 1 and Lowering.reason() or nil
	state.lowered_volume = mod:get("lowered_volume") / 100
	state.evening_out = mod:get("normalize_loudness") == true
	state.measuring_done = measuring_done
	state.measuring_total = measuring_total
	return state
end

Messages.init({
	localize = function(text_id, ...) return mod:localize(text_id, ...) end,
	on_screen_message = OnScreenMessage,
})
SituationSettings.init(mod)
SituationFolders.init(mod, { library = Library, context = Context })
SituationEffects.init(mod, { audio_client = AudioClient, context = Context })
InterfaceSettings.init(mod, { log = log, debug_overlay = DebugOverlay, on_screen_message = OnScreenMessage, fonts = Fonts })
SettingControls.init(mod, {
	log = log,
	notify_control = notify_control,
	current_context = SituationPlayback.current_context,
	situation_settings = SituationSettings,
	removed_songs = RemovedSongs,
	library = Library,
})

-- Raw state transitions, the silencing, and sound events go to the detailed log.
Suppression.init(log_detail)
VanillaVolume.init(log_detail)
EventProbe.init(log_detail)
MissionProbe.init(log)
Bosses.init(log)
Dialogue.init(log, { detail = log_detail })
VoiceChat.init(log, { detail = log_detail })
Lowering.init(mod, { context = Context, dialogue = Dialogue, voice_chat = VoiceChat })
Spectating.init(log, { detail = log_detail })
Enemies.init(log)
Hits.init(log)
Hordes.init(log)
Fonts.init(log)
BossProbe.init(log_detail)
Context.on_mission_change(MissionProbe.on_mission_change)
ResumePoints.init(mod, Library.same_song)
Playlist.init({ usable_entries = Library.usable_entries, find_file = Library.find_file })
SituationPlayback.init(mod, {
	log = log,
	notify_control = notify_control,
	context = Context,
	library = Library,
	suppression = Suppression,
	vanilla_volume = VanillaVolume,
	audio_client = AudioClient,
	playlist = Playlist,
	resume_points = ResumePoints,
	situation_settings = SituationSettings,
	situation_folders = SituationFolders,
	situation_effects = SituationEffects,
	loudness = Loudness,
	lowering = Lowering,
	messages = Messages,
	on_screen_message = OnScreenMessage,
	removed_songs = RemovedSongs,
})
FolderMaker.init(mod, {
	log = log,
	notify_control = notify_control,
	context = Context,
	library = Library,
	situation_folders = SituationFolders,
	situation_playback = SituationPlayback,
	on_screen_message = OnScreenMessage,
})

-- DMF finds each key's function on the mod by its name in MusicReplacer_data.lua.
mod.next_song = SituationPlayback.next_song
mod.restart_song = SituationPlayback.restart_song
mod.previous_song = SituationPlayback.previous_song
mod.pause_song = SituationPlayback.pause_song
mod.remove_song = SituationPlayback.remove_song
mod.make_override_folder = FolderMaker.make_folder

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
Context.set_borrowing(SituationFolders.borrows)
Context.set_has_songs(SituationFolders.has_songs)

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
	SettingsSync.init(mod, { log = log, settings_file = SettingsFile, messages = Messages })
	SettingsSync.apply({ notify_mod = false })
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
	-- A replaced file deserves another try, so the folders that gave up count again before the context resolves by them.
	Library.on_listed(SituationFolders.retry_all)
	-- Whether a context borrows its fallback's folders, and so its choice, depends on the files, so a new listing resolves again.
	Library.on_listed(function()
		Context.refresh(mod)
	end)
	Library.on_checked(Messages.show_listing_checked)
	Loudness.on_measured(Messages.show_songs_measured)
	AudioClient.init(log, { player = Player, disk_path = Library.disk_path, level_of = Loudness.level, is_measured = Loudness.is_measured,
		resumable_songs = SituationPlayback.resumable_songs })
	AudioClient.set_volume(custom_volume())
	AudioClient.set_fade_seconds(mod:get("fade_seconds"))
	SituationEffects.apply_profiles()
	InterfaceSettings.start({ snapshot = overlay_snapshot, meter = AudioClient.meter, is_mod_on = SituationPlayback.is_on() })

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

	SituationPlayback.start()
end

-- DMF also calls these once at startup with initial_call set, to report the saved state. Nothing plays yet then.
mod.on_disabled = function(initial_call)
	SituationPlayback.turn_off(initial_call)

	if initial_call then
		return
	end

	VanillaVolume.restore()
	-- DMF disables the hooks while the mod is off, so a level can end unseen, and its cutscene music and groups of enemies with it.
	Suppression.forget_cutscene_music()
	Suppression.forget_states()
	Hordes.forget()
	InterfaceSettings.apply_overlay(SituationPlayback.is_on())
	log("[mod] turned off, the game's music plays")
end

mod.on_enabled = function(initial_call)
	SituationPlayback.turn_on()

	if initial_call then
		return
	end

	-- The hooks missed every state change while the mod was off.
	Context.relearn()
	AudioClient.try_again()
	InterfaceSettings.apply_overlay(SituationPlayback.is_on())
	log("[mod] turned on, catching up with the game's music states")
end

mod.on_setting_changed = function(setting_id)
	if not SettingsSync.note_value(setting_id) then
		return
	end

	-- settings.txt follows every change, from the mod options or a key such as Toggle Shuffle, so the audio folder keeps it.
	if SettingsFile.holds(setting_id) then
		SettingsSync.save(setting_id)
	end

	if InterfaceSettings.apply(setting_id, SituationPlayback.is_on()) or SituationPlayback.apply_setting(setting_id) then
		return
	end

	if setting_id == "custom_music_volume" then
		AudioClient.set_volume(custom_volume())
	elseif setting_id == "fade_seconds" then
		AudioClient.set_fade_seconds(mod:get("fade_seconds"))
	elseif setting_id == "normalize_loudness" then
		Loudness.set_enabled(mod:get("normalize_loudness"))
		AudioClient.refresh_levels()
		log(string.format("[loudness] evening out turned %s", mod:get("normalize_loudness") and "on" or "off"))
	elseif SituationEffects.is_sound_setting(setting_id) then
		SituationEffects.apply_sound_setting(setting_id)
	elseif setting_id == "resume_songs" and not mod:get("resume_songs") then
		ResumePoints.forget_all()
	end
end

-- The Rescan Audio Folders button in the mod settings calls this.
mod.rescan_audio = function()
	-- It applies settings.txt first, so a player's edits take effect without a restart, and the rescan plays by them.
	SettingsSync.apply({ notify_mod = true })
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
		SituationPlayback.files_listed()
	end

	SituationPlayback.update(dt)
	FolderMaker.update(dt)
	DebugOverlay.update()
	OnScreenMessage.update()
	SituationPlayback.update_pending_change(dt)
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
