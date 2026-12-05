-- Tells which groups of enemies are hordes, patrols, or hound packs, and when the last horde horn sounded.
-- It knows nothing about music, and only reads the sounds the game plays for every player.
-- The server starts a sound for some groups of enemies, such as a horde's, and sends it to every player with the group's ID.
-- The sound's name says what kind of group it is, so the mod learns each group's kind from it.
-- The enemies themselves, with their group IDs, come from enemies.lua.

local Hordes = {}

-- Each kind of group the game starts a sound for, by the start of that sound's name.
-- The game's horde pacing starts the horde sounds, its terror events the event horde sounds, and its monster pacing the patrol sounds.
-- The hound packs come from mutator_chaos_hounds, which circumstances such as darkness and ember add.
local GROUP_KINDS = {
	{ prefix = "wwise/events/minions/play_horde_group_sfx_", kind = "horde" },
	{ prefix = "wwise/events/minions/play_minion_terror_event_group_sfx_", kind = "event_horde" },
	{ prefix = "wwise/events/minions/play_minion_group_sfx_elite_patrole_", kind = "patrol" },
	{ prefix = "wwise/events/minions/play_chaos_hound_group_sound", kind = "hounds" },
}

-- The horns the game plays for a horde, by their sound's name.
-- The game plays the warning before an ambush or a horde from far away spawns, and the arrival as it spawns.
-- The warning's lead is 7 seconds on the game's horde timer, which runs at the game's pacing rate, so it is often shorter in real time.
-- During an event, it plays its own horn as an event's horde comes.
local HORNS = {
	["wwise/events/minions/play_signal_horde_poxwalkers_2d"] = "warning",
	["wwise/events/minions/play_minion_horde_poxwalker_ambush_2d"] = "warning",
	["wwise/events/minions/play_signal_horde_poxwalkers_3d"] = "arrival",
	["wwise/events/minions/play_minion_horde_poxwalker_ambush_3d"] = "arrival",
	["wwise/events/minions/play_mid_event_horde_signal"] = "event",
}

local log = function() end -- It does nothing unless Hordes.init is given a real logger.

local kinds_by_group = {} -- Group ID -> its kind, for every group whose sound started in this level.
local reported_sounds = {} -- Sound name -> true, so a group sound the mod does not know is logged once.
local horn = nil -- The horn of the horde under way, as { kind, seconds_ago }, or nil while none is.
-- Horde group ID -> true for the groups that came after the horn, so the horn clears once its horde is gone.
local horn_groups = {}
local horn_has_groups = false -- True once a horde group came after the horn.

local function kind_of_sound(sound_name)
	for _, group_kind in ipairs(GROUP_KINDS) do
		if sound_name:sub(1, #group_kind.prefix) == group_kind.prefix then
			return group_kind.kind
		end
	end
	return "other"
end

-- Call once from the main mod file's top level.
function Hordes.init(logger)
	log = logger or log
end

-- Call when the game starts a group's sound, with the group's ID and the sound's name.
function Hordes.on_group_sound(group_id, sound_name)
	if type(sound_name) ~= "string" then
		return
	end

	local kind = kind_of_sound(sound_name)
	if kind == "other" and not reported_sounds[sound_name] then
		reported_sounds[sound_name] = true
		log("[hordes] a group's sound the mod does not know: " .. sound_name)
	end
	-- The log shows when each group came, so a horde's arrival lines up with its horn and the game's horde music.
	if kinds_by_group[group_id] == nil then
		log(string.format("[hordes] new group %s: %s, from %s", tostring(group_id), kind, sound_name:match("[^/]+$")))
	end
	kinds_by_group[group_id] = kind

	if kind == "horde" and horn and horn.kind ~= "event" then
		horn_groups[group_id] = true
		horn_has_groups = true
	end
end

-- Call when the game removes a group, which it does once the group's last enemy is gone.
-- The horn of a horde clears once every horde group that came after it is gone.
function Hordes.on_group_gone(group_id)
	local kind = kinds_by_group[group_id]
	if kind == nil then
		return
	end

	kinds_by_group[group_id] = nil
	log(string.format("[hordes] group %s ended: %s", tostring(group_id), kind))

	horn_groups[group_id] = nil
	if horn_has_groups and next(horn_groups) == nil then
		horn = nil
		horn_has_groups = false
	end
end

-- Call when an event ends.
-- The horn of an event's horde has no groups to follow, since some events send that horn and no group sounds, so it clears with its event.
function Hordes.on_event_end()
	if horn and horn.kind == "event" then
		horn = nil
	end
end

-- Call for every sound the game plays. Only the horde horns count.
function Hordes.on_sound(sound_name)
	local kind = HORNS[sound_name]
	if kind then
		-- The arrival belongs to the same horde as the warning before it, so the groups that came with either still count.
		local is_same_horde = kind == "arrival" and horn and horn.kind == "warning"
		if not is_same_horde then
			horn_groups = {}
			horn_has_groups = false
		end
		horn = { kind = kind, seconds_ago = 0 }
		log(string.format("[hordes] %s horn, %s", kind, sound_name:match("[^/]+$")))
	end
end

-- Call when the level ends, since the next level numbers its groups from the start again.
function Hordes.forget()
	kinds_by_group = {}
	horn = nil
	horn_groups = {}
	horn_has_groups = false
end

-- Call every update with the seconds since the last one, so the horn's age keeps counting.
function Hordes.update(dt)
	if horn then
		horn.seconds_ago = horn.seconds_ago + dt
	end
end

-- The kind of the group `group_id`, such as "horde", or nil while its sound has not started.
function Hordes.kind_of(group_id)
	return group_id and kinds_by_group[group_id]
end

-- The horn of the horde under way, as { kind = "warning", "arrival", or "event" for a horde an event sends, seconds_ago }, or nil.
function Hordes.horn()
	return horn
end

-- The enemies in `enemies`, as enemies.lua reads them, that belong to a group with a kind, summed up for each kind.
-- Returns a list ordered by the nearest one, each { kind, count, after_you, nearest = meters }.
function Hordes.near(enemies)
	local by_kind = {}
	local list = {}
	for _, enemy in ipairs(enemies or {}) do
		local kind = Hordes.kind_of(enemy.group)
		if kind then
			local summary = by_kind[kind]
			if not summary then
				summary = { kind = kind, count = 0, after_you = 0, nearest = enemy.distance }
				by_kind[kind] = summary
				list[#list + 1] = summary
			end
			summary.count = summary.count + 1
			if enemy.targets_you then
				summary.after_you = summary.after_you + 1
			end
			summary.nearest = math.min(summary.nearest, enemy.distance)
		end
	end

	table.sort(list, function(a, b) return a.nearest < b.nearest end)
	return list
end

return Hordes
