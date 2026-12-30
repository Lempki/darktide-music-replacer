-- Keeps the settings of the songs in settings.txt in the audio folder, beside loudness.txt and removed.txt, so a copied folder has them.
-- The file holds one setting per line as `setting_id = value`, in the order of the mod options, so a player can edit it by hand.
-- It holds every setting except the keys, Key Fade Length, and Debug, which are the player's own.
-- The pickers that only choose what the menu shows are not in it either.
-- docs/troubleshooting.md lists each setting it leaves out.
-- A line the mod does not know, or a value outside its setting's range or options, is left out and logged, and its setting keeps its value.

local SettingsFile = {}

local _io = Mods and Mods.lua and Mods.lua.io

local FILE_NAME = "settings.txt"
local HEADER = "# Music Replacer's settings for the songs in this folder, one per line as setting_id = value.\n"
	.. "# After an edit, press Rescan Audio Folders or restart the game. Changing a setting in game before that undoes your edit.\n"
	.. "# You can delete this file at any time. The mod options keep your settings, and the mod writes the file again from them.\n"

-- Groups whose settings are the player's own, whatever songs they play.
local PLAYERS_OWN_GROUPS = { playback_controls = true, debug = true }

-- Dropdowns that only choose which situation's or profile's settings the menu shows. The settings below them are kept.
local MENU_PICKERS = { shown_situation = true, shown_profile = true }

local KEPT_TYPES = { checkbox = true, numeric = true, dropdown = true, color = true }

-- Matches `setting_id = value`, with any spaces around the id, the equals sign, and the value.
local LINE_PATTERN = "^%s*([%w_]+)%s*=%s*(.-)%s*$"

local log = function() end -- It does nothing unless SettingsFile.init is given a real logger.
local file_path_on_disk = nil
local settings = {} -- The widgets of the kept settings, in the order of the mod options.
local setting_by_id = {}

