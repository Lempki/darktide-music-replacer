-- The keys and buttons that change a setting themselves or bring removed songs back.
-- They work whatever plays, unlike the keys that act on a song, which are in situation_playback.lua.

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")
local EffectProfiles = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/effect_profiles")

local SettingControls = {}

local log = function() end -- It does nothing unless SettingControls.init is given a real logger.
local mod = nil
local notify_control = nil
local current_context = nil
local SituationSettings = nil
local RemovedSongs = nil
local Library = nil

-- Turns the Debug Overlay setting itself on or off, so the checkbox follows and the choice stays after a restart.
-- The overlay showing or hiding is the only feedback, so no message shows.
local function toggle_debug_overlay()
	local is_on = not mod:get("debug_overlay")
	mod:set("debug_overlay", is_on, true)
	log(string.format("[control] debug overlay %s", is_on and "on" or "off"))
end

-- Turns `kind`, "shuffle" or "repeat", on or off where it is decided for the situation playing now, and says so.
-- A situation with its own choice gets the other one, and otherwise Playback's setting flips, so the key always changes what you hear.
-- `messages` names the message for each outcome: on, off, and on_for and off_for, which name the situation.
local function toggle_deciding(kind, messages)
	local context_name = current_context()
	local setting_id, own = SituationSettings.deciding_setting(kind, context_name)
	local is_on = not SituationSettings.is_on(kind, context_name)
	-- Logged first, since the setting change logs what it does to the song playing now.
	log(string.format("[control] %s %s%s", kind, is_on and "on" or "off", own and (" for " .. context_name) or ""))
	if own then
		mod:set(setting_id, is_on and "on" or "off", true)
		notify_control(is_on and messages.on_for or messages.off_for, mod:localize("source_" .. context_name))
	else
		mod:set(setting_id, is_on, true)
		notify_control(is_on and messages.on or messages.off)
	end
end

-- The Toggle Shuffle key. It changes a setting itself, so the mod options show the new choice and it lasts.
-- It works whatever plays, since it only decides what the next pick does.
local function toggle_shuffle()
	toggle_deciding("shuffle", {
		on = "control_shuffle_on",
		off = "control_shuffle_off",
		on_for = "control_shuffle_on_for",
		off_for = "control_shuffle_off_for",
	})
end

-- The Toggle Repeat Song key. Like Toggle Shuffle, it changes a setting itself, and works whatever plays.
local function toggle_repeat_song()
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
local function lower_volume()
	step_volume(-VOLUME_STEP_PERCENT)
end

-- The Raise Volume key.
local function raise_volume()
	step_volume(VOLUME_STEP_PERCENT)
end

-- The Restore All Removed Songs button. Listing the folders again brings the songs back into every rotation.
local function restore_removed_songs()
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

-- A situation's own Restore Removed Songs button, which puts back only the songs removed from that situation's folders.
local function restore_removed_in(context_name)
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

-- The name a message gives effect profile `profile`, such as Global or Profile 2.
local function profile_label(profile)
	if profile == EffectProfiles.GLOBAL then
		return mod:localize("profile_global")
	end
	return mod:localize("profile_" .. profile)
end

-- An effect profile's Reset button, which puts every setting of that profile back to the profile's own default.
-- Each setting changes as if the player had changed it, so the song playing now and the mod options follow at once.
local function reset_profile(profile)
	for _, setting in ipairs(EffectProfiles.SETTINGS) do
		mod:set(EffectProfiles.setting_id(setting.name, profile), EffectProfiles.default(setting.name, profile), true)
	end
	log(string.format("[control] reset effect profile %d", profile))
	notify_control("control_profile_reset", profile_label(profile))
end

-- Puts every key's and button's function on the mod, where DMF finds it by the name in MusicReplacer_data.lua.
-- `options.notify_control` shows a key's message, unless For Key Presses is off.
-- `options.current_context` returns the situation playing now, or nil.
-- The rest of `options` is `log` and the modules it works with: `situation_settings`, `removed_songs`, and `library`.
function SettingControls.init(dmf_mod, options)
	mod = dmf_mod
	log = options.log
	notify_control = options.notify_control
	current_context = options.current_context
	SituationSettings = options.situation_settings
	RemovedSongs = options.removed_songs
	Library = options.library

	mod.toggle_debug_overlay = toggle_debug_overlay
	mod.toggle_shuffle = toggle_shuffle
	mod.toggle_repeat_song = toggle_repeat_song
	mod.lower_volume = lower_volume
	mod.raise_volume = raise_volume
	mod.restore_removed_songs = restore_removed_songs

	-- DMF calls a button's function by its name, so every situation and every profile gets a function of its own.
	for _, context in ipairs(Contexts.list) do
		if not context.own_settings then
			mod["restore_removed_" .. context.id] = function() restore_removed_in(context.id) end
		end
	end
	for profile = EffectProfiles.GLOBAL, EffectProfiles.COUNT do
		mod["reset_profile_" .. profile] = function() reset_profile(profile) end
	end
end

return SettingControls
