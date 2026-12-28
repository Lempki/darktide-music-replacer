-- Keeps the mod options and settings.txt in step: the file's values go to the options, and changed options go to the file.
-- settings_file.lua reads and writes the file itself.

local SettingsSync = {}

-- The setting that holds the fingerprint of a settings.txt that could not be written, or nil while the file is up to date.
-- It is no option in the menu, and DMF saves it together with the mod options, so it lasts for as long as they do.
local OUTDATED_FILE_SETTING = "outdated_settings_file"

local log = function() end -- It does nothing unless SettingsSync.init is given a real logger.
local mod = nil
local SettingsFile = nil
local Messages = nil

-- True once a change that settings.txt could not take has shown its message, until the file is written again.
-- Every step of a slider is a change, so without it the message would repeat for each.
local has_shown_unsaved_change = false

-- The fingerprint of settings.txt as the mod last applied or wrote it, or nil before that.
local settings_fingerprint = nil

-- The value each setting had when its last change was reported, by its id.
local reported_values = {}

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

-- `options.settings_file` is settings_file.lua, already started, and `options.messages` is messages.lua, for its show_error().
function SettingsSync.init(dmf_mod, options)
	mod = dmf_mod
	log = options.log or log
	SettingsFile = options.settings_file
	Messages = options.messages
end

-- Keeps the value of a setting that DMF reports as changed.
-- Returns true when it differs from the value at the last report, and for the setting's first report.
-- DMF reports a slider many times a second while it is dragged, mostly with the value it already had.
function SettingsSync.note_value(setting_id)
	local setting_value = mod:get(setting_id)
	local is_new = not is_same_value(reported_values[setting_id], setting_value)
	reported_values[setting_id] = setting_value
	return is_new
end

-- Writes a changed setting to settings.txt, and tells the player when the file cannot be written and so lacks the change.
-- With no file, or with the same value in it, as when Rescan Audio Folders applies a player's edit, the message would be wrong.
function SettingsSync.save(setting_id)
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
function SettingsSync.apply(options)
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

return SettingsSync