local function collect(widgets)
	for _, widget in ipairs(widgets) do
		local is_players_own = widget.type == "group" and PLAYERS_OWN_GROUPS[widget.setting_id]
		if not is_players_own then
			if KEPT_TYPES[widget.type] and not MENU_PICKERS[widget.setting_id] then
				settings[#settings + 1] = widget
				setting_by_id[widget.setting_id] = widget
			end
			if widget.sub_widgets then
				collect(widget.sub_widgets)
			end
		end
	end
end

-- Rounds `number` to `decimals` places, as the setting's slider does.
local function rounded(number, decimals)
	local scale = 10 ^ (decimals or 0)
	return math.floor(number * scale + 0.5) / scale
end

local function color_size(widget)
	return widget.has_alpha and 4 or 3
end

local function is_channel(channel)
	return type(channel) == "number" and channel == math.floor(channel) and channel >= 0 and channel <= 255
end

-- True when `setting_value` is one of the values `widget`'s setting takes.
local function is_value_of(widget, setting_value)
	if widget.type == "checkbox" then
		return type(setting_value) == "boolean"
	end

	if widget.type == "numeric" then
		return type(setting_value) == "number" and setting_value >= widget.range[1] and setting_value <= widget.range[2]
	end

	if widget.type == "dropdown" then
		for _, option in ipairs(widget.options) do
			if option.value == setting_value then
				return true
			end
		end
		return false
	end

	-- A color is its channels, alpha first when it has one, each a whole number from 0 to 255.
	if type(setting_value) ~= "table" or #setting_value ~= color_size(widget) then
		return false
	end
	for _, channel in ipairs(setting_value) do
		if not is_channel(channel) then
			return false
		end
	end
	return true
end

-- What `text` reads as for `widget`'s setting, before it is checked to be one of the setting's values.
local function read_value(widget, text)
	if widget.type == "checkbox" then
		if text == "true" then
			return true
		elseif text == "false" then
			return false
		end
		return nil
	end

	if widget.type == "numeric" then
		local number = tonumber(text)
		return number and rounded(number, widget.decimals_number)
	end

	if widget.type == "dropdown" then
		for _, option in ipairs(widget.options) do
			if tostring(option.value) == text then
				return option.value
			end
		end
		return nil
	end

	-- A color's channels are apart by commas or spaces.
	local channels = {}
	for channel_text in text:gmatch("[^,%s]+") do
		channels[#channels + 1] = tonumber(channel_text) or channel_text
	end
	return channels
end

-- The value `text` stands for in `widget`'s setting, or nil when it is none of that setting's values.
local function parsed(widget, text)
	local setting_value = read_value(widget, text)
	if setting_value == nil or not is_value_of(widget, setting_value) then
		return nil
	end
	return setting_value
end

local function formatted(widget, setting_value)
	if widget.type == "color" then
		local channels = {}
		for index = 1, color_size(widget) do
			channels[index] = tostring(setting_value[index])
		end
		return table.concat(channels, ", ")
	end
	return tostring(setting_value)
end

-- A short text that tells one version of the file from another: its length, and a checksum of its bytes.
-- It stands in for the whole text where DMF stores it, since a player can write anything into the file.
local function fingerprint_of(text)
	local checksum = 0
	for index = 1, #text do
		checksum = (checksum * 31 + text:byte(index)) % 2 ^ 32
	end
	return string.format("%d-%.0f", #text, checksum)
end

-- `folder` is where the file lives, the audio folder, and `widgets` the mod options' widgets, as MusicReplacer_data.lua lists them.
function SettingsFile.init(logger, folder, widgets)
	log = logger or log
	file_path_on_disk = folder and (folder .. "/" .. FILE_NAME)
	settings = {}
	setting_by_id = {}
	collect(widgets)
end

-- True for a setting the file holds.
function SettingsFile.holds(setting_id)
	return setting_by_id[setting_id] ~= nil
end

-- The values in the file, by setting id, and the fingerprint of its text, or nil when there is no file.
function SettingsFile.read()
	if not (_io and file_path_on_disk) then
		return nil
	end

	local file = _io.open(file_path_on_disk, "r")
	if not file then
		return nil
	end
	local text = file:read("*a") or ""
	file:close()

	local values = {}
	local line_number = 0
	for line in (text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
		line_number = line_number + 1
		local trimmed = line:match("^%s*(.-)%s*$")
		if trimmed ~= "" and trimmed:sub(1, 1) ~= "#" then
			local setting_id, value_text = trimmed:match(LINE_PATTERN)
			local widget = setting_id and setting_by_id[setting_id]
			local setting_value = widget and parsed(widget, value_text)
			if setting_value == nil then
				log(string.format("[settings] %s line %d is no setting the file holds, or no value of it, so it is left out: %s",
					FILE_NAME, line_number, trimmed))
			else
				values[setting_id] = setting_value
			end
		end
	end
	return values, fingerprint_of(text)
end

-- Writes every setting the file holds, taking each value from `value_of(setting_id)`.
-- A setting without a value, or with one it no longer takes, such as a choice an update removed, gets its default.
-- Otherwise the next read would leave the line out, and the setting would keep that value at every launch.
-- Returns the fingerprint of the text it wrote, or nil when the file could not be written.
function SettingsFile.write(value_of)
	if not (_io and file_path_on_disk) then
		return nil
	end

	local file, err = _io.open(file_path_on_disk, "w")
	if not file then
		log(string.format("[settings] could not write %s: %s", FILE_NAME, tostring(err)))
		return nil
	end

	local lines = {}
	for _, widget in ipairs(settings) do
		local setting_value = value_of(widget.setting_id)
		if setting_value == nil then
			setting_value = widget.default_value
		elseif not is_value_of(widget, setting_value) then
			log(string.format("[settings] %s holds %s, which is no value of it, so %s gets its default",
				widget.setting_id, tostring(setting_value), FILE_NAME))
			setting_value = widget.default_value
		end
		lines[#lines + 1] = widget.setting_id .. " = " .. formatted(widget, setting_value)
	end

	local text = HEADER .. table.concat(lines, "\n") .. "\n"
	file:write(text)
	file:close()
	return fingerprint_of(text)
end

return SettingsFile
