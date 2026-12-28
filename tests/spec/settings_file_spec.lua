-- Pins settings_file.lua: the settings kept in settings.txt, written in the menu's order and read back with a player's edits.
-- The file system is a stand-in.

local FakeEngine = require("tests.helpers.fake_engine")

local FOLDER = "./../mods/MusicReplacer/audio"
local FILE = FOLDER .. "/settings.txt"
local HEADER = "# Music Replacer's settings for the songs in this folder, one per line as setting_id = value.\n"
	.. "# After an edit, press Rescan Audio Folders or restart the game. Changing a setting in game before that undoes your edit.\n"
	.. "# You can delete this file at any time. The mod options keep your settings, and the mod writes the file again from them.\n"

-- A menu with one of each kind of setting the file holds, and one of each it leaves out.
local WIDGETS = {
	{
		setting_id = "playback",
		type = "group",
		sub_widgets = {
			{ setting_id = "shuffle", type = "checkbox", default_value = true },
			{ setting_id = "fade_seconds", type = "numeric", default_value = 2, range = { 0, 10 }, decimals_number = 1 },
			{ setting_id = "rescan_audio", type = "button", function_name = "rescan_audio" },
		},
	},
	{
		setting_id = "playback_controls",
		type = "group",
		sub_widgets = {
			{ setting_id = "next_song_keybind", type = "keybind", default_value = {} },
			{ setting_id = "key_fade_seconds", type = "numeric", default_value = 0.5, range = { 0, 10 }, decimals_number = 1 },
		},
	},
	{
		setting_id = "music_per_situation",
		type = "group",
		sub_widgets = {
			{
				setting_id = "shown_situation",
				type = "dropdown",
				default_value = "explore",
				options = { { text = "source_explore", value = "explore" }, { text = "source_hub", value = "hub" } },
				sub_widgets = {
					{
						setting_id = "source_explore",
						type = "dropdown",
						default_value = "custom",
						options = { { text = "source_custom", value = "custom" }, { text = "source_silence", value = "silence" } },
					},
				},
			},
		},
	},
	{
		setting_id = "on_screen_messages",
		type = "group",
		sub_widgets = {
			{ setting_id = "message_color", type = "color", default_value = { 217, 200, 200, 195 }, has_alpha = true },
		},
	},
	{
		setting_id = "debug",
		type = "group",
		sub_widgets = {
			{ setting_id = "diagnostic_mode", type = "checkbox", default_value = false },
		},
	},
}

-- A file system that keeps whole files in `files`, by path, and refuses every write while `read_only` is set.
local function new_file_system(files)
	local fs = { files = files or {}, read_only = false }

	fs.io = {
		open = function(path, mode)
			if mode == "r" then
				if fs.files[path] == nil then
					return nil, "no such file"
				end
				return {
					read = function() return fs.files[path] end,
					close = function() end,
				}
			end

			if fs.read_only then
				return nil, "access denied"
			end
			fs.files[path] = ""
			return {
				write = function(_, ...) fs.files[path] = fs.files[path] .. table.concat({ ... }) end,
				close = function() end,
			}
		end,
	}

	return fs
end

