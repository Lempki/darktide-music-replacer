-- Pins the parts of settings_sync.lua that music_replacer_spec.lua does not reach, over a stand-in for settings_file.lua.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module started over a settings.txt that holds `values` and cannot be written, with the mod options in `settings`.
local function with_read_only_file(settings, values)
	local engine = FakeEngine.new({ settings = settings })
	local SettingsSync = engine:load("modules/songs/settings_sync")
	SettingsSync.init(engine.mod, {
		settings_file = {
			read = function() return values, "the file's fingerprint" end,
			write = function() return nil end,
		},
		messages = { show_error = function() end },
	})
	return SettingsSync
end

describe("settings_sync.lua", function()
	it("applies a color of which only one channel changed", function()
		local settings = { message_color = { 255, 10, 20, 30 } }

		with_read_only_file(settings, { message_color = { 255, 10, 20, 99 } }).apply({ notify_mod = false })

		assert_deep_equal(settings.message_color, { 255, 10, 20, 99 })
	end)

	it("keeps a change made after a launch with a settings.txt that cannot be written", function()
		local settings = { custom_music_volume = 80 }
		local values = { custom_music_volume = 40 }

		local first_launch = with_read_only_file(settings, values)
		first_launch.apply({ notify_mod = false })
		assert_equal(settings.custom_music_volume, 40)
		settings.custom_music_volume = 70
		first_launch.save("custom_music_volume")

		with_read_only_file(settings, values).apply({ notify_mod = false })
		assert_equal(settings.custom_music_volume, 70)
	end)

	it("takes a reported change as new only when the setting's value differs from the last one", function()
		local settings = { custom_music_volume = 80, message_color = { 255, 10, 20, 30 } }
		local SettingsSync = with_read_only_file(settings, {})

		assert_equal(SettingsSync.note_value("custom_music_volume"), true)
		assert_equal(SettingsSync.note_value("custom_music_volume"), false)
		settings.custom_music_volume = 70
		assert_equal(SettingsSync.note_value("custom_music_volume"), true)
		settings.custom_music_volume = 80
		assert_equal(SettingsSync.note_value("custom_music_volume"), true)

		assert_equal(SettingsSync.note_value("message_color"), true)
		settings.message_color = { 255, 10, 20, 30 }
		assert_equal(SettingsSync.note_value("message_color"), false)
		settings.message_color = { 255, 10, 20, 99 }
		assert_equal(SettingsSync.note_value("message_color"), true)
	end)
end)
