-- Reads what a situation's own settings say about how its songs play: how loud, how long they fade, shuffled, and repeated.
-- A situation without a choice of its own follows the settings for every situation.
-- `context_name` is nil while no situation plays, and then no choice is a situation's own.

local SituationSettings = {}

local mod = nil

-- The setting each choice a situation can make for itself follows by default: Playback's Shuffle and Repeat Song.
local GROUP_SETTINGS = { shuffle = "shuffle", ["repeat"] = "repeat_song" }

-- The situation's own choice for `kind`, a key of GROUP_SETTINGS, as its setting says: "on", "off", or nil to follow the group's.
local function own_choice(kind, context_name)
	local choice = context_name and mod:get(kind .. "_" .. context_name)
	return (choice == "on" or choice == "off") and choice or nil
end

function SituationSettings.init(dmf_mod)
	mod = dmf_mod
end

-- A situation's own Volume, as a share of the Custom Music Volume.
-- The Meat Grinder has none, so it plays at the full share.
function SituationSettings.volume_share(context_name)
	local percent = context_name and mod:get("volume_" .. context_name)
	return type(percent) == "number" and percent / 100 or 1
end

-- A situation's own Fade Length in seconds while its Own Fade Length is on, else nil, so the Playback setting decides.
function SituationSettings.fade_seconds(context_name)
	if not (context_name and mod:get("own_fade_" .. context_name)) then
		return nil
	end
	local seconds = mod:get("fade_seconds_" .. context_name)
	return type(seconds) == "number" and seconds or nil
end

-- The setting that decides `kind` for `context_name`: the situation's own while it has one, else the group's.
-- Returns the setting's id, and whether it is the situation's own.
function SituationSettings.deciding_setting(kind, context_name)
	if own_choice(kind, context_name) then
		return kind .. "_" .. context_name, true
	end
	return GROUP_SETTINGS[kind], false
end

-- True when `kind`, a key of GROUP_SETTINGS, is on for the situation, by its own choice or else the group's.
function SituationSettings.is_on(kind, context_name)
	local choice = own_choice(kind, context_name)
	if choice then
		return choice == "on"
	end
	return mod:get(GROUP_SETTINGS[kind]) == true
end

-- True when a song loops: a folder's only song always does, and with Repeat Song on for its situation, every song does.
function SituationSettings.loops(is_only_file, context_name)
	return is_only_file == true or SituationSettings.is_on("repeat", context_name)
end

return SituationSettings
