-- Decides which effects and speed each situation's songs play with, and gives every effect profile its reverb, EQ, and echo.
-- audio_client.lua plays them.
-- `context_name` is nil while no situation plays.

local Reverb = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/reverb")
local Equalizer = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/equalizer")
local Echo = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/echo")
local EffectProfiles = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/effect_profiles")

local SituationEffects = {}

local mod = nil
local AudioClient = nil
local Context = nil

-- The effect profiles, as effect_profiles.lua numbers them: Global, numbered 0, then Profiles 1 to 3.
local GLOBAL_PROFILE = EffectProfiles.GLOBAL
local PROFILE_COUNT = EffectProfiles.COUNT

-- Profile `profile`'s value of the setting `base`, whose id ends in the profile's number.
-- An example is reverb_room_2, or reverb_room_0 for Global.
local function profile_setting(base, profile)
	return mod:get(EffectProfiles.setting_id(base, profile))
end

-- The settings that decide how each effect sounds, without a profile's number, so a change to one sets that effect of its profile again.
local REVERB_SETTINGS = {
	reverb_room = true, reverb_mix = true, reverb_strength = true, reverb_decay = true, reverb_pre_delay = true,
	reverb_damping = true,
}
local EQ_SETTINGS = {}
for _, band in ipairs(Equalizer.BANDS) do
	EQ_SETTINGS[band.id] = true
end
local ECHO_SETTINGS = { echo_mix = true, echo_feedback = true, echo_delay = true }

-- Gives profile `profile`'s effects the reverb that its Reverb Room and the reverb settings below it describe.
local function apply_reverb(profile)
	AudioClient.set_reverb(profile, Reverb.native(profile_setting("reverb_room", profile), {
		mix = profile_setting("reverb_mix", profile),
		strength = profile_setting("reverb_strength", profile),
		decay = profile_setting("reverb_decay", profile),
		pre_delay = profile_setting("reverb_pre_delay", profile),
		damping = profile_setting("reverb_damping", profile),
	}))
end

-- Gives profile `profile`'s effects the EQ that its band settings describe.
local function apply_eq(profile)
	local gains = {}
	for _, band in ipairs(Equalizer.BANDS) do
		gains[band.id] = profile_setting(band.id, profile)
	end
	AudioClient.set_eq(profile, Equalizer.native(gains))
end

-- Gives profile `profile`'s effects the echo that its Echo Mix, Echo Feedback, and Echo Delay describe.
local function apply_echo(profile)
	AudioClient.set_echo(profile, Echo.native({
		mix = profile_setting("echo_mix", profile),
		feedback = profile_setting("echo_feedback", profile),
		delay = profile_setting("echo_delay", profile),
	}))
end

-- The profile number and the setting without it, for the id of one of a profile's settings, such as 2 and "reverb_room".
-- Returns nil for any other setting.
local function split_profile_setting(setting_id)
	local base, number = setting_id:match("^(.+)_(%d+)$")
	local profile = tonumber(number)
	if not profile or profile < GLOBAL_PROFILE or profile > PROFILE_COUNT then
		return nil
	end
	return base, profile
end

-- The effect profile each value of a situation's own Effects choice plays, where None plays none.
-- A stored value the dropdown no longer offers plays Global, as does a situation with no Effects choice.
local PROFILE_CHOICES = { global = GLOBAL_PROFILE, profile_1 = 1, profile_2 = 2, profile_3 = 3 }

-- The situations with Effects at High Intensity and Effects at Low Intensity, each named as its intensity in context.lua.
-- Mortis Trials Wave follows the event's intensity in its folders only, so it has none.
local INTENSITY_EFFECTS_SITUATIONS = { horde = true, event = true }

-- The effects in the order xaudio.lua chains them, which is the order a setup's name lists them in, with the setting that turns each on.
local EFFECT_ORDER = {
	{ name = "eq", use = "use_eq" },
	{ name = "echo", use = "use_echo" },
	{ name = "reverb", use = "use_reverb" },
}

-- The settings of a profile, without its number, that decide which effects and speed its songs play with.
local PROFILE_ROUTING_SETTINGS = { use_eq = true, use_echo = true, use_reverb = true, use_speed = true, playback_speed = true }

