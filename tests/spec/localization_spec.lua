-- Pins the mod options' strings against how DMF uses them.
-- DMF's mod:localize runs every string through string.format, so a literal percent sign has to be written "%%".

local FakeEngine = require("tests.helpers.fake_engine")

local INPUT_UTILS = "scripts/managers/input/input_utils"

-- Loads the localization and the options, with the game's text coloring as a stand-in that leaves the text as it is.
local function load_strings()
	local engine = FakeEngine.new()
	package.loaded[INPUT_UTILS] = { apply_color_to_input_text = function(text) return text end }
	local saved_color = rawget(_G, "Color")
	rawset(_G, "Color", { terminal_text_warning_light = function() return {} end })

	local strings = engine:load("MusicReplacer_localization")
	local data = engine:load("MusicReplacer_data")

	rawset(_G, "Color", saved_color)
	package.loaded[INPUT_UTILS] = nil
	return strings, data
end

-- The strings the code looks up itself rather than through the options, each with how many values it is formatted with.
-- A translation has to keep each placeholder, or the message shows the wrong value or none.
local MESSAGE_ARGUMENTS = {
	song_now_playing = 1,
	control_next_song = 1,
	control_previous_song = 1,
	control_restart_song = 1,
	control_paused = 1,
	control_resumed = 1,
	control_no_song = 0,
	control_only_song = 2,
	control_song_gone = 2,
	control_no_songs_left = 1,
	control_remove_confirm = 2,
	control_removed_song = 2,
	control_restored_song = 0,
	control_restored_songs = 1,
	control_nothing_removed = 0,
	control_restored_song_in = 1,
	control_restored_songs_in = 2,
	control_nothing_removed_in = 1,
	control_profile_reset = 1,
	control_shuffle_on = 0,
	control_shuffle_off = 0,
	control_repeat_song_on = 0,
	control_repeat_song_off = 0,
	control_shuffle_on_for = 1,
	control_shuffle_off_for = 1,
	control_repeat_song_on_for = 1,
	control_repeat_song_off_for = 1,
	control_volume = 1,
	override_folder_label = 2,
	vanilla_pick_name = 0,
	silence_pick_name = 0,
	control_game_music_playing = 0,
	error_audio_unavailable = 0,
	error_game_change = 0,
	error_game_updated = 0,
	error_log_unavailable = 0,
	error_settings_unsaved = 0,
	notice_no_songs = 0,
	notice_found_song = 0,
	notice_found_songs_in_folder = 1,
	notice_found_songs = 2,
	notice_skipped_format_file = 0,
	notice_skipped_format_files = 1,
	notice_skipped_unopenable_file = 0,
	notice_skipped_unopenable_files = 1,
	notice_skipped_files = 3,
	notice_measured_song = 0,
	notice_measured_songs = 1,
}

-- How many values `text` formats, leaving out the "%%" that shows a percent sign.
local function placeholder_count(text)
	local _, count = text:gsub("%%%%", ""):gsub("%%[%d%.%-]*%a", "")
	return count
end

-- Every name the options look up in the localization, from every widget below `widgets`.
local function collect_names(widgets, names)
	for _, widget in ipairs(widgets) do
		names[#names + 1] = widget.title or widget.setting_id
		names[#names + 1] = widget.tooltip
		names[#names + 1] = widget.unit_text
		names[#names + 1] = widget.button_text
		for _, option in ipairs(widget.options or {}) do
			names[#names + 1] = option.text
		end
		collect_names(widget.sub_widgets or {}, names)
	end
	return names
end

describe("MusicReplacer_localization.lua", function()
	it("formats every string the way DMF does without an error", function()
		local strings = load_strings()
		local failures = {}

		-- The messages take up to three arguments, such as the counts of skipped files, which the format ignores for every other string.
		for text_id, translations in pairs(strings) do
			local ok, err = pcall(string.format, translations.en, "Hub", "song.mp3", "3")
			if not ok then
				failures[#failures + 1] = text_id .. ": " .. tostring(err)
			end
		end
		table.sort(failures)

		assert_deep_equal(failures, {})
	end)

	it("shows a percent sign as the volume sliders' unit", function()
		local strings = load_strings()

		assert_equal(string.format(strings.percent_unit.en), "%")
	end)

	it("has a string for every name the mod options use", function()
		local strings, data = load_strings()
		local missing = {}

		for _, name in ipairs(collect_names(data.options.widgets, {})) do
			if not strings[name] then
				missing[#missing + 1] = name
			end
		end

		assert_deep_equal(missing, {})
	end)

	it("has every message the code shows, each formatting as many values as the code gives it", function()
		local strings = load_strings()
		local wrong = {}

		for text_id, expected in pairs(MESSAGE_ARGUMENTS) do
			if not strings[text_id] then
				wrong[#wrong + 1] = text_id .. ": missing"
			elseif placeholder_count(strings[text_id].en) ~= expected then
				wrong[#wrong + 1] = string.format("%s: %d placeholder(s), expected %d", text_id, placeholder_count(strings[text_id].en), expected)
			end
		end
		table.sort(wrong)

		assert_deep_equal(wrong, {})
	end)

	-- A message wider than a third of the screen is cut, and about 105 English characters of ordinary text fill that width.
	it("keeps every English error and notice short enough to show whole", function()
		local strings = load_strings()
		local too_long = {}

		for text_id in pairs(MESSAGE_ARGUMENTS) do
			local is_error_or_notice = text_id:find("^error_") or text_id:find("^notice_")
			if is_error_or_notice and #strings[text_id].en > 100 then
				too_long[#too_long + 1] = text_id
			end
		end
		table.sort(too_long)

		assert_deep_equal(too_long, {})
	end)

	it("names every situation, as the messages and the debug overlay do", function()
		local strings = load_strings()
		local Contexts = FakeEngine.new():load("modules/situations/contexts")
		local missing = {}

		for _, context in ipairs(Contexts.list) do
			if not strings["source_" .. context.id] then
				missing[#missing + 1] = "source_" .. context.id
			end
		end

		assert_deep_equal(missing, {})
	end)

	it("has no string that neither the options nor the code use", function()
		local strings, data = load_strings()
		local Contexts = FakeEngine.new():load("modules/situations/contexts")
		local used = {}
		for _, name in ipairs(collect_names(data.options.widgets, {})) do
			used[name] = true
		end
		for text_id in pairs(MESSAGE_ARGUMENTS) do
			used[text_id] = true
		end
		for _, context in ipairs(Contexts.list) do
			used["source_" .. context.id] = true
		end

		local unused = {}
		for text_id in pairs(strings) do
			if not used[text_id] then
				unused[#unused + 1] = text_id
			end
		end
		table.sort(unused)

		assert_deep_equal(unused, {})
	end)

	it("gives every dropdown an options table of its own, since DMF translates each option's text in place", function()
		local _, data = load_strings()
		local seen = {}
		local shared = {}
		local function check(widgets)
			for _, widget in ipairs(widgets) do
				if widget.options then
					if seen[widget.options] then
						shared[#shared + 1] = widget.setting_id .. " shares with " .. seen[widget.options]
					end
					seen[widget.options] = widget.setting_id
				end
				check(widget.sub_widgets or {})
			end
		end
		check(data.options.widgets)

		assert_deep_equal(shared, {})
	end)
end)
