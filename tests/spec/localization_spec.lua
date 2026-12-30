-- Pins the mod options' strings against how DMF uses them.
-- DMF's mod:localize runs every string through string.format, so a literal percent sign has to be written "%%".

local FakeEngine = require("tests.helpers.fake_engine")

local INPUT_UTILS = "scripts/managers/input/input_utils"

-- Loads the localization and the options with `input_utils` and `color` as the game's text coloring, and returns the mod too.
local function load_with_coloring(input_utils, color)
	local engine = FakeEngine.new()
	local saved_color = rawget(_G, "Color")
	package.loaded[INPUT_UTILS] = input_utils
	rawset(_G, "Color", color)

	local ok, strings = pcall(engine.load, engine, "MusicReplacer_localization")
	local data = engine:load("MusicReplacer_data")

	rawset(_G, "Color", saved_color)
	package.loaded[INPUT_UTILS] = nil
	if not ok then
		error(strings, 0)
	end
	return strings, data, engine.mod
end

-- The same, with a stand-in for the coloring that leaves the text as it is.
local function load_strings()
	return load_with_coloring(
		{ apply_color_to_input_text = function(text) return text end },
		{ terminal_text_warning_light = function() return {} end }
	)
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
	music_paused = 0,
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
	control_folder_made = 1,
	control_folder_exists = 1,
	control_folder_failed = 1,
	folder_of_several = 3,
	control_folder_no_name = 1,
	control_folder_not_custom = 2,
	control_folder_no_situation = 0,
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
	error_elements_unavailable = 0,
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

describe("MusicReplacer_localization.lua without the game's text coloring", function()
	local function mark(text) return "<" .. text .. ">" end
	local input_utils = { apply_color_to_input_text = mark }
	local color = { terminal_text_warning_light = function() return { 255, 1, 2, 3 } end }
	-- The game's Color raises an error for a name it does not have.
	local color_without_name = setmetatable({}, { __index = function(_, name) error("No color named " .. name) end })

	-- DMF loads no part of the mod when this file fails, so each case has to give every string, as plain text.
	local function assert_loads_plain(broken_input_utils, broken_color)
		local plain_strings = load_strings()
		local strings, _, mod = load_with_coloring(broken_input_utils, broken_color)

		assert_deep_equal(strings, plain_strings)
		assert_equal(type(mod.tooltip_color_error), "string")
	end

	it("colors the highlighted terms while the game has everything", function()
		local strings, _, mod = load_with_coloring(input_utils, color)

		assert_equal(strings.shuffle_tooltip.en:match("<Off>"), "<Off>")
		assert_equal(mod.tooltip_color_error, nil)
	end)

	it("loads with plain tooltips when input_utils.lua is gone", function()
		assert_loads_plain(nil, color)
	end)

	it("loads with plain tooltips when apply_color_to_input_text is gone", function()
		assert_loads_plain({}, color)
	end)

	it("loads with plain tooltips when apply_color_to_input_text fails", function()
		assert_loads_plain({ apply_color_to_input_text = function() error("changed") end }, color)
	end)

	it("loads with plain tooltips when apply_color_to_input_text returns no text", function()
		assert_loads_plain({ apply_color_to_input_text = function() end }, color)
	end)

	it("loads with plain tooltips when terminal_text_warning_light is gone", function()
		assert_loads_plain(input_utils, color_without_name)
	end)

	it("loads with plain tooltips when Color is gone", function()
		assert_loads_plain(input_utils, nil)
	end)
end)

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