-- The settings that pick a situation's effects at the game's high or low intensity, by setting, with the situation each belongs to.
local INTENSITY_EFFECTS_SETTINGS = {
	horde_effects_high = "horde",
	horde_effects_low = "horde",
	event_effects_high = "event",
	event_effects_low = "event",
}

-- The intensity the game has reported for Horde or Event, which their effects follow, or nil without one or for any other situation.
function SituationEffects.intensity_of(context_name)
	return INTENSITY_EFFECTS_SITUATIONS[context_name] and Context.intensity(context_name) or nil
end

-- The effect profile the situation's songs play through, or nil while its Effects choice is None.
local function profile_for(context_name)
	local choice = context_name and mod:get("effects_" .. context_name)

	-- Horde's and Event's own choice gives way to Effects at High or Effects at Low once the game has reported their intensity.
	local intensity = SituationEffects.intensity_of(context_name)
	local intensity_choice = intensity and mod:get(context_name .. "_effects_" .. intensity)
	if intensity_choice and intensity_choice ~= "same" then
		choice = intensity_choice
	end

	if choice == "none" then
		return nil
	end
	return PROFILE_CHOICES[choice] or GLOBAL_PROFILE
end

-- `options` holds the modules it works with: `audio_client` and `context`.
function SituationEffects.init(dmf_mod, options)
	mod = dmf_mod
	AudioClient = options.audio_client
	Context = options.context
end

-- The name of the effects the situation's songs play through, as xaudio.lua names them, or nil for none.
-- It is its profile's number and the effects its profile turns on, such as "2/eq+reverb".
function SituationEffects.effects_for(context_name)
	local profile = profile_for(context_name)
	if not profile then
		return nil
	end

	local names = {}
	for _, effect in ipairs(EFFECT_ORDER) do
		if profile_setting(effect.use, profile) == true then
			names[#names + 1] = effect.name
		end
	end
	if #names == 0 then
		return nil
	end
	return profile .. "/" .. table.concat(names, "+")
end

-- How many times faster than recorded the situation's songs play: its profile's Playback Speed while that profile uses it, else 1.
function SituationEffects.speed_for(context_name)
	local profile = profile_for(context_name)
	if not profile or profile_setting("use_speed", profile) ~= true then
		return 1
	end
	return profile_setting("playback_speed", profile) / 100
end

-- The effects and the speed a song plays with, for the log, such as ", effects 2/echo+reverb, speed 150%", or "" for neither.
function SituationEffects.describe(effects, speed)
	local text = effects and (", effects " .. effects) or ""
	if speed ~= 1 then
		text = text .. string.format(", speed %d%%", math.floor(speed * 100 + 0.5))
	end
	return text
end

-- True when the setting decides which effects or speed the songs of `context_name` play with.
-- The routing settings of every profile count, whichever profile the situation plays through.
function SituationEffects.is_routing_setting(setting_id, context_name)
	local profile_base = split_profile_setting(setting_id)
	return setting_id == "effects_" .. tostring(context_name)
		or (context_name ~= nil and INTENSITY_EFFECTS_SETTINGS[setting_id] == context_name)
		or (profile_base ~= nil and PROFILE_ROUTING_SETTINGS[profile_base] == true)
end

-- True when the setting shapes how a profile's reverb, EQ, or echo sounds.
function SituationEffects.is_sound_setting(setting_id)
	local profile_base = split_profile_setting(setting_id)
	return profile_base ~= nil
		and (REVERB_SETTINGS[profile_base] or EQ_SETTINGS[profile_base] or ECHO_SETTINGS[profile_base]) == true
end

-- Gives the setting's profile the reverb, EQ, or echo that the setting shapes, as its settings describe it now.
-- Any setting that is_sound_setting turns down does nothing.
function SituationEffects.apply_sound_setting(setting_id)
	local profile_base, profile = split_profile_setting(setting_id)
	if REVERB_SETTINGS[profile_base] then
		apply_reverb(profile)
	elseif EQ_SETTINGS[profile_base] then
		apply_eq(profile)
	elseif ECHO_SETTINGS[profile_base] then
		apply_echo(profile)
	end
end

-- Gives every profile its reverb, EQ, and echo.
function SituationEffects.apply_profiles()
	for profile = GLOBAL_PROFILE, PROFILE_COUNT do
		apply_reverb(profile)
		apply_eq(profile)
		apply_echo(profile)
	end
end

return SituationEffects
