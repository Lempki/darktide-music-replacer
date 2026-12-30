-- Keeps one file list per music context, listed through audio_folders.lua.
-- Each context is a single-level subfolder of this mod's "audio/" directory, for example ".../mods/MusicReplacer/audio/hub/".
-- A context folder can hold override folders one level further down, such as "boss/chaos_spawn/".
-- Their lists are kept under that key, in lowercase, since the names match what the game reports and Windows ignores case.
--
-- The folders are listed on the first update, again when a rescan is requested, and again once files change on disk.
-- Windows reports a change for every step of a copy, so a change only lists the folders once the changes have stopped for QUIET_SECONDS.
-- Every file's duration is measured in the background, one file per update, so a large library never stalls a frame for long.
-- A file Windows cannot open while it is measured is left out of the picks until it changes or Rescan Audio Folders.
-- So it cannot use up the caller's retries.
-- A file deleted after a listing is still listed until the next one, so usable_entries() checks that a file exists before returning it.
-- Where Windows cannot watch the folders, as on some network drives, only the Rescan Audio Folders button lists them again.
-- A missing or empty folder resolves to nil here, which is the caller's signal to fall back to the game's music.
-- Every listing is passed on to the Library.on_listed listeners, which is how the loudness measurements learn of changed files.
-- A listing that a change on disk started, and that finds the same songs as before, is passed on to no one.
-- The mod's own files, loudness.txt, removed.txt, and settings.txt, are in the audio folder, so writing them is such a change.
-- Once its files are measured, the Library.on_checked listeners learn how many songs Windows can play, and in how many folders.
-- A song the player removed from rotation stays on disk, but no listing holds it, so nothing picks, finds, or measures it.
-- A Vanilla marker, a file named vanilla, is listed among a folder's songs as one more pick, which plays the game's music.
-- It is not audio, so it is never measured, never passed to the on_listed listeners, and never counted as a song.

local Library = {}

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")

