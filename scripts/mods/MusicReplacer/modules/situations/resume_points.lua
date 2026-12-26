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
local same_song = function() return false end

-- A place is where a song stopped: a table with position, and file_path, the path the song last played from.
-- Every point of one song holds the same place, so a stop in one situation moves it for all of them.
-- Its position is nil while the song plays, and stays nil once the song ends on its own, so no situation goes back to it.
-- is_lone is true when the song was the only one in its folder, since only then are its copies in other folders the same song.
local playing_place = nil

-- One point for each folder a context played from, as a table with context_name, file_path, and place, by point_key().
-- A context can play from several folders in turn, such as Menu's override folders, so each folder's song continues where it stopped.
local points = {}
local is_loading = false

local function point_key(context_name, folder)
	return context_name .. "|" .. folder
end

local function folder_of(file_path)
	return file_path:match("^(.*)/[^/]+$")
end

-- `is_same_song(file_path, other_path)` tells whether two files are copies of one song.
function ResumePoints.init(dmf_mod, is_same_song)
	mod = dmf_mod
	same_song = is_same_song or same_song
end

-- The place that a point holds for the song `file_path`, or nil.
local function find_place(file_path, is_lone)
	for _, point in pairs(points) do
		local place = point.place
		if place.file_path == file_path or (is_lone and place.is_lone and same_song(place.file_path, file_path)) then
			return place
		end
	end
	return nil
end

-- Call when a song starts, or plays on for another situation, and before AudioClient.play() asks which songs can still resume.
-- `place` is the one the song resumes from, if any.
function ResumePoints.start(file_path, is_lone, place)
	playing_place = place or find_place(file_path, is_lone) or {}
	playing_place.file_path = file_path
	playing_place.is_lone = is_lone or nil
	playing_place.position = nil
end

-- Call when the song playing now stops without a change of situation or folder, so only the situations that share it continue it.
-- Returns its place.
function ResumePoints.stop(position)
	local place = playing_place
	playing_place = nil
	if place then
		place.position = position
	end
	return place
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
end

function ResumePoints.forget_all()
	points = {}
end

-- Forgets the songs for which `is_kept(file_path)` is false, as after their files were removed, since they cannot continue.
function ResumePoints.keep_only(is_kept)
	for key, point in pairs(points) do
		if not is_kept(point.file_path) then
			points[key] = nil
		end
	end
end

-- The place of every song that can still continue, once each.
function ResumePoints.all()
	local songs, is_listed = {}, {}
	for _, point in pairs(points) do
		local place = point.place
		if place.position and not is_listed[place] then
			is_listed[place] = true
			songs[#songs + 1] = place
		end
	end
	return songs
end

-- Call on every context change, before take(), to forget the sequences that the new context ends.
-- It also forgets the songs of any other context that starts fresh, such as the hub, whose points only last through a menu.
-- With Resume Songs off, every context starts fresh.
-- Returns true when `context_name` is the first one after a loading screen.
function ResumePoints.enter(context_name)
	local was_loading = is_loading
	-- The loading and briefing contexts are part of the loading screen, not the next level.
	-- The preparation screen comes after its loading screen, so a menu over it keeps its song from the first menu on.
	-- The song from before that loading screen gives way before this runs, so it is not kept.
	if context_name ~= nil and context_name ~= "loading" and context_name ~= "mission_briefing" then
		is_loading = false
	end

	for key, point in pairs(points) do
		local continues = RESUMABLE_CONTEXTS[point.context_name] and mod and mod:get("resume_songs")
		local starts_fresh = not continues and point.context_name ~= context_name and not ON_TOP[context_name]
		if starts_fresh or ends_sequence(point.context_name, context_name) then
			points[key] = nil
		end
	end
	return was_loading and not is_loading
end

-- True when a song of `context_name` cannot continue as `next_context_name` comes, whatever comes after it.
-- That is when its horde, boss fight, or event is over, or a loading screen came between the two.
function ResumePoints.is_over(context_name, next_context_name)
	return (is_loading and next_context_name ~= context_name) or ends_sequence(context_name, next_context_name)
end

-- Returns the position to keep, or nil when the song is too close to its end.
-- A looping song has no end to be close to, so its position is always kept.
-- A position past `duration` shows that the length is an estimate that is too short, so it tells nothing about the end.
local function kept_position(position, duration, is_looping)
	if not is_looping and duration and position <= duration and position > duration - MIN_REMAINING_SECONDS then
		return nil
	end
	return position
end

-- Moves the place of the song playing now to where it stopped, for every situation that shares it, and returns the place.
-- A song that start() was not told of gets a place of its own.
local function move_place(file_path, position, duration, is_looping)
	local place = playing_place or { file_path = file_path }
	playing_place = nil
	place.position = kept_position(position, duration, is_looping)
	return place
end

-- Remembers `position` seconds into `file_path` for `context_name`, which is giving way to `next_context_name`.
-- The same context as the next one means a switch to another of its folders.
-- Returns the position it kept, or nil.
-- `duration` is nil while the song's length is unknown.
-- `is_looping` tells whether the song loops when it plays again.
function ResumePoints.remember(context_name, file_path, position, duration, is_looping, next_context_name)
	if not (mod and mod:get("resume_songs")) then
		return nil
	end

	-- The debounced context change into a loading screen can come after the loading state itself.
	-- So nothing is kept from a loading screen until the next level's first context.
	if is_loading then
		return nil
	end

	-- The situations that share the song continue it from here, even when this one does not.
	local place = move_place(file_path, position, duration, is_looping)

	local continues = RESUMABLE_CONTEXTS[context_name] or ON_TOP[next_context_name] or next_context_name == context_name
	if not continues or ends_sequence(context_name, next_context_name) then
		return nil
	end

	local key = point_key(context_name, folder_of(file_path))
	points[key] = place.position and { context_name = context_name, file_path = file_path, place = place } or nil

	return place.position
end

-- Remembers the song that played for `context_name` as playback stopped working, so the context continues it once playback works again.
-- It counts with Resume Songs off too, since no other music took over.
function ResumePoints.interrupt(context_name, file_path, position)
	local place = move_place(file_path, position)
	if not is_loading then
		points[point_key(context_name, folder_of(file_path))] = { context_name = context_name, file_path = file_path, place = place }
	end
end

-- Returns and forgets the point of `context_name` in `folder` as its file_path and place.
-- Returns nil if it has none or its song ended since.
function ResumePoints.take(context_name, folder)
	local key = point_key(context_name, folder)
	local point = points[key]
	points[key] = nil

	if not (point and point.place.position) then
		return nil
	end

	return point.file_path, point.place
end

-- The place where another situation stopped the lone song `file_path`, for a context with no point of its own there, or nil.
-- Only the contexts that resume "always" get it, since the others start a fresh song.
function ResumePoints.shared_place(context_name, file_path)
	if not RESUMABLE_CONTEXTS[context_name] or SEQUENCES[context_name] then
		return nil
	end

	local place = find_place(file_path, true)
	return place and place.position and place or nil
end

return ResumePoints
