-- Sets how loud the game's own music plays, through the Wwise parameter that the game's Music slider sets.
-- The player's songs read the slider from the game's settings, never from Wwise, so this leaves their level alone.

local GameEngine = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/game_engine")

local VanillaVolume = {}

-- The game's sound_settings.lua gives its Music slider's setting and its Wwise parameter this one name.
local MUSIC_SLIDER = "options_music_slider"

-- Wwise holds the parameter as a float, so a value this close to the wanted one counts as the same.
local TOLERANCE = 0.001

local log_detail = function() end -- It does nothing unless VanillaVolume.init is given a real logger.

-- A pause fades the game's music out and back in over this long, which is over before a change of situation settles.
local PAUSE_FADE_SECONDS = 0.5

-- The share of its volume that a pause leaves the game's music now, from 0 to 1.
local pause_level = 1

-- The value the mod last set, compared instead of Wwise's own while that cannot be read.
local last_set = nil

-- Dragging the setting passes through every percent on the way, so a share is logged only once it has stayed the same this long.
local LOG_SETTLE_SECONDS = 1

-- The share of the slider last logged. The slider's own level, a share of 1, needs no line until a lower one was logged.
local logged_share = 1
local latest_share = 1 -- The share of the last update.
local latest_share_elapsed = 0 -- The seconds since latest_share last changed.

local function slider_value()
	return GameEngine.user_setting("sound_settings", MUSIC_SLIDER) or 100
end

-- The game's music manager keeps its Wwise world from boot to exit, so the parameter can be read back on every screen.
-- Returns nil while the game has no music manager, or when a game update has removed the engine's function for it.
local function read_parameter()
	local game_sync = Managers.wwise_game_sync
	local wwise_world = game_sync and game_sync._wwise_world
	if not wwise_world then
		return nil
	end
	return GameEngine.get_global_parameter(wwise_world, MUSIC_SLIDER)
end

-- Without the slider's value, the parameter would be set as if the slider stood at 100, so the game's own value is left alone.
local function can_follow_slider()
	return GameEngine.has("user_setting") and GameEngine.has("set_parameter")
end

local function set_parameter(value)
	GameEngine.set_parameter(MUSIC_SLIDER, value)
	last_set = value
end

local function log_settled_share(dt, share)
	if share ~= latest_share then
		latest_share = share
		latest_share_elapsed = 0
		return
	end

	latest_share_elapsed = latest_share_elapsed + dt
	if share ~= logged_share and latest_share_elapsed >= LOG_SETTLE_SECONDS then
		log_detail(string.format("[vanilla] the game's music plays at %d%% of the Music slider", math.floor(share * 100 + 0.5)))
		logged_share = share
	end
end

-- Call once from the main mod file's top level, with the logger for the detailed log.
function VanillaVolume.init(detail_logger)
	log_detail = detail_logger or log_detail
end

-- Call every update while the mod is on, with the seconds since the last one.
-- `share` is the Vanilla Music Volume as a share of the game's Music slider, from 0 to 1.
-- While `is_paused` is true, the music is silent and still plays on, whether a state or an event started it.
-- The share holds while the player's songs or silence play too.
-- The game's music fades out under a song that takes over, and its tail would jump up if the slider's own value came back then.
-- The game sets the parameter itself whenever its slider moves or its settings apply, so the value is compared with what Wwise holds.
-- Wwise takes a new value on its next update, so it reads the old one for a moment after a set, and the set repeats until then.
function VanillaVolume.update(dt, share, is_paused)
	if not can_follow_slider() then
		return
	end

	local fade_step = dt / PAUSE_FADE_SECONDS
	pause_level = math.max(0, math.min(1, pause_level + (is_paused and -fade_step or fade_step)))
	share = share * pause_level

	log_settled_share(dt, share)

	local wanted = slider_value() * share
	local current = read_parameter()
	if current == nil then
		current = last_set
	end
	if current ~= nil and math.abs(current - wanted) < TOLERANCE then
		return
	end
	set_parameter(wanted)
end

-- Sets the parameter back to the slider's value, as the game sets it, for when the mod is turned off or unloaded.
function VanillaVolume.restore()
	if not can_follow_slider() then
		return
	end

	pause_level = 1
	logged_share = 1
	latest_share = 1
	set_parameter(slider_value())
end

return VanillaVolume
