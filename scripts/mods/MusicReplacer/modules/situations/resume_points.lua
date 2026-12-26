-- Remembers where a context's song stopped, so the song continues when that context returns.
-- A new song is picked only once one ends on its own.
-- Every loading screen forgets everything, so each mission and hub visit starts with fresh picks.

local ResumePoints = {}

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")

-- Explore and combat take turns all through a mission, as do Mortis Trials' waves and breaks.
-- So their songs continue whenever they come back, which the catalog marks as resuming "always".
-- Hordes, boss fights, and events continue only under the sequence rule below, which it marks as "sequence".
-- Last stands, the hub, and the mission's end start a fresh song every time.
local RESUMABLE_CONTEXTS = {}

-- Mission contexts by the priority context.lua resolves them in, lowest first.
local PRIORITY = {}

-- A horde, a boss fight, or an event is one stretch that higher-priority music can interrupt, such as a last stand during an event.
-- Its song continues only if the music did not drop to a lower-priority context in between, which shows that it ended.
-- A new horde, fight, or event then gets a new pick, so a folder with several songs still varies.
local SEQUENCES = {}

-- A menu opens on top of a situation and closes back into it, so the song it interrupts continues, whatever that situation's own rule.
local ON_TOP = {}

for _, context in ipairs(Contexts.list) do
	RESUMABLE_CONTEXTS[context.id] = context.resume ~= nil or nil
	PRIORITY[context.id] = context.priority
	SEQUENCES[context.id] = context.resume == "sequence" or nil
	ON_TOP[context.id] = context.on_top or nil
end

local function ends_sequence(context_name, next_context_name)
	return SEQUENCES[context_name] == true and PRIORITY[next_context_name] ~= nil and PRIORITY[next_context_name] < PRIORITY[context_name]
end

-- Resuming within this many seconds of the end would play only briefly and then switch songs anyway.
local MIN_REMAINING_SECONDS = 10

local mod = nil
local points = {} -- context_name -> a table with file_path and position.
local is_loading = false

-- folder -> a table with file_path and position, for the override folders the current situation switched away from.
-- A situation can move between its folders and back, as Rolling Steel's stages do, so each folder's song continues where it stopped.
-- They last only as long as the situation, and every context resumes them, since they never outlive the situation that played them.
local folder_points = {}
local entered_context = nil

function ResumePoints.init(dmf_mod)
	mod = dmf_mod
end

-- Pass this to Context.on_state_change.
-- A loading screen forgets everything.
-- Nothing is remembered from then on until ResumePoints.enter() gets the preparation screen or the next level's first context.
-- So a song still playing when the debounced change away from the old level arrives is not kept for the next one.
function ResumePoints.on_state_change(group_name, new_state)
	if group_name ~= "music_game_state" or new_state ~= "loading" then
		return
	end

	is_loading = true
	points = {}
	folder_points = {}
end

function ResumePoints.forget_all()
	points = {}
	folder_points = {}
end

-- Forgets the songs for which `is_kept(file_path)` is false, as after their files were removed, since they cannot continue.
function ResumePoints.keep_only(is_kept)
	for _, kept in ipairs({ points, folder_points }) do
		for key, point in pairs(kept) do
			if not is_kept(point.file_path) then
				kept[key] = nil
			end
		end
	end
end

-- Every song that can still continue, each as a table with file_path and position.
function ResumePoints.all()
	local songs = {}
	for _, kept in ipairs({ points, folder_points }) do
		for _, point in pairs(kept) do
			songs[#songs + 1] = point
		end
	end
	return songs
end

-- Call on every context change, before take(), to forget the sequences that the new context ends.
-- A new situation also forgets the songs of the folders the one before switched between.
-- A menu is no new situation, so the folders' songs last through it.
function ResumePoints.enter(context_name)
	if context_name ~= entered_context then
		if not ON_TOP[context_name] and not ON_TOP[entered_context] then
			folder_points = {}
		end
		entered_context = context_name
	end

	-- The loading and briefing contexts are part of the loading screen, not the next level.
	-- The preparation screen comes after its loading screen, so a menu over it keeps its song from the first menu on.
	-- The song from before that loading screen gives way before this runs, so it is not kept.
	if context_name ~= nil and context_name ~= "loading" and context_name ~= "mission_briefing" then
		is_loading = false
	end

	for sequence_name in pairs(SEQUENCES) do
		if ends_sequence(sequence_name, context_name) then
			points[sequence_name] = nil
		end
	end
end

-- Returns the position to keep, or nil when the song is too close to its end.
-- A looping song has no end to be close to, so its position is always kept.
-- A position past `duration` shows that the length Windows gives is too short, as for some files, so it tells nothing about the end.
local function kept_position(position, duration, is_looping)
	if not is_looping and duration and position <= duration and position > duration - MIN_REMAINING_SECONDS then
		return nil
	end
	return position
end

-- Remembers `position` seconds into `file_path` for `context_name`, which is giving way to `next_context_name`.
-- Returns the position it kept, or nil.
-- `duration` is nil while the song's length is unknown.
-- `is_looping` tells whether the song loops when it plays again.
function ResumePoints.remember(context_name, file_path, position, duration, is_looping, next_context_name)
	if not (mod and mod:get("resume_songs")) then
		return nil
	end

	-- The debounced context change into a loading screen can come after the loading state itself.
	-- So nothing is kept from a loading screen until the next level's first context.
	if is_loading or not (RESUMABLE_CONTEXTS[context_name] or ON_TOP[next_context_name]) then
		return nil
	end

	if ends_sequence(context_name, next_context_name) then
		points[context_name] = nil
		return nil
	end

	points[context_name] = nil

	position = kept_position(position, duration, is_looping)
	if not position then
		return nil
	end

	points[context_name] = { file_path = file_path, position = position }

	return position
end

-- Returns and forgets the context's point as file_path and position, or nil if it has none.
function ResumePoints.take(context_name)
	local point = points[context_name]
	points[context_name] = nil

	if not point then
		return nil
	end

	return point.file_path, point.position
end

-- Remembers `position` seconds into `file_path` for `folder`, which the situation playing now is switching away from.
-- Returns the position it kept, or nil.
-- `duration` is nil while the song's length is unknown.
-- `is_looping` tells whether the song loops when it plays again.
function ResumePoints.remember_folder(folder, file_path, position, duration, is_looping)
	folder_points[folder] = nil
	if not (mod and mod:get("resume_songs")) then
		return nil
	end

	position = kept_position(position, duration, is_looping)
	if not position then
		return nil
	end

	folder_points[folder] = { file_path = file_path, position = position }
	return position
end

-- Returns and forgets the folder's point as file_path and position, or nil if it has none.
function ResumePoints.take_folder(folder)
	local point = folder_points[folder]
	folder_points[folder] = nil

	if not point then
		return nil
	end

	return point.file_path, point.position
end

return ResumePoints