-- Returns an initialized settings_file.lua over `widgets` and a settings.txt holding `text`, the file system, and the logged lines.
local function load_settings_file(text, widgets)
	local fs = new_file_system({ [FILE] = text })
	local engine = FakeEngine.new({ lua = { io = fs.io } })
	local SettingsFile = engine:load("modules/songs/settings_file")
	local lines = {}
	SettingsFile.init(function(line) lines[#lines + 1] = line end, FOLDER, widgets or WIDGETS)
	return SettingsFile, fs, lines
end

describe("settings_file.lua", function()
	it("reads nothing while the file is missing", function()
		local SettingsFile = load_settings_file(nil)

		assert_equal(SettingsFile.read(), nil)
	end)

	it("writes each setting it holds in the menu's order under a header, leaving out the keys, Debug, buttons, and the menu's pickers", function()
		local SettingsFile, fs = load_settings_file(nil)
		local values = { shuffle = false, fade_seconds = 0.5, source_explore = "silence", message_color = { 255, 10, 20, 30 } }

		SettingsFile.write(function(setting_id) return values[setting_id] end)

		assert_equal(fs.files[FILE], HEADER
			.. "shuffle = false\n"
			.. "fade_seconds = 0.5\n"
			.. "source_explore = silence\n"
			.. "message_color = 255, 10, 20, 30\n")
	end)

	it("writes a setting's default when it has no value yet", function()
		local SettingsFile, fs = load_settings_file(nil)

		SettingsFile.write(function() return nil end)

		assert_equal(fs.files[FILE], HEADER
			.. "shuffle = true\n"
			.. "fade_seconds = 2\n"
			.. "source_explore = custom\n"
			.. "message_color = 217, 200, 200, 195\n")
	end)

	it("writes a setting's default, and logs it, when its saved value is no longer one it takes", function()
		local SettingsFile, fs, lines = load_settings_file(nil)
		local values = { shuffle = "on", fade_seconds = 12, source_explore = "skip", message_color = { 1, 2, 3 } }

		SettingsFile.write(function(setting_id) return values[setting_id] end)

		assert_equal(fs.files[FILE], HEADER
			.. "shuffle = true\n"
			.. "fade_seconds = 2\n"
			.. "source_explore = custom\n"
			.. "message_color = 217, 200, 200, 195\n")
		assert_equal(#lines, 4)
		assert_equal(lines[3], "[settings] source_explore holds skip, which is no value of it, so settings.txt gets its default")
	end)

	it("reads back what it wrote", function()
		local SettingsFile = load_settings_file(nil)
		local values = { shuffle = false, fade_seconds = 7.5, source_explore = "silence", message_color = { 255, 10, 20, 30 } }

		SettingsFile.write(function(setting_id) return values[setting_id] end)

		assert_deep_equal(SettingsFile.read(), values)
	end)

	it("gives the text it writes and reads back the same fingerprint, and any edit another one", function()
		local SettingsFile, fs = load_settings_file(nil)

		local written = SettingsFile.write(function() return nil end)
		local _, read_back = SettingsFile.read()
		fs.files[FILE] = fs.files[FILE]:gsub("fade_seconds = 2", "fade_seconds = 3")
		local _, edited = SettingsFile.read()

		assert_equal(type(written), "string")
		assert_equal(read_back, written)
		assert_equal(edited ~= written, true)
	end)

	it("reads a player's edits with spaces, comments, blank lines, Windows line ends, and colors apart by spaces", function()
		local SettingsFile, _, lines = load_settings_file("# my setup\r\n\r\n  shuffle=false  \r\nfade_seconds =   3\r\nmessage_color = 1 2 3 4")

		assert_deep_equal(SettingsFile.read(), { shuffle = false, fade_seconds = 3, message_color = { 1, 2, 3, 4 } })
		assert_equal(#lines, 0)
	end)

	it("rounds a number to its slider's decimals", function()
		local SettingsFile = load_settings_file("fade_seconds = 2.26")

		assert_deep_equal(SettingsFile.read(), { fade_seconds = 2.3 })
	end)

	it("leaves out and logs a value outside its setting's range or options, or not of its kind", function()
		local SettingsFile, _, lines = load_settings_file(table.concat({
			"shuffle = yes",
			"fade_seconds = 11",
			"fade_seconds = -1",
			"source_explore = game",
			"message_color = 1, 2, 3",
			"message_color = 1, 2, 3, 256",
			"message_color = 1, 2, 3, 4.5",
		}, "\n"))

		assert_deep_equal(SettingsFile.read(), {})
		assert_equal(#lines, 7)
		assert_equal(lines[1], "[settings] settings.txt line 1 is no setting the file holds, or no value of it, so it is left out: shuffle = yes")
	end)

	it("leaves out and logs a setting it does not hold, such as a key, a Debug setting, or an unknown one", function()
		local SettingsFile, _, lines = load_settings_file("key_fade_seconds = 1\ndiagnostic_mode = true\nshown_situation = hub\nno_such_setting = 1\nnot a setting\nshuffle = false")

		assert_deep_equal(SettingsFile.read(), { shuffle = false })
		assert_equal(#lines, 5)
		assert_equal(lines[5], "[settings] settings.txt line 5 is no setting the file holds, or no value of it, so it is left out: not a setting")
	end)

	it("takes the last line of a setting written twice", function()
		local SettingsFile = load_settings_file("shuffle = false\nshuffle = true")

		assert_deep_equal(SettingsFile.read(), { shuffle = true })
	end)

	it("tells the settings it holds from those it does not", function()
		local SettingsFile = load_settings_file(nil)

		assert_equal(SettingsFile.holds("shuffle"), true)
		assert_equal(SettingsFile.holds("source_explore"), true)
		assert_equal(SettingsFile.holds("key_fade_seconds"), false)
		assert_equal(SettingsFile.holds("diagnostic_mode"), false)
		assert_equal(SettingsFile.holds("shown_situation"), false)
		assert_equal(SettingsFile.holds("rescan_audio"), false)
	end)

	it("logs and reports a file it could not write", function()
		local SettingsFile, fs, lines = load_settings_file(nil)
		fs.read_only = true

		assert_equal(SettingsFile.write(function() return nil end), nil)
		assert_equal(lines[1], "[settings] could not write settings.txt: access denied")
	end)

	it("reads back every default of the mod's own options, and holds no key or Debug setting", function()
		local engine = FakeEngine.new()
		local data = engine:load("MusicReplacer_data")
		local SettingsFile, fs = load_settings_file(nil, data.options.widgets)

		SettingsFile.write(function() return nil end)
		local values = SettingsFile.read()

		local count = 0
		for line in fs.files[FILE]:gmatch("[^\n]+") do
			if line:sub(1, 1) ~= "#" then
				count = count + 1
			end
		end
		local read_count = 0
		for _ in pairs(values) do
			read_count = read_count + 1
		end
		assert_equal(read_count, count)
		assert_equal(SettingsFile.holds("custom_music_volume"), true)
		assert_equal(SettingsFile.holds("voice_chat_hold_seconds"), true)
		assert_equal(SettingsFile.holds("combat_enemies"), true)
		assert_equal(SettingsFile.holds("message_color"), true)
		assert_equal(SettingsFile.holds("next_song_keybind"), false)
		assert_equal(SettingsFile.holds("key_fade_seconds"), false)
		assert_equal(SettingsFile.holds("diagnostic_mode"), false)
		assert_equal(SettingsFile.holds("debug_overlay_scale"), false)
	end)
end)
