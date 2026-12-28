-- Pins the parts of interface_settings.lua that music_replacer_spec.lua does not reach.
-- The overlay, the on-screen message, and the fonts are stand-ins, and so are the files of the two elements.

local FakeEngine = require("tests.helpers.fake_engine")

local FONTS = { name = "fonts" }
local SNAPSHOT = function() end
local METER = function() end

-- A stand-in for debug_overlay.lua or on_screen_message.lua.
-- It keeps its options, whether it is on, and how often its settings were applied.
local function new_target()
	local target = { applied = 0, set_sections = function() end, set_shown_kinds = function() end, set_timing = function() end }
	function target.init(_, options) target.options = options end
	function target.set_enabled(on) target.is_on, target.applied = on, target.applied + 1 end
	return target
end

-- A stand-in for an element's file, which keeps what each load of the class was given.
-- An element is the arguments it was made with.
local function new_element_file(loads)
	return function(...)
		loads[#loads + 1] = { ... }
		return { new = function(_, ...) return { ... } end }
	end
end

-- Returns the module started, with its stand-ins and the engine.
local function started()
	local parts = { overlay = new_target(), message = new_target(), overlay_loads = {}, message_loads = {} }
	parts.engine = FakeEngine.new({ modules = {
		debug_overlay_element = new_element_file(parts.overlay_loads),
		on_screen_message_element = new_element_file(parts.message_loads),
	} })
	parts.settings = parts.engine:load("modules/interface/interface_settings")
	parts.settings.init(parts.engine.mod, { debug_overlay = parts.overlay, on_screen_message = parts.message, fonts = FONTS })
	parts.settings.start({ snapshot = SNAPSHOT, meter = METER, is_mod_on = true })
	return parts
end

-- The widget with `setting_id` among `widgets` and the widgets below them.
local function find_widget(widgets, setting_id)
	for _, widget in ipairs(widgets or {}) do
		local found = widget.setting_id == setting_id and widget or find_widget(widget.sub_widgets, setting_id)
		if found then
			return found
		end
	end
	return nil
end

-- Adds the setting ids of the widgets below `widget` to `ids`, and returns `ids`.
local function collect_ids(widget, ids)
	for _, sub_widget in ipairs(widget.sub_widgets or {}) do
		ids[#ids + 1] = sub_widget.setting_id
		collect_ids(sub_widget, ids)
	end
	return ids
end

-- Checks that each of `setting_ids` alone applies the settings of `target` once.
local function assert_each_applies(parts, target, setting_ids)
	for _, setting_id in ipairs(setting_ids) do
		local applied = target.applied
		assert_equal(parts.settings.apply(setting_id, true), true, setting_id)
		assert_equal(target.applied, applied + 1, setting_id)
	end
end

describe("interface_settings.lua", function()
	it("follows a change to any setting the mod options have for the overlay and the messages", function()
		local parts = started()
		local widgets = parts.engine:load("MusicReplacer_data").options.widgets

		local overlay_ids = collect_ids(find_widget(widgets, "debug_overlay"), { "debug_overlay" })
		assert_equal(#overlay_ids > 1, true, "the overlay has settings below its own")
		assert_each_applies(parts, parts.overlay, overlay_ids)

		local message_ids = collect_ids(find_widget(widgets, "on_screen_messages"), {})
		assert_equal(#message_ids > 0, true, "the messages have settings")
		assert_each_applies(parts, parts.message, message_ids)
	end)

	it("leaves every other setting to the caller", function()
		local parts = started()

		assert_equal(parts.settings.apply("fade_seconds", true), false)

		assert_equal(parts.overlay.applied, 1)
		assert_equal(parts.message.applied, 1)
	end)

	it("gives the overlay its snapshot and its meter", function()
		local parts = started()

		assert_equal(parts.overlay.options.snapshot, SNAPSHOT)
		assert_equal(parts.overlay.options.meter, METER)
	end)

	it("keeps the overlay hidden when its setting is turned on while the mod is turned off", function()
		local parts = started()
		parts.engine.mod:set("debug_overlay", true)

		parts.settings.apply("debug_overlay", false)
		assert_equal(parts.overlay.is_on, false)

		parts.settings.apply_overlay(true)
		assert_equal(parts.overlay.is_on, true)
	end)

	it("loads each element's class once, when the element is first created", function()
		local parts = started()
		for _, case in ipairs({ { parts.overlay, parts.overlay_loads }, { parts.message, parts.message_loads } }) do
			local target, loads = case[1], case[2]
			assert_equal(#loads, 0)

			assert_deep_equal(target.options.create_element("constant elements", 900), { "constant elements", 900 })
			target.options.create_element("rebuilt constant elements", 900)

			assert_equal(#loads, 1)
			assert_equal(loads[1][1], target)
			assert_equal(loads[1][2], FONTS)
		end
	end)
end)
