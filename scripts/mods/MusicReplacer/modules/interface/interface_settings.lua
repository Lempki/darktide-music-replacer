-- Applies the settings of the debug overlay and the on-screen messages, and creates the elements that draw the two.
-- debug_overlay.lua and on_screen_message.lua decide what each of them shows.

local InterfaceSettings = {}

-- The settings that change how the debug overlay looks.
local OVERLAY_SETTINGS = {
	debug_overlay = true,
	debug_overlay_situation = true,
	debug_overlay_song = true,
	debug_overlay_mission = true,
	debug_overlay_scale = true,
	debug_overlay_opacity = true,
}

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

local log = function() end -- It does nothing unless InterfaceSettings.init is given a real logger.
local mod = nil
local DebugOverlay = nil
local OnScreenMessage = nil
local Fonts = nil

-- The overlay's element uses the game's UI classes, so it is only loaded once the overlay is first shown.
local OverlayElement = nil

local function create_overlay_element(constant_elements, draw_layer)
	OverlayElement = OverlayElement or mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/debug_overlay_element")(DebugOverlay, Fonts)
	return OverlayElement:new(constant_elements, draw_layer)
end

-- The on-screen message's element uses the game's UI classes too, so it is only loaded once the message is first shown.
local OnScreenMessageElement = nil

local function create_on_screen_message_element(constant_elements, draw_layer)
	OnScreenMessageElement = OnScreenMessageElement or mod:io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/on_screen_message_element")(OnScreenMessage, Fonts)
	return OnScreenMessageElement:new(constant_elements, draw_layer)
end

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

-- `options.debug_overlay`, `options.on_screen_message`, and `options.fonts` are debug_overlay.lua, on_screen_message.lua, and fonts.lua.
function InterfaceSettings.init(dmf_mod, options)
	mod = dmf_mod
	log = options.log or log
	DebugOverlay = options.debug_overlay
	OnScreenMessage = options.on_screen_message
	Fonts = options.fonts
end

-- `is_mod_on` is false while the mod is turned off in the mod options, which hides the overlay whatever its setting.
function InterfaceSettings.apply_overlay(is_mod_on)
	DebugOverlay.set_sections({
		situation = mod:get("debug_overlay_situation"),
		song = mod:get("debug_overlay_song"),
		mission = mod:get("debug_overlay_mission"),
	})
	-- DMF runs none of the mod's keys and hides its settings while the mod is off, so an overlay that stayed could not be hidden.
	local is_shown = is_mod_on and mod:get("debug_overlay") == true
	DebugOverlay.set_enabled(is_shown, mod:get("debug_overlay_scale") / 100, mod:get("debug_overlay_opacity") / 100)
end

-- Starts the debug overlay and the on-screen messages, each with its settings.
-- `options.snapshot` and `options.meter` are what DebugOverlay.init() takes, and `options.is_mod_on` is what apply_overlay() takes.
function InterfaceSettings.start(options)
	DebugOverlay.init(log, { snapshot = options.snapshot, meter = options.meter, create_element = create_overlay_element,
		on_unavailable = tell_elements_unavailable })
	InterfaceSettings.apply_overlay(options.is_mod_on)
	OnScreenMessage.init(log, { create_element = create_on_screen_message_element, on_unavailable = tell_elements_unavailable })
	apply_on_screen_message_settings()
end

-- Applies a changed setting. Returns true when it is one of the overlay's or the messages', and false when it is another setting.
-- `is_mod_on` is what apply_overlay() takes.
function InterfaceSettings.apply(setting_id, is_mod_on)
	if OVERLAY_SETTINGS[setting_id] then
		InterfaceSettings.apply_overlay(is_mod_on)
		return true
	elseif ON_SCREEN_MESSAGE_SETTINGS[setting_id] then
		apply_on_screen_message_settings()
		return true
	end
	return false
end

return InterfaceSettings