-- Every context's audio folder, named after the context, in the catalog's order.
local CONTEXTS = {}
for _, context in ipairs(Contexts.list) do
	CONTEXTS[#CONTEXTS + 1] = context.id
end

-- The path is relative to the game's own working directory.
-- It follows the same "./../mods/<name>/..." convention DMF uses to find this mod's info.json.
local AUDIO_ROOT = "./../mods/MusicReplacer/audio"

local _os = Mods and Mods.lua and Mods.lua.os -- It only times the duration measurements.

local log = function() end -- It does nothing unless Library.init is given a real logger.
local log_detail = function() end -- Lines only Detailed Logging writes, given as options.detail.
local AudioFolders = nil
local waiting_to_scan = false
local rescan_requested = false
local full_rescan_requested = false -- Set by the Rescan Audio Folders button, which measures every file again.

-- A file still being copied would be measured half-written and skipped as unplayable, so a change waits for this much quiet.
local QUIET_SECONDS = 3

-- The markers' file names, in lowercase, each with the kind of marker it is.
-- File Explorer hides extensions, so a new text document named vanilla is vanilla.txt, which counts too.
local MARKERS = { vanilla = "vanilla", ["vanilla.txt"] = "vanilla", silence = "silence", ["silence.txt"] = "silence" }

local watcher = nil
local quiet_seconds = nil -- Seconds since the last change Windows reported, or nil while none waits for a listing.
local lists = {} -- folder key, a context name or "context/override", -> file paths, each starting with that key.
local override_folders = {} -- context_name -> its override folder keys, sorted.
local reported_missing = {} -- file_path -> true once a missing file has been logged.
local unplayable = {} -- file_path -> true once Windows could not open the file.
local would_not_play = {} -- file_path -> true once a song Windows could open failed to play, until the folders are listed again.
local other_formats = {} -- The file paths of the last listing's audio files in a format the mod does not play.
local has_other_formats = {} -- folder key -> true when the last listing found such a file in it.
local stamps = {} -- file_path -> its size and write time at the last listing.
local previous_stamps = {} -- The stamps of the listing before, for what has changed or gone since.
local listed_listeners = {}
local checked_listeners = {}
local checking = false -- True from a listing until every file it listed has been measured.
-- Every file path and stamp of the last listing as one text, to tell whether a listing changed anything.
local listed_songs = nil
local changed_on_disk = false -- True when the listing about to run was started by a change Windows reported.
local restore_requested = false -- True when the listing about to run was asked for because removed songs came back.
local is_restore_listing = false -- True while the last listing came only from removed songs coming back.
local is_removed = function() return false end -- file_path -> true for a song removed from rotation.

-- file_path -> seconds, or false when the file could not be measured.
local durations = {}
local measure_queue = {}
local measure_index = 1
local measure_seconds = 0

local function clock()
	return _os and _os.clock and _os.clock() or 0
end

-- "vanilla" when `file_path`, or a bare file name, is a Vanilla marker, "silence" for a Silence marker, and nil for any other file.
function Library.marker(file_path)
	local name = file_path:match("[^/]+$") or file_path
	return MARKERS[name:lower()]
end

local function list_folder(folder_key)
	local file_paths = {}

	local names, name_stamps, other_names = AudioFolders.list(AUDIO_ROOT .. "/" .. folder_key, MARKERS)

	for _, name in ipairs(other_names or {}) do
		other_formats[#other_formats + 1] = folder_key .. "/" .. name
		has_other_formats[folder_key] = true
	end

	for _, name in ipairs(names or {}) do
		local file_path = folder_key .. "/" .. name
		if not is_removed(file_path) then
			file_paths[#file_paths + 1] = file_path
			stamps[file_path] = name_stamps and name_stamps[name] or ""

			-- A new or changed file is measured again. An empty stamp says nothing about a change, so it counts as changed.
			if stamps[file_path] == "" or stamps[file_path] ~= previous_stamps[file_path] then
				durations[file_path] = nil
				unplayable[file_path] = nil
			end

			if durations[file_path] == nil and not Library.marker(file_path) then
				measure_queue[#measure_queue + 1] = file_path
			end
		end
	end

	return file_paths
end

-- Every folder key in listing order: each context, then its override folders.
local function each_folder_key()
	local keys = {}
	for _, context_name in ipairs(CONTEXTS) do
		keys[#keys + 1] = context_name
		for _, key in ipairs(override_folders[context_name] or {}) do
			keys[#keys + 1] = key
		end
	end
	return keys
end

local function describe_counts()
	local parts = {}

	for _, key in ipairs(each_folder_key()) do
		parts[#parts + 1] = string.format("%s=%d", key, #lists[key])
	end

	return table.concat(parts, " ")
end

-- The listing as one text: every file path, which starts with its folder key, with its stamp, and the files in other formats.
-- An empty folder is not in it, so making one is no change to the songs.
local function describe_songs()
	local parts = {}
	for _, key in ipairs(each_folder_key()) do
		for _, file_path in ipairs(lists[key]) do
			parts[#parts + 1] = file_path .. "|" .. stamps[file_path]
		end
	end
	for _, file_path in ipairs(other_formats) do
		parts[#parts + 1] = file_path
	end
	return table.concat(parts, "\n")
end

-- Lists every folder again. With `quiet_if_unchanged`, a listing that finds the same songs as the last one is reported to no one.
-- Returns true when the listing was reported.
local function scan_folders(what, quiet_if_unchanged)
	previous_stamps = stamps
	stamps = {}
	lists = {}
	override_folders = {}
	other_formats = {}
	has_other_formats = {}

	for _, context_name in ipairs(CONTEXTS) do
		lists[context_name] = list_folder(context_name)

		local keys = {}
		for _, name in ipairs(AudioFolders.subfolders(AUDIO_ROOT .. "/" .. context_name) or {}) do
			local key = context_name .. "/" .. name:lower()
			if not lists[key] then
				keys[#keys + 1] = key
				lists[key] = list_folder(key)
			end
		end
		override_folders[context_name] = keys
	end

	-- A file that is no longer listed has nothing left to keep.
	for file_path in pairs(durations) do
		if not stamps[file_path] then
			durations[file_path] = nil
			unplayable[file_path] = nil
		end
	end

	reported_missing = {}
	table.sort(other_formats)

	local songs = describe_songs()
	local unchanged = songs == listed_songs
	listed_songs = songs
	-- The mod's own writes to loudness.txt, removed.txt, and settings.txt end here, so the line is only for Detailed Logging.
	if quiet_if_unchanged and unchanged then
		log_detail("[library] a file changed in the audio folder, but no song did")
		return false
	end

	would_not_play = {}

	log(string.format("[library] %s: %s", what, describe_counts()))
	for _, file_path in ipairs(other_formats) do
		log(string.format("[library] %s is in a format the mod does not play, skipping it", file_path))
	end

	local entries = {}
	for _, key in ipairs(each_folder_key()) do
		for _, file_path in ipairs(lists[key]) do
			if not Library.marker(file_path) then
				entries[#entries + 1] = { file_path = file_path, stamp = stamps[file_path] }
			end
		end
	end

	for _, listener in ipairs(listed_listeners) do
		listener(entries)
	end

	checking = true
	return true
end

-- Tells the Library.on_checked listeners how many listed songs Windows can play, the folders that hold them, and the files skipped.
-- A marker is no song, so a folder that holds only markers is not counted either.
local function report_checked()
	local counts = { songs = 0, folders = 0, other_formats = #other_formats, unopenable = 0, after_restore = is_restore_listing or nil }
	for _, key in ipairs(each_folder_key()) do
		local playable = 0
		for _, file_path in ipairs(lists[key]) do
			if unplayable[file_path] then
				counts.unopenable = counts.unopenable + 1
			elseif not Library.marker(file_path) then
				playable = playable + 1
			end
		end
		counts.songs = counts.songs + playable
		if playable > 0 then
			counts.folders = counts.folders + 1
		end
	end

	for _, listener in ipairs(checked_listeners) do
		listener(counts)
	end
end

local function measure_next_duration()
	local file_path = measure_queue[measure_index]
	if not file_path then
		return
	end

	measure_queue[measure_index] = nil
	measure_index = measure_index + 1

	if durations[file_path] == nil then
		local started = clock()
		local duration, err = AudioFolders.duration(AUDIO_ROOT .. "/" .. file_path)
		measure_seconds = measure_seconds + (clock() - started)
		durations[file_path] = duration or false

		if err then
			unplayable[file_path] = true
			log(string.format("[library] %s cannot be played, skipping it: %s", file_path, err))
		end
	end

	if not measure_queue[measure_index] then
		log(string.format("[library] measured every file's duration, %.0f ms in total", measure_seconds * 1000))
		measure_queue = {}
		measure_index = 1
		measure_seconds = 0
	end
end

-- Creates the audio folder and every context's folder that is missing. An existing folder is left as it is.
local function create_folders()
	AudioFolders.create(AUDIO_ROOT)
	for _, context_name in ipairs(CONTEXTS) do
		AudioFolders.create(AUDIO_ROOT .. "/" .. context_name)
	end
end

-- Watches the audio folder anew, replacing any watcher before.
-- A watcher keeps following the folder it was made for, so an audio folder deleted and made again needs a new one.
-- Watching starts after the folders exist, so creating them is not reported as a change.
local function start_watching()
	if watcher then
		watcher:close()
	end
	quiet_seconds = nil

	local err
	watcher, err = AudioFolders.watch(AUDIO_ROOT)
	if not watcher then
		log(string.format("[library] %s, so changed files need Rescan Audio Folders", tostring(err)))
	end
end

-- Call once, after all mods have loaded, with an initialized audio_folders.lua.
-- Creates any missing folder at once, and lists them on the first update.
-- `logger`, if given, receives the library's log lines.
-- `options.detail`, if given, receives the lines only Detailed Logging writes.
-- `options.is_removed(file_path)`, if given, is true for a song removed from rotation, which the listings leave out.
function Library.init(logger, audio_folders, options)
	log = logger or log
	if options and options.detail then
		log_detail = options.detail
	end
	if options and options.is_removed then
		is_removed = options.is_removed
	end

	if not (audio_folders and audio_folders.available()) then
		return -- Without a way to list the folders, no folder has songs, so the game's music plays.
	end
	AudioFolders = audio_folders

	create_folders()
	start_watching()

	waiting_to_scan = true
end

-- Call from the main mod file's mod.on_unload. Stops watching the folders.
function Library.shutdown()
	if watcher then
		watcher:close()
		watcher = nil
	end
end

-- Notes a change Windows reported, and asks for a listing once changes have stopped for QUIET_SECONDS.
local function follow_changes(dt)
	if watcher:changed() then
		quiet_seconds = 0
	elseif quiet_seconds then
		quiet_seconds = quiet_seconds + dt
		if quiet_seconds >= QUIET_SECONDS then
			quiet_seconds = nil
			rescan_requested = true
			changed_on_disk = true
		end
	end
end

-- Registers a function to call after every listing, with every listed file as { file_path, stamp } in context order.
-- The stamp changes whenever the file's size or write time does.
function Library.on_listed(listener)
	listed_listeners[#listed_listeners + 1] = listener
end

-- Registers a function to call once every file of a listing has been measured, when it is known which ones Windows can play.
-- It is called with { songs, folders, other_formats, unopenable, after_restore }.
-- `songs` counts the listed songs Windows can play, and `folders` the folders, overrides included, that hold any.
-- `other_formats` counts the audio files in a format the mod does not play, and `unopenable` the listed files Windows could not open.
-- `after_restore` is true when Library.request_listing alone asked for the listing, so only removed songs came back.
-- A listing that comes before the measuring finishes replaces it, so only the newer one is reported.
function Library.on_checked(listener)
	checked_listeners[#checked_listeners + 1] = listener
end

-- Asks for every folder to be listed again on the next update, and every file to be measured again.
-- The button is how a player asks to retry a file that would not play, so it does not keep what was measured before.
-- It also creates a context's folder again that was deleted while the game runs, so the player needs no restart for it.
-- Watching starts over too, since the audio folder itself can have been deleted and made again.
function Library.request_rescan()
	if AudioFolders then
		create_folders()
		start_watching()
		rescan_requested = true
		full_rescan_requested = true
	end
end

-- Makes the override folder of `folder_key`, such as "boss/chaos_spawn", and its situation's folder if that is missing.
-- Returns "made", "exists" when the folder was there already, or "failed".
function Library.make_folder(folder_key)
	if not AudioFolders then
		return "failed"
	end

	AudioFolders.create(AUDIO_ROOT)
	AudioFolders.create(AUDIO_ROOT .. "/" .. folder_key:match("^[^/]+"))
	return AudioFolders.create(AUDIO_ROOT .. "/" .. folder_key)
end

-- Removes the folder of `folder_key` when nothing is in it.
function Library.remove_empty_folder(folder_key)
	if AudioFolders then
		AudioFolders.remove_empty(AUDIO_ROOT .. "/" .. folder_key)
	end
end

-- Asks for every folder to be listed again on the next update, keeping what was measured, after removed songs came back.
function Library.request_listing()
	if AudioFolders then
		rescan_requested = true
		restore_requested = true
	end
end

-- Takes `file_path` out of its folder's listing at once, so the very next pick cannot choose it.
-- Later listings leave it out through `options.is_removed`.
function Library.remove_file(file_path)
	local folder_key = file_path:match("^(.*)/[^/]+$")
	local file_paths = lists[folder_key] or {}
	for index = #file_paths, 1, -1 do
		if file_paths[index] == file_path then
			table.remove(file_paths, index)
		end
	end

	-- The listing that removed.txt's change starts then finds no song changed, and stays quiet.
	if listed_songs then
		listed_songs = describe_songs()
	end
end

-- Leaves `file_path` out of the picks until the folders are listed again, for a song that failed to play though Windows could open it.
function Library.leave_out(file_path)
	would_not_play[file_path] = true
	log(string.format("[library] %s would not play, skipping it until the folders are listed again", file_path))
end

-- True when the mod knows that `file_path` cannot play.
local function is_skipped(file_path)
	return unplayable[file_path] or would_not_play[file_path] or false
end

-- Call from the main mod file's mod.update with the seconds since the last update.
-- Returns true on the update where a rescan finishes, so the caller can start a track for a context that had no files.
function Library.update(dt)
	if not AudioFolders then
		return false
	end

	if watcher then
		follow_changes(dt or 0)
	end

	measure_next_duration()

	-- A listing with nothing to measure is reported on the update after it, the same as one whose last file was just measured.
	-- A listing about to be replaced by this update's is not reported.
	if checking and not measure_queue[measure_index] and not rescan_requested then
		checking = false
		report_checked()
	end

	-- The first listing counts as a finished rescan too, since the title screen's context resolves before it, with no files yet.
	if waiting_to_scan then
		waiting_to_scan = false
		rescan_requested = false
		restore_requested = false
		scan_folders("listed the audio folders")
		return true
	end

	if not rescan_requested then
		return false
	end

	rescan_requested = false

	-- A rescan the watcher started only measures the new and changed files, which their stamps show.
	-- Only a listing the watcher started can stay quiet, since every other one was asked for.
	local from_watcher = changed_on_disk and not full_rescan_requested
	is_restore_listing = restore_requested and not changed_on_disk and not full_rescan_requested
	changed_on_disk = false
	restore_requested = false
	if full_rescan_requested then
		full_rescan_requested = false
		durations = {}
		unplayable = {}
	end
	measure_queue = {}
	measure_index = 1
	measure_seconds = 0

	return scan_folders("listed the audio folders again", from_watcher)
end

-- True when the folder of `folder_key`, a context or "context/override", has a listed file that can play, or a marker.
-- It only reads the listing, so it is cheap enough to ask often.
function Library.has_files(folder_key)
	for _, file_path in ipairs(lists[folder_key] or {}) do
		if not is_skipped(file_path) then
			return true
		end
	end
	return false
end

-- True when the folder of `folder_key` has a skipped file.
-- Its format is not one the mod plays, Windows cannot open it, or it failed to play.
function Library.has_skipped_files(folder_key)
	if has_other_formats[folder_key] then
		return true
	end
	for _, file_path in ipairs(lists[folder_key] or {}) do
		if is_skipped(file_path) then
			return true
		end
	end
	return false
end

-- True when the folder of `folder_key` has a listed song that can play, leaving its markers out.
function Library.has_songs(folder_key)
	for _, file_path in ipairs(lists[folder_key] or {}) do
		if not is_skipped(file_path) and not Library.marker(file_path) then
			return true
		end
	end
	return false
end

-- True when a Vanilla marker is listed in the folder of `folder_key`, so the game's music is one of its picks.
function Library.has_vanilla_marker(folder_key)
	for _, file_path in ipairs(lists[folder_key] or {}) do
		if Library.marker(file_path) == "vanilla" then
			return true
		end
	end
	return false
end

-- The names of the override folders inside `context_name`'s folder, in lowercase, such as "chaos_spawn" or "chaos_spawn+havoc".
function Library.override_folder_names(context_name)
	local names = {}
	for _, key in ipairs(override_folders[context_name] or {}) do
		names[#names + 1] = key:sub(#context_name + 2)
	end
	return names
end

-- The folder's listed songs that can play and that still exist on disk, as { file_path, duration } entries, in listing order.
-- A Vanilla marker is one of them, with no duration.
-- Nil means the folder is missing, empty or not yet listed, or no listed file exists any more.
-- duration is nil until the file has been measured, or when it could not be.
function Library.usable_entries(context_name)
	local file_paths = lists[context_name]
	if not file_paths or #file_paths == 0 then
		return nil
	end

	local usable = {}

	for _, file_path in ipairs(file_paths) do
		-- A skipped file was already logged when it was measured or when it failed.
		if not is_skipped(file_path) then
			if AudioFolders.exists(AUDIO_ROOT .. "/" .. file_path) then
				usable[#usable + 1] = { file_path = file_path, duration = durations[file_path] or nil }
			elseif not reported_missing[file_path] then
				reported_missing[file_path] = true
				log(string.format("[library] %s is listed but missing on disk, skipping it until the folders are listed again", file_path))
			end
		end
	end

	if #usable == 0 then
		return nil
	end

	return usable
end

-- The audio folder itself, where the mod also keeps loudness.txt, removed.txt, and settings.txt, since they belong to the songs.
function Library.folder()
	return AUDIO_ROOT
end

-- The path of a picked file on disk, relative to the game's working directory.
function Library.disk_path(file_path)
	return AUDIO_ROOT .. "/" .. file_path
end

-- True when two listed files are copies of one song: the same file name and the same size.
-- A copy keeps both, while a different encoding of the same song changes its size, so that counts as another song.
-- A file that is gone since the last listing goes by its size before, since it can be the song playing now.
-- The song then plays on as its copy instead of crossfading with it.
function Library.same_song(file_path, other_path)
	if not (file_path and other_path) then
		return false
	end

	local size = (stamps[file_path] or previous_stamps[file_path] or ""):match("^(%d+):")
	local other_size = (stamps[other_path] or previous_stamps[other_path] or ""):match("^(%d+):")
	return size ~= nil and size == other_size and file_path:match("[^/]+$") == other_path:match("[^/]+$")
end

-- Returns file_path, duration_seconds, and is_only_file for one specific file, or nil if the context no longer has it.
-- is_only_file flags a folder with exactly one usable file, which loops.
-- Before a song resumes, a rescan can remove it or change its folder's files.
function Library.find_file(context_name, file_path)
	local usable = Library.usable_entries(context_name)
	if not usable then
		return nil
	end

	for _, entry in ipairs(usable) do
		if entry.file_path == file_path then
			return entry.file_path, entry.duration, #usable == 1
		end
	end

	return nil
end

return Library
